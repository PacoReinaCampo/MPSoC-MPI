###################################################################################
## Copyright (c) 2022-2023 by the author(s)                                      ##
##                                                                               ##
## Permission is hereby granted, free of charge, to any person obtaining a copy  ##
## of this software and associated documentation files (the "Software"), to deal ##
## in the Software without restriction, including without limitation the rights  ##
## to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     ##
## copies of the Software, and to permit persons to whom the Software is         ##
## furnished to do so, subject to the following conditions:                      ##
##                                                                               ##
## The above copyright notice and this permission notice shall be included in    ##
## all copies or substantial portions of the Software.                           ##
##                                                                               ##
## THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    ##
## IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      ##
## FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   ##
## AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        ##
## LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, ##
## OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     ##
## THE SOFTWARE.                                                                 ##
##                                                                               ##
## ============================================================================= ##
## Author(s):                                                                    ##
##   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           ##
##                                                                               ##
###################################################################################

"""Cycle-based MPI endpoint with the HDL discovery and packet registers.

Each network argument and result contains one entry per endpoint, starting at
endpoint zero. A tick returns pre-edge bus and NoC outputs, then commits the
bus access and the NoC handshakes at the simulated clock edge.
"""

from collections import deque


ENDPOINT_STRIDE = 0x2000
REG_DATA = 0
REG_STATUS = 4


class BusAccessError(ValueError):
    """An unmapped register or an unsupported register access."""

    def __init__(self, message, decode=False):
        super().__init__(message)
        self.decode = decode


class Endpoint:
    """Maintain complete transmit and receive queues and one partial packet per direction."""

    def __init__(self):
        self.tx = deque()
        self.tx_stage = []
        self.tx_left = 0
        self.rx = deque()
        self.rx_stage = []
        self.rx_remaining = 0
        self.discard = False
        self.enabled = False
        self.data_locked = False
        self.control = None

    def is_query(self, flit, last):
        return not self.rx_stage and not self.discard and last and (flit >> 24) & 7 == 7 and not flit & 1


