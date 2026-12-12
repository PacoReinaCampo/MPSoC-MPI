// Copyright (c) 2020-2024 by the author(s)                                      //
//                                                                               //
// Permission is hereby granted, free of charge, to any person obtaining a copy  //
// of this software and associated documentation files (the "Software"), to deal //
// in the Software without restriction, including without limitation the rights  //
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     //
// copies of the Software, and to permit persons to whom the Software is         //
// furnished to do so, subject to the following conditions:                      //
//                                                                               //
// The above copyright notice and this permission notice shall be included in    //
// all copies or substantial portions of the Software.                           //
//                                                                               //
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    //
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      //
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   //
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        //
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, //
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     //
// THE SOFTWARE.                                                                 //
//                                                                               //
// ============================================================================= //
// Author(s):                                                                    //
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           //
//                                                                               //
///////////////////////////////////////////////////////////////////////////////////

#include "peripheral_design.h"

#include <stdlib.h>
#include <string.h>

typedef struct {

    bool snapshot, staged;
    uint32_t snapshot_addr, staged_addr;
    uint16_t high, low;
} bus_state;

typedef struct {
    uint64_t data;
    bool last;
} flit;

typedef struct {
    flit *entries;
    size_t head, count, staged;
} flit_queue;

typedef struct {
    flit_queue tx, rx;
    size_t tx_left, rx_remaining;
    bool discard, enabled, was_enabled, data_locked, has_control, sends_control, query;
    uint64_t control;
} endpoint;

typedef struct {
    endpoint *endpoints;
    uint64_t flit_mask;
} core_state;

struct peripheral_design {
    peripheral_config config;
    core_state core;
    bus_state *ports;
    uint64_t cycle;
    uint64_t window;
};

/* Expand four byte enables to the corresponding little-endian data lanes. */
static uint32_t byte_mask(unsigned strobe)
{
    uint32_t mask = 0;
    for (unsigned lane = 0; lane < 4; ++lane) {
        if (strobe & (1u << lane))
            mask |= UINT32_C(0xff) << (8 * lane);
    }
    return mask;
}

/* Convert a naturally aligned size code into a nonzero byte-lane mask. */
static unsigned lanes(uint64_t address, unsigned size)
{
    if (size > 2 || address > UINT32_MAX)
        return 0;
    unsigned bytes = 1u << size;
    if (address & (bytes - 1))
        return 0;
    return ((1u << bytes) - 1) << (address & 3);
}

static bool in_window(const peripheral_design *m, uint32_t address);
static peripheral_status drive_transfer(peripheral_design *m, bool write, uint32_t address,
                                        unsigned size, unsigned mask, uint32_t *value);
static peripheral_status read_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                   bool commit, uint32_t *value);
static peripheral_status write_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                    uint32_t data);
static peripheral_status access_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                     uint32_t data, bool commit);

static bool core_init(peripheral_design *m)
{
    const peripheral_config *c = &m->config;
    if (!c->endpoints || c->endpoints > PERIPHERAL_MAX_ENDPOINTS || !c->depth ||
        c->depth > SIZE_MAX / sizeof(flit) / 2 || c->flit_width < 32 || c->flit_width > 64)
        return false;
    m->window = (uint64_t)c->endpoints * MPI_ENDPOINT_STRIDE + 8;
    if ((uint64_t)c->base_addr + m->window > UINT64_C(0x8000))
        return false;
    m->core.endpoints = (endpoint *)calloc(c->endpoints, sizeof(endpoint));
    if (!m->core.endpoints)
        return false;
    for (unsigned index = 0; index < c->endpoints; ++index) {
        endpoint *e = &m->core.endpoints[index];
        e->tx.entries = (flit *)calloc(c->depth * 2, sizeof(flit));
        if (!e->tx.entries)
            return false;
        e->rx.entries = e->tx.entries + c->depth;
    }
    m->core.flit_mask = UINT64_MAX >> (64 - c->flit_width);
    return true;
}

static void core_destroy(peripheral_design *m)
{
    if (m->core.endpoints) {
        for (unsigned i = 0; i < m->config.endpoints; ++i)
            free(m->core.endpoints[i].tx.entries);
        free(m->core.endpoints);
    }
}

static void core_reset(peripheral_design *m)
{
    for (unsigned i = 0; i < m->config.endpoints; ++i) {
        endpoint *e = &m->core.endpoints[i];
        flit *tx = e->tx.entries;
        flit *rx = e->rx.entries;
        memset(e, 0, sizeof(*e));
        e->tx.entries = tx;
        e->rx.entries = rx;
    }
}

