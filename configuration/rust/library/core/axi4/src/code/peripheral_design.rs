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

// Status is the result of an MMIO or blocking bus transaction.
pub type Status = u32;

pub const STATUS_OK: Status = 0;
pub const STATUS_ACCESS_ERROR: Status = 2;
pub const STATUS_DECODE_ERROR: Status = 3;
pub const STATUS_TIMEOUT: Status = 4;

// Config controls the address window, bus timing, and peripheral capacity.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Config {
    pub base_addr: u32,
    pub wait_states: u32,
    pub id_width: u32,
    pub timeout: u32,
    pub word_addressed: bool,
    pub endpoints: u32,
    pub flit_width: u32,
    pub depth: isize,
}

pub const MPI_ENDPOINT_STRIDE: u32 = 8192;
pub const MPI_DATA: u32 = 0;
pub const MPI_STATUS: u32 = 4;
pub const MAX_ENDPOINTS: usize = 127;

// NoCInput contains the NoC signals supplied to one endpoint.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub struct NoCInput {
    pub in_valid: bool,
    pub in_last: bool,
    pub out_ready: bool,
    pub in_flit: u64,
}

// NoCOutput contains the NoC signals driven by one endpoint.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub struct NoCOutput {
    pub in_ready: bool,
    pub out_valid: bool,
    pub out_last: bool,
    pub out_flit: u64,
}

// Input models aXI4 accepts independent AW, W and AR handshakes and retains stalled responses.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Input {
    pub reset: bool,
    pub aw_valid: bool,
    pub aw_lock: bool,
    pub w_valid: bool,
    pub w_last: bool,
    pub b_ready: bool,
    pub ar_valid: bool,
    pub ar_lock: bool,
    pub r_ready: bool,
    pub aw_addr: u32,
    pub ar_addr: u32,
    pub w_data: u32,
    pub awid: u32,
    pub aw_len: u32,
    pub aw_size: u32,
    pub aw_burst: u32,
    pub w_strb: u32,
    pub arid: u32,
    pub ar_len: u32,
    pub ar_size: u32,
    pub ar_burst: u32,
    pub noc: [NoCInput; MAX_ENDPOINTS],
    pub aw_cache: u32,
    pub aw_prot: u32,
    pub aw_qos: u32,
    pub aw_region: u32,
    pub ar_cache: u32,
    pub ar_prot: u32,
    pub ar_qos: u32,
    pub ar_region: u32,
}

impl Default for Input {
    fn default() -> Self {
        Self {
            reset: false,
            aw_valid: false,
            aw_lock: false,
            w_valid: false,
            w_last: false,
            b_ready: false,
            ar_valid: false,
            ar_lock: false,
            r_ready: false,
            aw_addr: 0,
            ar_addr: 0,
            w_data: 0,
            awid: 0,
            aw_len: 0,
            aw_size: 0,
            aw_burst: 0,
            w_strb: 0,
            arid: 0,
            ar_len: 0,
            ar_size: 0,
            ar_burst: 0,
            noc: [NoCInput::default(); MAX_ENDPOINTS],
            aw_cache: 0,
            aw_prot: 0,
            aw_qos: 0,
            aw_region: 0,
            ar_cache: 0,
            ar_prot: 0,
            ar_qos: 0,
            ar_region: 0,
        }
    }
}

// Output contains the observed signals for a bus cycle.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Output {
    pub aw_ready: bool,
    pub w_ready: bool,
    pub b_valid: bool,
    pub ar_ready: bool,
    pub r_valid: bool,
    pub r_last: bool,
    pub r_data: u32,
    pub bid: u32,
    pub b_resp: u32,
    pub rid: u32,
    pub r_resp: u32,
    pub irq: bool,
    pub noc: [NoCOutput; MAX_ENDPOINTS],
}