class MPIBus:
    """Implement the shared register window and parallel NoC interfaces."""

    def __init__(self, base_addr=0, *, endpoints=1, depth=16, flit_width=32):
        if not isinstance(endpoints, int) or not 1 <= endpoints <= 127:
            raise ValueError('Endpoint count must be between 1 and 127')
        if not isinstance(depth, int) or depth < 1:
            raise ValueError('FIFO depth must be positive')
        if not isinstance(flit_width, int) or not 32 <= flit_width <= 64:
            raise ValueError('NoC flit width must be between 32 and 64 bits')
        self.window_size = endpoints * ENDPOINT_STRIDE + 8
        if not isinstance(base_addr, int) or not 0 <= base_addr <= 2**32 - self.window_size or base_addr % 4:
            raise ValueError('The register window must be aligned and fit in the address space')
        self.base_addr = base_addr
        self.endpoint_count = endpoints
        self.depth = depth
        self.flit_width = flit_width
        self.reset_core()

    def reset_core(self):
        self._endpoints = [Endpoint() for _ in range(self.endpoint_count)]

    def decode(self, address):
        if not isinstance(address, int) or not self.base_addr <= address < self.base_addr + self.window_size:
            raise BusAccessError('Unmapped register address', decode=True)
        offset = (address - self.base_addr) & ~3
        index, register = divmod(offset, ENDPOINT_STRIDE)
        if not (offset == 0 or (index > 0 and register in (REG_DATA, REG_STATUS))):
            raise BusAccessError('Unmapped register address', decode=True)
        return offset

    @staticmethod
    def lanes(address, size):
        """Select natural byte lanes for a 1-, 2-, or 4-byte transfer."""
        if (not isinstance(size, int) or size not in (0, 1, 2) or not isinstance(address, int)
                or not 0 <= address <= 0xFFFFFFFF or address % (1 << size)):
            raise BusAccessError('Unsupported transfer size or alignment')
        return ((1 << (1 << size)) - 1) << (address & 3)

    @staticmethod
    def byte_mask(strobe):
        if not isinstance(strobe, int) or not 0 <= strobe <= 15:
            raise BusAccessError('Invalid byte enable')
        return sum(0xFF << (8 * lane) for lane in range(4) if strobe & (1 << lane))

    def read_word(self, address, lanes=15, *, commit=True):
        offset = self.decode(address)
        mask = self.byte_mask(lanes)
        if offset == 0:
            return self.endpoint_count & mask
        index, register = divmod(offset, ENDPOINT_STRIDE)
        ep = self._endpoints[index - 1]
        if register == REG_STATUS:
            flags = bool(ep.rx) | (int(bool(ep.tx) or ep.control is not None) << 1)
            return flags & mask
        if lanes != 15:
            raise BusAccessError('Packet DATA requires a full register read')
        if ep.rx_remaining:
            flit, _ = ep.rx[0]
            if commit:
                ep.rx.popleft()
                ep.rx_remaining -= 1
            return flit & 0xFFFFFFFF
        for length, (_, last) in enumerate(ep.rx, 1):
            if last:
                if commit:
                    ep.rx_remaining = length
                return length
        return 0

    def write_word(self, address, data, strobe=15, *, commit=True):
        offset = self.decode(address)
        self.byte_mask(strobe)
        if not isinstance(data, int) or not 0 <= data <= 0xFFFFFFFF:
            raise BusAccessError('Invalid write data')
        if strobe == 0:
            return
        if offset == 0:
            raise BusAccessError('Discovery is a read-only register')
        index, register = divmod(offset, ENDPOINT_STRIDE)
        ep = self._endpoints[index - 1]
        if register == REG_STATUS:
            if commit and strobe & 1:
                ep.enabled = True
            return
        if strobe != 15:
            raise BusAccessError('Packet DATA requires all four byte lanes')
        if not ep.tx_left and not 1 <= data <= self.depth - len(ep.tx):
            raise BusAccessError('Invalid packet length or insufficient FIFO capacity')
        if not commit:
            return
        # Reserve the packet before accepting any payload and expose it only once complete.
        if not ep.tx_left:
            ep.tx_left = data
        else:
            ep.tx_left -= 1
            ep.tx_stage.append((data, ep.tx_left == 0))
            if not ep.tx_left:
                ep.tx.extend(ep.tx_stage)
                ep.tx_stage.clear()

    def _port(self, values, maximum):
        if values is None:
            return (0,) * self.endpoint_count
        entries = (values,) if isinstance(values, int) else tuple(values)
        if len(entries) != self.endpoint_count or any(
                not isinstance(v, int) or not 0 <= v <= maximum for v in entries):
            raise ValueError('Expected one valid value per NoC endpoint')
        return entries

    def network_outputs(self, out, reset, noc_in_valid, noc_in_last, noc_in_flit, noc_out_ready):
        valid = self._port(noc_in_valid, 1)
        last = self._port(noc_in_last, 1)
        flits = self._port(noc_in_flit, (1 << self.flit_width) - 1)
        ready = self._port(noc_out_ready, 1)
        incoming_ready, outgoing_valid, outgoing_last, outgoing_flits = [], [], [], []
        # Snapshot the selected source and discovery status before a bus access can change them.
        control_slot, query_slot, enabled = [], [], []
        for i, ep in enumerate(self._endpoints):
            query = valid[i] and ep.is_query(flits[i], last[i])
            control = ep.control is not None and not ep.data_locked
            if not reset and control:
                data, final = ep.control, True
            elif not reset and ep.tx:
                data, final = ep.tx[0]
            else:
                data, final = 0, False
            incoming_ready.append(not reset and (ep.control is None if query else
                                  ep.discard or len(ep.rx) + len(ep.rx_stage) < self.depth))
            outgoing_valid.append(not reset and (control or bool(ep.tx)))
            outgoing_last.append(final)
            outgoing_flits.append(data)
            control_slot.append(control)
            query_slot.append(query)
            enabled.append(ep.enabled)
        out.update(irq=not reset and any(ep.rx for ep in self._endpoints),
                   noc_in_ready=tuple(incoming_ready), noc_out_valid=tuple(outgoing_valid),
                   noc_out_last=tuple(outgoing_last), noc_out_flit=tuple(outgoing_flits))
        return valid, last, flits, ready, control_slot, query_slot, enabled

    def advance(self, out, network):
        valid, last, flits, ready, control_slot, query_slot, enabled = network
        for i, ep in enumerate(self._endpoints):
            if out['noc_out_valid'][i]:
                if control_slot[i]:
                    if ready[i]:
                        ep.control = None
                else:
                    # Hold the selected data flit through a stall and through the end of its packet.
                    ep.data_locked = not (ready[i] and out['noc_out_last'][i])
                    if ready[i]:
                        ep.tx.popleft()
            if not (valid[i] and out['noc_in_ready'][i]):
                continue
            if query_slot[i]:
                flit = flits[i]
                dest, src = (flit >> 27) & 31, (flit >> 19) & 31
                keep = flit & ~((31 << 27) | (31 << 19) | 3)
                ep.control = keep | (src << 27) | (dest << 19) | (int(enabled[i]) << 1) | 1
            elif ep.discard:
                ep.discard = not last[i]
            elif len(ep.rx_stage) == self.depth - 1 and not last[i]:
                # An oversized packet cannot complete. Drop it through LAST; leave older packets intact.
                ep.rx_stage.clear()
                ep.discard = True
            else:
                ep.rx_stage.append((flits[i], bool(last[i])))
                if last[i]:
                    ep.rx.extend(ep.rx_stage)
                    ep.rx_stage.clear()


OKAY, SLVERR, DECERR = 0, 2, 3
FIXED, INCR, WRAP = 0, 1, 2