/* Complete packets precede any partially staged packet in the same ring. */
static void queue_push(flit_queue *q, size_t depth, uint64_t data, bool last)
{
    flit *f = &q->entries[(q->head + q->count + q->staged) % depth];
    f->data = data;
    f->last = last;
    ++q->staged;
    if (last) {
        q->count += q->staged;
        q->staged = 0;
    }
}

static void queue_pop(flit_queue *q, size_t depth)
{
    q->head = (q->head + 1) % depth;
    --q->count;
}

static endpoint *endpoint_for(peripheral_design *m, uint32_t offset)
{
    unsigned index = offset / MPI_ENDPOINT_STRIDE;
    unsigned reg = offset % MPI_ENDPOINT_STRIDE;
    return index && (reg == MPI_DATA || reg == MPI_STATUS) ? &m->core.endpoints[index - 1] : NULL;
}

/* Report the length first, then dequeue one flit per DATA read. */
static peripheral_status core_read(peripheral_design *m, uint32_t offset, unsigned strobe,
                                   bool commit, uint32_t *value)
{
    if (!offset) {
        *value = m->config.endpoints;
        return PERIPHERAL_OK;
    }
    endpoint *e = endpoint_for(m, offset);
    if (!e)
        return PERIPHERAL_DECODE_ERROR;
    if (offset % MPI_ENDPOINT_STRIDE == MPI_STATUS) {
        *value = (e->rx.count != 0) | ((e->tx.count != 0 || e->has_control) << 1);
        return PERIPHERAL_OK;
    }
    if (strobe != 15)
        return PERIPHERAL_ACCESS_ERROR;
    if (e->rx_remaining) {
        *value = (uint32_t)e->rx.entries[e->rx.head].data;
        if (commit) {
            queue_pop(&e->rx, m->config.depth);
            --e->rx_remaining;
        }
    } else {
        for (size_t n = 0; n < e->rx.count; ++n) {
            if (e->rx.entries[(e->rx.head + n) % m->config.depth].last) {
                if (commit)
                    e->rx_remaining = n + 1;
                *value = (uint32_t)(n + 1);
                break;
            }
        }
    }
    return PERIPHERAL_OK;
}

static peripheral_status core_write(peripheral_design *m, uint32_t offset, unsigned strobe,
                                    uint32_t data, bool commit)
{
    endpoint *e = endpoint_for(m, offset);
    if (offset && !e)
        return PERIPHERAL_DECODE_ERROR;
    if (!strobe)
        return PERIPHERAL_OK;
    if (!offset)
        return PERIPHERAL_ACCESS_ERROR;
    if (offset % MPI_ENDPOINT_STRIDE == MPI_STATUS) {
        if (commit && (strobe & 1))
            e->enabled = true;
        return PERIPHERAL_OK;
    }
    if (strobe != 15)
        return PERIPHERAL_ACCESS_ERROR;
    if (!e->tx_left && (!data || data > m->config.depth - e->tx.count))
        return PERIPHERAL_ACCESS_ERROR;
    if (!commit)
        return PERIPHERAL_OK;
    if (!e->tx_left) {
        e->tx_left = data;
    } else {
        --e->tx_left;
        queue_push(&e->tx, m->config.depth, data, !e->tx_left);
    }
    return PERIPHERAL_OK;
}

/* Retain a data packet's output grant until its final flit is accepted. */
static void core_before(peripheral_design *m, const peripheral_input *i, peripheral_output *o)
{
    if (i->reset)
        return;
    for (unsigned k = 0; k < m->config.endpoints; ++k) {
        const peripheral_noc_input inactive = {0};
        const peripheral_noc_input *in = i->noc ? &i->noc[k] : &inactive;
        peripheral_noc_output *out = &o->noc[k];
        endpoint *e = &m->core.endpoints[k];
        e->was_enabled = e->enabled;
        e->query = in->in_valid && in->in_last && !e->rx.staged && !e->discard &&
                   ((in->in_flit >> 24) & 7) == 7 && !(in->in_flit & 1);
        e->sends_control = e->has_control && !e->data_locked;
        out->in_ready =
            e->query ? !e->has_control : e->discard || e->rx.count + e->rx.staged < m->config.depth;
        out->out_valid = e->sends_control || e->tx.count != 0;
        if (e->sends_control) {
            out->out_last = true;
            out->out_flit = e->control;
        } else if (e->tx.count) {
            out->out_last = e->tx.entries[e->tx.head].last;
            out->out_flit = e->tx.entries[e->tx.head].data;
        }
        o->irq |= e->rx.count != 0;
    }
}