impl Default for Output {
    fn default() -> Self {
        Self {
            aw_ready: false,
            w_ready: false,
            b_valid: false,
            ar_ready: false,
            r_valid: false,
            r_last: false,
            r_data: 0,
            bid: 0,
            b_resp: 0,
            rid: 0,
            r_resp: 0,
            irq: false,
            noc: [NoCOutput::default(); MAX_ENDPOINTS],
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
struct AxiBurst {
    active: bool,
    valid: bool,
    address: u32,
    count: u32,
    index: u32,
    size: u32,
    kind: u32,
    id: u32,
    error: Status,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
struct BusState {
    aw: AxiBurst,
    ar: AxiBurst,
    wbuf: bool,
    last: bool,
    bvalid: bool,
    rvalid: bool,
    rlast: bool,
    strobe: u32,
    bid: u32,
    rid: u32,
    bresp: Status,
    rresp: Status,
    wdata: u32,
    rdata: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
struct Flit {
    data: u64,
    last: bool,
}

#[derive(Debug, Default)]
struct FlitQueue {
    entries: Vec<Flit>,
    head: isize,
    count: isize,
    staged: isize,
}

#[derive(Debug, Default)]
struct Endpoint {
    tx: FlitQueue,
    rx: FlitQueue,
    tx_left: isize,
    rx_remaining: isize,
    discard: bool,
    enabled: bool,
    was_enabled: bool,
    data_locked: bool,
    has_control: bool,
    sends_control: bool,
    query: bool,
    control: u64,
}

#[derive(Debug, Default)]
struct CoreState {
    endpoints: Vec<Endpoint>,
    flit_mask: u64,
}

// Model holds the peripheral and bus state.
#[derive(Debug)]
pub struct Model {
    config: Config,
    core: CoreState,
    ports: Vec<BusState>,
    cycle: u64,
    window: u64,
}

// Expand four byte enables to the corresponding little-endian data lanes.
fn byte_mask(strobe: u32) -> u32 {
    let mut mask: u32 = 0;
    for lane in 0..4 {
        if strobe & 1 << lane != 0 {
            mask |= 0xff << 8 * lane;
        }
    }
    mask
}

// Convert a naturally aligned size code into a nonzero byte-lane mask.
fn lanes(address: u64, size: u32) -> u32 {
    if size > 2 || address > 0xffffffff {
        return 0;
    }
    let bytes: u32 = 1 << size;
    if address & (bytes - 1) as u64 != 0 {
        return 0;
    }
    (1 << bytes) - 1 << (address & 3)
}

// Complete packets precede any partially staged packet in the same ring.
fn queue_push(q: &mut FlitQueue, depth: isize, data: u64, last: bool) {
    let f = &mut q.entries[((q.head + q.count + q.staged) % depth) as usize];
    f.data = data;
    f.last = last;
    q.staged += 1;
    if last {
        q.count += q.staged;
        q.staged = 0;
    }
}

fn queue_pop(q: &mut FlitQueue, depth: isize) {
    q.head = (q.head + 1) % depth;
    q.count -= 1;
}

// Retain a data packet's output grant until its final flit is accepted.
fn core_before(m: &mut Model, i: &Input, o: &mut Output) {
    if i.reset {
        return;
    }
    for k in 0..m.config.endpoints {
        let network_in = &i.noc[k as usize];
        let out = &mut o.noc[k as usize];
        let e = &mut m.core.endpoints[k as usize];
        e.was_enabled = e.enabled;
        e.query = network_in.in_valid && network_in.in_last && e.rx.staged == 0 && !e.discard && network_in.in_flit >> 24 & 7 == 7 && network_in.in_flit & 1 == 0;
        e.sends_control = e.has_control && !e.data_locked;
        if e.query {
            out.in_ready = !e.has_control;
        } else {
            out.in_ready = e.discard || e.rx.count + e.rx.staged < m.config.depth;
        }
        out.out_valid = e.sends_control || e.tx.count != 0;
        if e.sends_control {
            out.out_last = true;
            out.out_flit = e.control;
        } else if e.tx.count != 0 {
            out.out_last = e.tx.entries[e.tx.head as usize].last;
            out.out_flit = e.tx.entries[e.tx.head as usize].data;
        }
        o.irq = o.irq || e.rx.count != 0;
    }
}

// Accept network traffic using pre-edge ready/valid. Drop an oversized packet through LAST.
fn core_after(m: &mut Model, i: &Input, o: &Output) {
    for k in 0..m.config.endpoints {
        let network_in = &i.noc[k as usize];
        let out = &o.noc[k as usize];
        let e = &mut m.core.endpoints[k as usize];
        if out.out_valid {
            if e.sends_control {
                if network_in.out_ready {
                    e.has_control = false;
                }
            } else {
                e.data_locked = !(network_in.out_ready && out.out_last);
                if network_in.out_ready {
                    queue_pop(&mut e.tx, m.config.depth);
                }
            }
        }
        if !network_in.in_valid || !out.in_ready {
            continue;
        }
        let data = network_in.in_flit & m.core.flit_mask;
        if e.query {
            let dest = data >> 27 & 31;
            let src = data >> 19 & 31;
            e.control = data & !(0x1f << 27 | 0x1f << 19 | 3) | src << 27 | dest << 19 | (bit(e.was_enabled) << 1) as u64 | 1;
            e.has_control = true;
        } else if e.discard {
            e.discard = !network_in.in_last;
        } else if e.rx.staged == m.config.depth - 1 && !network_in.in_last {
            e.rx.staged = 0;
            e.discard = true;
        } else {
            queue_push(&mut e.rx, m.config.depth, data, network_in.in_last);
        }
    }
}

// Compute each address from the burst descriptor instead of buffering every beat.
fn beat_address(b: &AxiBurst, index: u32) -> u64 {
    let stride: u64 = 0x1 << b.size;
    let next = b.address as u64 + index as u64 * stride;
    if b.kind == 0 {
        return b.address as u64;
    }
    if b.kind == 2 {
        let span = b.count as u64 * stride;
        let base = b.address as u64 / span * span;
        return base + (next - base) % span;
    }
    next
}

fn start_burst(
    b: &mut AxiBurst,
    address: u32,
    length: u32,
    size: u32,
    kind: u32,
    id: u32,
    lock: bool,
    width: u32,
) {
    b.active = true;
    b.valid = false;
    b.address = address;
    if length < 256 {
        b.count = length + 1;
    } else {
        b.count = 256;
    }
    b.index = 0;
    b.size = size;
    b.kind = kind;
    b.id = id;
    b.error = STATUS_ACCESS_ERROR;
    if lanes(address as u64, size) == 0
        || length > 255
        || kind > 2
        || lock
        || id >= 1 << width
        || kind == 0 && b.count > 16
        || kind == 2 && b.count != 2 && b.count != 4 && b.count != 8 && b.count != 16
    {
        return;
    }
    for beat in 0..b.count {
        let a = beat_address(b, beat);
        if a / 4096 != (address / 4096) as u64
            || (a + (1 << size) - 1) / 4096 != (address / 4096) as u64
        {
            return;
        }
    }
    b.error = STATUS_OK;
    b.valid = true;
}

// A one-beat elastic W buffer allows write data to arrive before its address.
fn bus_tick(m: &mut Model, s: &mut BusState, i: &Input, o: &mut Output) {
    if i.reset {
        return;
    }
    o.aw_ready = !s.aw.active && !s.bvalid;
    o.w_ready = !s.wbuf && !s.bvalid;
    o.ar_ready = !s.ar.active && !s.rvalid;
    o.b_valid = s.bvalid;
    o.r_valid = s.rvalid;
    if s.bvalid {
        o.bid = s.bid;
        o.b_resp = s.bresp;
        if i.b_ready {
            s.bvalid = false;
        }
    }
    if s.rvalid {
        o.rid = s.rid;
        o.r_data = s.rdata;
        o.r_resp = s.rresp;
        o.r_last = s.rlast;
        if i.r_ready {
            if s.rlast {
                s.ar.active = false;
            }
            s.rvalid = false;
        }
    }
    if i.aw_valid && o.aw_ready {
        start_burst(&mut s.aw, i.aw_addr, i.aw_len, i.aw_size, i.aw_burst, i.awid, i.aw_lock, m.config.id_width);
    }
    if i.ar_valid && o.ar_ready {
        start_burst(&mut s.ar, i.ar_addr, i.ar_len, i.ar_size, i.ar_burst, i.arid, i.ar_lock, m.config.id_width);
    }
    if i.w_valid && o.w_ready {
        s.wbuf = true;
        s.wdata = i.w_data;
        s.strobe = i.w_strb;
        s.last = i.w_last;
    }
    if s.aw.active && s.wbuf {
        let b = &mut s.aw;
        let last_beat = b.index + 1 == b.count;
        let mut status: Status = STATUS_OK;
        // Keep processing valid beats after a prior per-beat error.
        if last_beat != s.last {
            status = STATUS_ACCESS_ERROR;
        } else if b.valid {
            let address = beat_address(b, b.index) as u32;
            let lane_mask = lanes(address as u64, b.size);
            if s.strobe & !lane_mask != 0 {
                status = STATUS_ACCESS_ERROR;
            } else {
                status = write_word(m, address, s.strobe, s.wdata);
            }
        }
        if status > b.error {
            b.error = status;
        }
        b.index += 1;
        s.wbuf = false;
        if last_beat || s.last {
            b.active = false;
            s.bvalid = true;
            s.bid = b.id;
            s.bresp = b.error;
        }
    } else if s.ar.active && !s.rvalid {
        let b = &mut s.ar;
        s.rdata = 0;
        s.rresp = b.error;
        if b.error == STATUS_OK {
            let address = beat_address(b, b.index) as u32;
            s.rresp = read_word(m, address, lanes(address as u64, b.size), true, &mut s.rdata);
        }
        s.rvalid = true;
        b.index += 1;
        s.rlast = b.index == b.count;
        s.rid = b.id;
    }
}

// Keep unmapped addresses distinct from access errors for protocols with both codes.
fn in_window(m: &Model, address: u32) -> bool {
    address >= m.config.base_addr && ((address - m.config.base_addr) as u64) < m.window
}

fn read_word(m: &mut Model, address: u32, strobe: u32, commit: bool, value: &mut u32) -> Status {
    *value = 0;
    if !in_window(m, address) {
        return STATUS_DECODE_ERROR;
    }
    if strobe > 15 {
        return STATUS_ACCESS_ERROR;
    }
    let offset = address - m.config.base_addr & !0x3;
    let status = core_read(m, offset, strobe, commit, value);
    *value &= byte_mask(strobe);
    status
}

fn access_word(m: &mut Model, address: u32, strobe: u32, data: u32, commit: bool) -> Status {
    if !in_window(m, address) {
        return STATUS_DECODE_ERROR;
    }
    if strobe > 15 {
        return STATUS_ACCESS_ERROR;
    }
    let offset = address - m.config.base_addr & !0x3;
    core_write(m, offset, strobe, data, commit)
}

fn write_word(m: &mut Model, address: u32, strobe: u32, data: u32) -> Status {
    access_word(m, address, strobe, data, true)
}

fn drive_transfer(
    m: &mut Model,
    write: bool,
    address: u32,
    size: u32,
    mask: u32,
    value: &mut u32,
) -> Status {
    let mut i: Input = Input::default();
    i.aw_valid = write;
    i.w_valid = write;
    i.ar_valid = !write;
    i.aw_addr = address;
    i.ar_addr = address;
    i.aw_size = size;
    i.ar_size = size;
    i.aw_burst = 1;
    i.ar_burst = 1;
    i.w_last = true;
    i.w_strb = mask;
    i.w_data = *value;
    i.b_ready = true;
    i.r_ready = true;
    let mut accepted = false;
    for _ in 0..m.config.timeout {
        let o = m.tick(i);
        if accepted && write && o.b_valid {
            return o.b_resp;
        }
        if accepted && !write && o.r_valid {
            *value = o.r_data;
            return o.r_resp;
        }
        i.aw_valid = i.aw_valid && !o.aw_ready;
        i.w_valid = i.w_valid && !o.w_ready;
        i.ar_valid = i.ar_valid && !o.ar_ready;
        accepted = !i.aw_valid && !i.w_valid && !i.ar_valid;
    }
    STATUS_TIMEOUT
}

const ADDRESS_LIMIT: u64 = 4294967296;

// bit encodes a hardware flag in a register or signal word.
fn bit(value: bool) -> u32 {
    if value {
        return 1;
    }
    0
}

// Discard packets and discovery state without reallocating queue storage.
fn core_reset(m: &mut Model) {
    for ep in &mut m.core.endpoints {
        let tx = std::mem::take(&mut ep.tx.entries);
        let rx = std::mem::take(&mut ep.rx.entries);
        *ep = Endpoint::default();
        ep.tx.entries = tx;
        ep.rx.entries = rx;
    }
}

fn endpoint_for(endpoints: &mut [Endpoint], offset: u32) -> Option<&mut Endpoint> {
    let index = offset / MPI_ENDPOINT_STRIDE;
    let register = offset % MPI_ENDPOINT_STRIDE;
    if index == 0 || (register != MPI_DATA && register != MPI_STATUS) {
        return None;
    }
    endpoints.get_mut(index as usize - 1)
}

// DATA reports a complete packet length first, then returns one payload word per read.
fn core_read(m: &mut Model, offset: u32, strobe: u32, commit: bool, value: &mut u32) -> Status {
    if offset == 0 {
        *value = m.config.endpoints;
        return STATUS_OK;
    }

    let Some(ep) = endpoint_for(&mut m.core.endpoints, offset) else {
        return STATUS_DECODE_ERROR;
    };
    if offset % MPI_ENDPOINT_STRIDE == MPI_STATUS {
        *value = bit(ep.rx.count != 0) | (bit(ep.tx.count != 0 || ep.has_control) << 1);
        return STATUS_OK;
    }
    if strobe != 15 {
        return STATUS_ACCESS_ERROR;
    }
    let depth = m.config.depth;
    if ep.rx_remaining != 0 {
        *value = ep.rx.entries[ep.rx.head as usize].data as u32;
        if commit {
            queue_pop(&mut ep.rx, depth);
            ep.rx_remaining -= 1;
        }
    } else {
        for n in 0..ep.rx.count {
            if ep.rx.entries[((ep.rx.head + n) % depth) as usize].last {
                if commit {
                    ep.rx_remaining = n + 1;
                }
                *value = (n + 1) as u32;
                break;
            }
        }
    }
    STATUS_OK
}

// Reserve packet capacity before exposing its payload to the NoC output port.
fn core_write(m: &mut Model, offset: u32, strobe: u32, data: u32, commit: bool) -> Status {
    if offset == 0 {
        return if strobe == 0 { STATUS_OK } else { STATUS_ACCESS_ERROR };
    }
    let Some(ep) = endpoint_for(&mut m.core.endpoints, offset) else {
        return STATUS_DECODE_ERROR;
    };
    if strobe == 0 {
        return STATUS_OK;
    }
    if offset % MPI_ENDPOINT_STRIDE == MPI_STATUS {
        if commit && (strobe & 1 != 0) {
            ep.enabled = true;
        }
        return STATUS_OK;
    }
    if strobe != 15 {
        return STATUS_ACCESS_ERROR;
    }
    let depth = m.config.depth;
    if ep.tx_left == 0 && (data == 0 || u64::from(data) > (depth - ep.tx.count) as u64) {
        return STATUS_ACCESS_ERROR;
    }
    if commit {
        if ep.tx_left == 0 {
            ep.tx_left = data as isize;
        } else {
            ep.tx_left -= 1;
            queue_push(&mut ep.tx, depth, u64::from(data), ep.tx_left == 0);
        }
    }
    STATUS_OK
}

impl Default for Config {
    fn default() -> Self {
        Self {
            base_addr: 0,
            wait_states: 0,
            id_width: 4,
            timeout: 32,
            word_addressed: false,
            endpoints: 1,
            flit_width: 32,
            depth: 16,
        }
    }
}

impl Model {
    /// Validates the configuration and initializes an independent cycle model.
    pub fn new(c: Config) -> Result<Self, &'static str> {
        if c.base_addr % 4 != 0 || !(1..=16).contains(&c.id_width) || c.timeout == 0 {
            return Err("invalid bus configuration");
        }
        if !(1..=MAX_ENDPOINTS as u32).contains(&c.endpoints) || c.depth < 1
            || c.depth as usize > isize::MAX as usize / (2 * std::mem::size_of::<Flit>())
            || !(32..=64).contains(&c.flit_width)
        {
            return Err("invalid network endpoint configuration");
        }
        let window = u64::from(c.endpoints) * u64::from(MPI_ENDPOINT_STRIDE) + 8;
        if u64::from(c.base_addr) + window > ADDRESS_LIMIT {
            return Err("peripheral window exceeds the bus address space");
        }
        let mut model = Self {
            config: c,
            core: CoreState {
                endpoints: (0..c.endpoints).map(|_| Endpoint {
                    tx: FlitQueue { entries: vec![Flit::default(); c.depth as usize], ..FlitQueue::default() },
                    rx: FlitQueue { entries: vec![Flit::default(); c.depth as usize], ..FlitQueue::default() },
                    ..Endpoint::default()
                }).collect(),
                flit_mask: u64::MAX >> (64 - c.flit_width),
            },
            ports: vec![BusState::default(); 1],
            cycle: 0,
            window,
        };
        core_reset(&mut model);
        Ok(model)
    }

    /// Samples the outputs for one bus cycle, then advances model state.
    pub fn tick(&mut self, input: Input) -> Output {
        if input.reset {
            self.ports.fill(BusState::default());
            core_reset(self);
        }
        let mut state = self.ports[0];
        let mut out = Output::default();
        core_before(self, &input, &mut out);
        bus_tick(self, &mut state, &input, &mut out);
        self.ports[0] = state;
        if !input.reset {
            core_after(self, &input, &out);
        }
        self.cycle = self.cycle.wrapping_add(1);
        out
    }

    /// Returns the number of elapsed model clocks.
    pub fn cycle(&self) -> u64 {
        self.cycle
    }

    /// Reads a right-justified value through the bus at the supplied byte offset.
    pub fn read(&mut self, offset: u32, bytes: u32) -> (u32, Status) {
        let mut value = 0;
        let status = self.transfer(false, offset, bytes, &mut value);
        (value, status)
    }

    /// Writes a right-justified value through the bus at the supplied byte offset.
    pub fn write(&mut self, offset: u32, bytes: u32, mut value: u32) -> Status {
        self.transfer(true, offset, bytes, &mut value)
    }

    /// Inspects a word by absolute byte address without consuming data or advancing the clock.
    pub fn peek(&mut self, address: u32) -> (u32, Status) {
        let mut value = 0;
        let status = read_word(self, address, 15, false, &mut value);
        (value, status)
    }

    fn transfer(&mut self, write: bool, offset: u32, bytes: u32, value: &mut u32) -> Status {
        let size = match bytes {
            1 => 0,
            2 => 1,
            4 => 2,
            _ => return STATUS_ACCESS_ERROR,
        };
        let address = u64::from(self.config.base_addr) + u64::from(offset);
        let mask = lanes(address, size);
        if mask == 0 || (write && bytes < 4 && *value >= (1 << (8 * bytes))) {
            return STATUS_ACCESS_ERROR;
        }
        let shift = 8 * (address & 3);
        let mut data = if write { *value << shift } else { 0 };
        let status = drive_transfer(self, write, address as u32, size, mask, &mut data);
        if status == STATUS_OK && !write {
            *value = (data & byte_mask(mask)) >> shift;
        }
        status
    }
}