class MPIAXI4(MPIBus):
    # Initialize the MPI endpoint and the AXI4 interface state.
    def __init__(self, base_addr=0, id_width=4, *, endpoints=1, depth=16, flit_width=32):
        super().__init__(base_addr, endpoints=endpoints, depth=depth, flit_width=flit_width)
        if not isinstance(id_width, int) or not 1 <= id_width <= 16:
            raise ValueError('AXI ID width must be between 1 and 16')
        self.id_width = id_width
        self._clear()

    # Discard outstanding AXI4 channel state on reset.
    def _clear(self):
        self.aw = self.ar = self.w = self.b = self.r = None

    # Validate the burst and compute beat addresses without crossing a 4 KiB boundary.
    def _burst(self, address, length, size, burst, ident, lock):
        count = length + 1
        valid = (0 <= length <= 255 and size in (0, 1, 2) and 0 <= address <= 0xFFFFFFFF
                 and not address % (1 << size) and burst in (FIXED, INCR, WRAP)
                 and not lock and 0 <= ident < 1 << self.id_width
                 and (burst != FIXED or count <= 16)
                 and (burst != WRAP or count in (2, 4, 8, 16)))
        addresses = []
        if valid:
            step = 1 << size
            boundary = address // (count * step) * (count * step)
            for i in range(count):
                a = address if burst == FIXED else address + i * step
                if burst == WRAP:
                    a = boundary + (a - boundary) % (count * step)
                addresses.append(a)
            valid = all(a // 4096 == address // 4096 and
                        (a + step - 1) // 4096 == address // 4096 for a in addresses)
        return dict(addresses=addresses if valid else [], count=max(1, min(count, 256)), index=0,
                    size=size, ident=ident, resp=OKAY if valid else SLVERR)

    # Translate an address decode or register access failure to an AXI4 response.
    @staticmethod
    def _error(exc):
        return DECERR if exc.decode else SLVERR

    # Buffer independent address and data handshakes and hold B and R responses under backpressure.
    def tick(
        self,
        *,
        awvalid=False,
        awaddr=0,
        awlen=0,
        awsize=2,
        awburst=INCR,
        awid=0,
        awlock=0,
        awcache=0,
        awprot=0,
        awqos=0,
        awregion=0,
        wvalid=False,
        wdata=0,
        wstrb=15,
        wlast=True,
        bready=False,
        arvalid=False,
        araddr=0,
        arlen=0,
        arsize=2,
        arburst=INCR,
        arid=0,
        arlock=0,
        arcache=0,
        arprot=0,
        arqos=0,
        arregion=0,
        rready=False,
        aresetn=True,
        noc_in_valid=None,
        noc_in_last=None,
        noc_in_flit=None,
        noc_out_ready=None,
    ):
        if not aresetn:
            self._clear()
            self.reset_core()
        out = dict(awready=bool(aresetn and self.aw is None and self.b is None),
                   wready=bool(aresetn and self.w is None and self.b is None),
                   arready=bool(aresetn and self.ar is None and self.r is None),
                   bvalid=self.b is not None, bid=self.b[0] if self.b else 0,
                   bresp=self.b[1] if self.b else OKAY,
                   rvalid=self.r is not None, rid=self.r[0] if self.r else 0,
                   rdata=self.r[1] if self.r else 0, rresp=self.r[2] if self.r else OKAY,
                   rlast=self.r[3] if self.r else False)
        network = self.network_outputs(out, not aresetn, noc_in_valid, noc_in_last,
                                       noc_in_flit, noc_out_ready)
        if not aresetn:
            return out
        if out['bvalid'] and bready:
            self.b = None
        if out['rvalid'] and rready:
            if self.r[3]:
                self.ar = None
            self.r = None
        if awvalid and out['awready']:
            self.aw = self._burst(awaddr, awlen, awsize, awburst, awid, awlock)
        if wvalid and out['wready']:
            self.w = (wdata, wstrb, bool(wlast))
        if arvalid and out['arready']:
            self.ar = self._burst(araddr, arlen, arsize, arburst, arid, arlock)
        # CACHE, PROT, QOS, and REGION do not affect this register window.
        # An elastic W buffer permits data to arrive before its address.
        if self.aw is not None and self.w is not None:
            t = self.aw
            data, strobe, last = self.w
            expected = t['index'] == t['count'] - 1
            if last != expected:
                t['resp'] = max(t['resp'], SLVERR)
            elif t['addresses']:
                a = t['addresses'][t['index']]
                try:
                    if strobe & ~self.lanes(a, t['size']):
                        raise BusAccessError('Strobe outside transfer lanes')
                    self.write_word(a, data, strobe)
                except BusAccessError as exc:
                    t['resp'] = max(t['resp'], self._error(exc))
            self.w = None
            t['index'] += 1
            # Early WLAST is a malformed master transaction; terminate defensively.
            if expected or last:
                self.b = (t['ident'], t['resp'])
                self.aw = None
        elif self.ar is not None and self.r is None:
            t = self.ar
            data, resp = 0, t['resp']
            if t['addresses']:
                a = t['addresses'][t['index']]
                try:
                    data = self.read_word(a, self.lanes(a, t['size']))
                except BusAccessError as exc:
                    resp = self._error(exc)
            t['index'] += 1
            self.r = (t['ident'], data, resp, t['index'] == t['count'])
        self.advance(out, network)
        return out


PeripheralDesign = MPIAXI4