/* Accept network traffic using pre-edge ready/valid. Drop an oversized packet through LAST. */
static void core_after(peripheral_design *m, const peripheral_input *i, const peripheral_output *o)
{
    for (unsigned k = 0; k < m->config.endpoints; ++k) {
        const peripheral_noc_input inactive = {0};
        const peripheral_noc_input *in = i->noc ? &i->noc[k] : &inactive;
        const peripheral_noc_output *out = &o->noc[k];
        endpoint *e = &m->core.endpoints[k];
        if (out->out_valid) {
            if (e->sends_control) {
                if (in->out_ready)
                    e->has_control = false;
            } else {
                e->data_locked = !(in->out_ready && out->out_last);
                if (in->out_ready)
                    queue_pop(&e->tx, m->config.depth);
            }
        }
        if (!in->in_valid || !out->in_ready)
            continue;
        const uint64_t data = in->in_flit & m->core.flit_mask;
        if (e->query) {
            uint64_t dest = (data >> 27) & 31;
            uint64_t src = (data >> 19) & 31;
            e->control = (data & ~((UINT64_C(31) << 27) | (UINT64_C(31) << 19) | 3)) | (src << 27) |
                         (dest << 19) | ((unsigned)e->was_enabled << 1) | 1;
            e->has_control = true;
        } else if (e->discard) {
            e->discard = !in->in_last;
        } else if (e->rx.staged == m->config.depth - 1 && !in->in_last) {
            e->rx.staged = 0;
            e->discard = true;
        } else {
            queue_push(&e->rx, m->config.depth, data, in->in_last);
        }
    }
}

/* Preserve a high-half snapshot across the two beats of a word read. */
static void bus_tick(peripheral_design *m, bus_state *s, const peripheral_input *i,
                     peripheral_output *o)
{
    if (i->reset || !i->per_en)
        return;
    if (i->per_addr >= 16384 || i->per_we > 3 || i->per_din > UINT16_MAX) {
        o->per_error = true;
        return;
    }
    uint32_t address = i->per_addr << 1;
    const uint32_t word = address & ~UINT32_C(3);
    const unsigned half = address & 2;
    const unsigned shift = 8 * half;
    uint32_t data = 0;
    peripheral_status status = PERIPHERAL_OK;
    /* MPI DATA is atomic at 32 bits. Stage the low write half until the high half arrives. */
    if (!in_window(m, word)) {
        o->per_error = true;
        return;
    }
    unsigned offset = word - m->config.base_addr;
    if (!offset || offset % MPI_ENDPOINT_STRIDE == MPI_STATUS) {
        if (i->per_we)
            status = write_word(m, address, i->per_we << half, i->per_din << shift);
        else
            status = read_word(m, word, 3u << half, false, &data);
        o->per_dout = (uint16_t)(data >> shift);
        o->per_error = status != PERIPHERAL_OK;
        return;
    }
    if (offset % MPI_ENDPOINT_STRIDE == MPI_DATA) {
        if (!i->per_we) {
            if (half && !s->snapshot) {
                o->per_error = true;
                return;
            }
        } else {
            if (i->per_we != 3 || (half && (!s->staged || s->staged_addr != word))) {
                s->staged = false;
                o->per_error = true;
            } else if (!half) {
                s->staged = true;
                s->staged_addr = word;
                s->low = (uint16_t)i->per_din;
            } else {
                s->staged = false;
                o->per_error =
                    write_word(m, word, 15, (i->per_din << 16) | s->low) != PERIPHERAL_OK;
            }
            return;
        }
        if (half && s->snapshot_addr != word) {
            o->per_error = true;
            return;
        }
    }
    if (i->per_we) {
        s->snapshot = false;
        status = write_word(m, address, i->per_we << half, i->per_din << shift);
    } else if (half && s->snapshot && s->snapshot_addr == word) {
        o->per_dout = s->high;
        s->snapshot = false;
    } else {
        status = read_word(m, word, 15, !half, &data);
        o->per_dout = (uint16_t)(data >> shift);
        s->snapshot = !half && status == PERIPHERAL_OK;
        s->snapshot_addr = word;
        s->high = (uint16_t)(data >> 16);
    }
    o->per_error = status != PERIPHERAL_OK;
}

peripheral_config peripheral_defaults(void)
{
    peripheral_config options = {0};
    options.base_addr = 0;
    options.id_width = 4;
    options.timeout = 32;
    options.endpoints = 1;
    options.flit_width = 32;
    options.depth = 16;
    return options;
}

peripheral_design *peripheral_create(const peripheral_config *config)
{
    peripheral_design *m = (peripheral_design *)calloc(1, sizeof(*m));
    if (!m)
        return NULL;
    m->config = config ? *config : peripheral_defaults();
    if (m->config.base_addr % 4 || m->config.id_width < 1 || m->config.id_width > 16 ||
        !m->config.timeout || !core_init(m) ||
        (uint64_t)m->config.base_addr + m->window > UINT64_C(0x8000) ||
        1 > SIZE_MAX / sizeof(*m->ports)) {
        peripheral_destroy(m);
        return NULL;
    }
    m->ports = (bus_state *)calloc(1, sizeof(*m->ports));
    if (!m->ports) {
        peripheral_destroy(m);
        return NULL;
    }
    core_reset(m);
    return m;
}

void peripheral_destroy(peripheral_design *m)
{
    if (m) {
        core_destroy(m);
        free(m->ports);
        free(m);
    }
}

/* Keep unmapped addresses distinct from access errors for protocols with both codes. */
static bool in_window(const peripheral_design *m, uint32_t address)
{
    return address >= m->config.base_addr && address - m->config.base_addr < m->window;
}

static peripheral_status read_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                   bool commit, uint32_t *value)
{
    *value = 0;
    if (!in_window(m, address))
        return PERIPHERAL_DECODE_ERROR;
    if (strobe > 15)
        return PERIPHERAL_ACCESS_ERROR;
    const uint32_t offset = (address - m->config.base_addr) & ~UINT32_C(3);
    peripheral_status status = core_read(m, offset, strobe, commit, value);
    *value &= byte_mask(strobe);
    return status;
}

static peripheral_status access_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                     uint32_t data, bool commit)
{
    if (!in_window(m, address))
        return PERIPHERAL_DECODE_ERROR;
    if (strobe > 15)
        return PERIPHERAL_ACCESS_ERROR;
    const uint32_t offset = (address - m->config.base_addr) & ~UINT32_C(3);
    return core_write(m, offset, strobe, data, commit);
}

static peripheral_status write_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                    uint32_t data)
{
    return access_word(m, address, strobe, data, true);
}

peripheral_status peripheral_peek(peripheral_design *m, uint32_t address, uint32_t *value)
{
    if (!m || !value)
        return PERIPHERAL_ACCESS_ERROR;
    return read_word(m, address, 15, false, value);
}

uint64_t peripheral_cycle(const peripheral_design *m)
{
    return m->cycle;
}

peripheral_output peripheral_tick(peripheral_design *m, peripheral_input i)
{
    const bool reset = i.reset;
    bus_state *s = m->ports;
    if (reset) {
        memset(s, 0, 1 * sizeof(*s));
        core_reset(m);
    }
    peripheral_output o = {0};
    core_before(m, &i, &o);
    bus_tick(m, s, &i, &o);
    if (!reset)
        core_after(m, &i, &o);
    ++m->cycle;
    return o;
}

peripheral_status peripheral_transfer(peripheral_design *m, bool write, uint32_t offset,
                                      unsigned bytes, uint32_t *value)
{
    if (!m || !value || (bytes != 1 && bytes != 2 && bytes != 4))
        return PERIPHERAL_ACCESS_ERROR;
    uint64_t address = (uint64_t)m->config.base_addr + offset;
    unsigned size = bytes == 4 ? 2 : bytes - 1;
    unsigned mask = lanes(address, size);
    if (!mask || (write && bytes < 4 && *value > ((1u << (8 * bytes)) - 1)))
        return PERIPHERAL_ACCESS_ERROR;

    const unsigned shift = 8 * (address & 3);
    uint32_t data = write ? *value << shift : 0;
    peripheral_status status = drive_transfer(m, write, (uint32_t)address, size, mask, &data);
    if (status == PERIPHERAL_OK && !write)
        *value = (data & byte_mask(mask)) >> shift;
    return status;
}

static peripheral_status drive_transfer(peripheral_design *m, bool write, uint32_t address,
                                        unsigned size, unsigned mask, uint32_t *value)
{
    peripheral_input i = {0};

    const uint32_t word = address & ~UINT32_C(3);
    unsigned start = size == 2 ? 0 : (address & 2) / 2;
    unsigned end = size == 2 ? 2 : start + 1;
    uint32_t result = 0;
    i.per_en = true;
    for (unsigned half = start; half < end; ++half) {
        i.per_addr = (word >> 1) + half;
        i.per_we = write ? (mask >> (2 * half)) & 3 : 0;
        i.per_din = (*value >> (16 * half)) & 65535;
        peripheral_output o = peripheral_tick(m, i);
        if (o.per_error)
            return PERIPHERAL_ACCESS_ERROR;
        result |= (uint32_t)o.per_dout << (16 * half);
    }
    if (!write)
        *value = result;
    return PERIPHERAL_OK;
}
