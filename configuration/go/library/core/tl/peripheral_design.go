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

// Package peripheral_design models the MPI peripheral on TL.
package peripheral_design

import "fmt"

// Status is the result of an MMIO or blocking bus transaction.
type Status uint32

const (
	StatusOK          = 0
	StatusAccessError = 2
	StatusDecodeError = 3
	StatusTimeout     = 4
)

// Config controls the address window, bus timing, and peripheral capacity.
type Config struct {
	BaseAddr      uint32
	WaitStates    uint32
	IDWidth       uint32
	Timeout       uint32
	WordAddressed bool
	Endpoints     uint32
	FlitWidth     uint32
	Depth         int
}

// Packet length and payload share the DATA register. STATUS enables discovery replies.

const (
	MPIEndpointStride = 8192
	MPIData           = 0
	MPIStatus         = 4
	MaxEndpoints      = 127
)

// NoCInput contains the NoC signals supplied to one endpoint.
type NoCInput struct {
	InValid  bool
	InLast   bool
	OutReady bool
	InFlit   uint64
}

// NoCOutput contains the NoC signals driven by one endpoint.
type NoCOutput struct {
	InReady  bool
	OutValid bool
	OutLast  bool
	OutFlit  uint64
}

// Input models tileLink UL A opcodes are 0 (PutFullData), 1 (PutPartialData) and 4 (Get).
type Input struct {
	Reset    bool
	AValid   bool
	ACorrupt bool
	DReady   bool
	AAddress uint32
	AData    uint32
	AOpcode  uint32
	AParam   uint32
	ASize    uint32
	ASource  uint32
	AMask    uint32
	// NULL supplies inactive signals for all configured endpoints.
	NoC [MaxEndpoints]NoCInput
}

// Output contains the observed signals for a bus cycle.
type Output struct {
	AReady   bool
	DValid   bool
	DDenied  bool
	DCorrupt bool
	DData    uint32
	DOpcode  uint32
	DParam   uint32
	DSize    uint32
	DSource  uint32
	DSink    uint32
	IRQ      bool
	NoC      [MaxEndpoints]NoCOutput
}

type busState struct {
	valid  bool
	denied bool
	get    bool
	data   uint32
	size   uint32
	source uint32
}

type flit struct {
	data uint64
	last bool
}

type flitQueue struct {
	entries []flit
	head    int
	count   int
	staged  int
}

type endpoint struct {
	tx           flitQueue
	rx           flitQueue
	txLeft       int
	rxRemaining  int
	discard      bool
	enabled      bool
	wasEnabled   bool
	dataLocked   bool
	hasControl   bool
	sendsControl bool
	query        bool
	control      uint64
}

type coreState struct {
	endpoints []endpoint
	flitMask  uint64
}

// Model holds the peripheral and bus state.
type Model struct {
	config Config
	core   coreState
	ports  []busState
	cycle  uint64
	window uint64
}

// Expand four byte enables to the corresponding little-endian data lanes.
func byteMask(strobe uint32) uint32 {
	var mask uint32
	for lane := uint32(0); lane < 4; lane++ {
		if strobe&(1<<lane) != 0 {
			mask |= 0xff << (8 * lane)
		}
	}
	return mask
}

// Convert a naturally aligned size code into a nonzero byte-lane mask.
func lanes(address uint64, size uint32) uint32 {
	if size > 2 || address > 0xffffffff {
		return 0
	}
	var bytes uint32 = 1 << size
	if address&uint64(bytes-1) != 0 {
		return 0
	}
	return (1<<bytes - 1) << (address & 3)
}

// Allocate independent packet queues for each endpoint.
func coreInit(m *Model) bool {
	c := m.config
	if c.Endpoints < 1 || c.Endpoints > MaxEndpoints || c.Depth < 1 ||
		c.Depth > int(^uint(0)>>1)/32 || c.FlitWidth < 32 || c.FlitWidth > 64 {
		return false
	}
	m.window = uint64(c.Endpoints)*MPIEndpointStride + 8
	if uint64(c.BaseAddr)+m.window > addressLimit {
		return false
	}
	m.core.endpoints = make([]endpoint, c.Endpoints)
	for k := range m.core.endpoints {
		p := &m.core.endpoints[k]
		p.tx.entries = make([]flit, c.Depth)
		p.rx.entries = make([]flit, c.Depth)
	}
	m.core.flitMask = ^uint64(0) >> (64 - c.FlitWidth)
	return true
}

// Discard complete and partial packets while retaining queue storage.
func coreReset(m *Model) {
	for k := range m.core.endpoints {
		p := &m.core.endpoints[k]
		tx, rx := p.tx.entries, p.rx.entries
		*p = endpoint{}
		p.tx.entries, p.rx.entries = tx, rx
	}
}

// Complete packets precede any partially staged packet in the same ring.
func queuePush(q *flitQueue, depth int, data uint64, last bool) {
	f := &q.entries[(q.head+q.count+q.staged)%depth]
	f.data = data
	f.last = last
	q.staged++
	if last {
		q.count += q.staged
		q.staged = 0
	}
}

func queuePop(q *flitQueue, depth int) {
	q.head = (q.head + 1) % depth
	q.count--
}

func endpointFor(m *Model, offset uint32) *endpoint {
	index := offset / MPIEndpointStride
	reg := offset % MPIEndpointStride
	if index != 0 && (reg == MPIData || reg == MPIStatus) {
		return &m.core.endpoints[index-1]
	}
	return nil
}

// Report the length first, then dequeue one flit per DATA read.
func coreRead(m *Model, offset uint32, strobe uint32, commit bool, value *uint32) Status {
	if offset == 0 {
		*value = m.config.Endpoints
		return StatusOK
	}
	e := endpointFor(m, offset)
	if e == nil {
		return StatusDecodeError
	}
	if offset%MPIEndpointStride == MPIStatus {
		*value = uint32(int(bit(e.rx.count != 0)) | int(bit(e.tx.count != 0 || e.hasControl))<<1)
		return StatusOK
	}
	if strobe != 15 {
		return StatusAccessError
	}
	if e.rxRemaining != 0 {
		*value = uint32(e.rx.entries[e.rx.head].data)
		if commit {
			queuePop(&e.rx, m.config.Depth)
			e.rxRemaining--
		}
	} else {
		for n := 0; n < e.rx.count; n++ {
			if e.rx.entries[(e.rx.head+n)%m.config.Depth].last {
				if commit {
					e.rxRemaining = n + 1
				}
				*value = uint32(n + 1)
				break
			}
		}
	}
	return StatusOK
}

func coreWrite(m *Model, offset uint32, strobe uint32, data uint32, commit bool) Status {
	e := endpointFor(m, offset)
	if offset != 0 && e == nil {
		return StatusDecodeError
	}
	if strobe == 0 {
		return StatusOK
	}
	if offset == 0 {
		return StatusAccessError
	}
	if offset%MPIEndpointStride == MPIStatus {
		if commit && strobe&1 != 0 {
			e.enabled = true
		}
		return StatusOK
	}
	if strobe != 15 {
		return StatusAccessError
	}
	if e.txLeft == 0 && (data == 0 || uint64(data) > uint64(m.config.Depth-e.tx.count)) {
		return StatusAccessError
	}
	if !commit {
		return StatusOK
	}
	if e.txLeft == 0 {
		e.txLeft = int(data)
	} else {
		e.txLeft--
		queuePush(&e.tx, m.config.Depth, uint64(data), e.txLeft == 0)
	}
	return StatusOK
}

// Retain a data packet's output grant until its final flit is accepted.
func coreBefore(m *Model, i *Input, o *Output) {
	if i.Reset {
		return
	}
	for k := uint32(0); k < m.config.Endpoints; k++ {
		in := &i.NoC[k]
		out := &o.NoC[k]
		e := &m.core.endpoints[k]
		e.wasEnabled = e.enabled
		e.query = in.InValid && in.InLast && e.rx.staged == 0 && !e.discard && in.InFlit>>24&7 == 7 && in.InFlit&1 == 0
		e.sendsControl = e.hasControl && !e.dataLocked
		if e.query {
			out.InReady = !e.hasControl
		} else {
			out.InReady = e.discard || e.rx.count+e.rx.staged < m.config.Depth
		}
		out.OutValid = e.sendsControl || e.tx.count != 0
		if e.sendsControl {
			out.OutLast = true
			out.OutFlit = e.control
		} else if e.tx.count != 0 {
			out.OutLast = e.tx.entries[e.tx.head].last
			out.OutFlit = e.tx.entries[e.tx.head].data
		}
		o.IRQ = o.IRQ || e.rx.count != 0
	}
}

// Accept network traffic using pre-edge ready/valid. Drop an oversized packet through LAST.
func coreAfter(m *Model, i *Input, o *Output) {
	for k := uint32(0); k < m.config.Endpoints; k++ {
		in := &i.NoC[k]
		out := &o.NoC[k]
		e := &m.core.endpoints[k]
		if out.OutValid {
			if e.sendsControl {
				if in.OutReady {
					e.hasControl = false
				}
			} else {
				e.dataLocked = !(in.OutReady && out.OutLast)
				if in.OutReady {
					queuePop(&e.tx, m.config.Depth)
				}
			}
		}
		if !in.InValid || !out.InReady {
			continue
		}
		data := in.InFlit & m.core.flitMask
		if e.query {
			dest := data >> 27 & 31
			src := data >> 19 & 31
			e.control = data&^uint64(0x1f<<27|0x1f<<19|3) | src<<27 | dest<<19 | uint64(bit(e.wasEnabled)<<1) | 1
			e.hasControl = true
		} else if e.discard {
			e.discard = !in.InLast
		} else if e.rx.staged == m.config.Depth-1 && !in.InLast {
			e.rx.staged = 0
			e.discard = true
		} else {
			queuePush(&e.rx, m.config.Depth, data, in.InLast)
		}
	}
}

// Keep the D response stable until the initiator accepts it.
func busTick(m *Model, s *busState, i *Input, o *Output) {
	if i.Reset {
		return
	}
	o.AReady = !s.valid
	if s.valid {
		o.DValid = true
		if s.get {
			o.DOpcode = 1
		} else {
			o.DOpcode = 0
		}
		o.DSize = s.size
		o.DSource = s.source
		o.DDenied = s.denied
		o.DCorrupt = s.denied && s.get
		o.DData = s.data
		if i.DReady {
			s.valid = false
		}
	}
	if i.AValid && o.AReady {
		laneMask := lanes(uint64(i.AAddress), i.ASize)
		get := i.AOpcode == 4
		full := i.AOpcode == 0
		partial := i.AOpcode == 1
		var status Status = StatusAccessError
		s.data = 0
		if laneMask != 0 && i.AParam == 0 && !i.ACorrupt && i.AMask <= 15 && i.ASource < 1<<m.config.IDWidth && ((get || full) && i.AMask == laneMask || partial && i.AMask&^laneMask == 0) {
			if get {
				status = readWord(m, i.AAddress, laneMask, true, &s.data)
			} else {
				status = writeWord(m, i.AAddress, i.AMask, i.AData)
			}
		}
		s.valid = true
		s.denied = status != StatusOK
		s.get = get
		s.size = i.ASize
		s.source = i.ASource
	}
}

// DefaultConfig returns the reference configuration for this model.
func DefaultConfig() Config {
	var options Config
	options.BaseAddr = 0
	options.IDWidth = 4
	options.Timeout = 32
	options.Endpoints = 1
	options.FlitWidth = 32
	options.Depth = 16
	return options
}

// Keep unmapped addresses distinct from access errors for protocols with both codes.
func inWindow(m *Model, address uint32) bool {
	return address >= m.config.BaseAddr && uint64(address-m.config.BaseAddr) < m.window
}

func readWord(m *Model, address uint32, strobe uint32, commit bool, value *uint32) Status {
	*value = 0
	if !inWindow(m, address) {
		return StatusDecodeError
	}
	if strobe > 15 {
		return StatusAccessError
	}
	offset := (address - m.config.BaseAddr) &^ uint32(0x3)
	status := coreRead(m, offset, strobe, commit, value)
	*value &= byteMask(strobe)
	return status
}

func accessWord(m *Model, address uint32, strobe uint32, data uint32, commit bool) Status {
	if !inWindow(m, address) {
		return StatusDecodeError
	}
	if strobe > 15 {
		return StatusAccessError
	}
	offset := (address - m.config.BaseAddr) &^ uint32(0x3)
	return coreWrite(m, offset, strobe, data, commit)
}

func writeWord(m *Model, address uint32, strobe uint32, data uint32) Status {
	return accessWord(m, address, strobe, data, true)
}

// Cycle returns the number of completed model clocks.
func (m *Model) Cycle() uint64 {
	return m.cycle
}

// Tick samples the outputs for the current bus cycle and then advances one clock.
func (m *Model) Tick(i Input) Output {
	reset := i.Reset
	s := &m.ports[0]
	if reset {
		for k := range m.ports {
			m.ports[k] = busState{}
		}
		coreReset(m)
	}
	var o Output
	coreBefore(m, &i, &o)
	busTick(m, s, &i, &o)
	if !reset {
		coreAfter(m, &i, &o)
	}
	m.cycle++
	return o
}

func (m *Model) transfer(write bool, offset uint32, bytes uint32, value *uint32) Status {
	if m == nil || value == nil || bytes != 1 && bytes != 2 && bytes != 4 {
		return StatusAccessError
	}
	address := uint64(m.config.BaseAddr) + uint64(offset)
	var size uint32
	if bytes == 4 {
		size = 2
	} else {
		size = bytes - 1
	}
	mask := lanes(address, size)
	if mask == 0 || write && bytes < 4 && *value > 1<<(8*bytes)-1 {
		return StatusAccessError
	}
	shift := uint32(8 * (address & 3))
	var data uint32
	if write {
		data = *value << shift
	} else {
		data = 0
	}
	status := driveTransfer(m, write, uint32(address), size, mask, &data)
	if status == StatusOK && !write {
		*value = data & byteMask(mask) >> shift
	}
	return status
}

func driveTransfer(m *Model, write bool, address uint32, size uint32, mask uint32, value *uint32) Status {
	var i Input
	i.AValid = true
	i.AAddress = address
	if write {
		i.AOpcode = 0
	} else {
		i.AOpcode = 4
	}
	i.ASize = size
	i.AMask = mask
	i.AData = *value
	i.DReady = true
	accepted := false
	for cycle := uint32(0); cycle < m.config.Timeout; cycle++ {
		o := m.Tick(i)
		if accepted && o.DValid {
			if !write {
				*value = o.DData
			}
			if o.DDenied {
				return StatusAccessError
			}
			return StatusOK
		}
		if o.AReady {
			accepted = true
			i.AValid = false
		}
	}
	return StatusTimeout
}

const addressLimit = 1 << 32

// New validates the configuration and creates an independent model.
func New(c Config) (*Model, error) {
	m := &Model{config: c}
	if c.BaseAddr%4 != 0 || c.IDWidth < 1 || c.IDWidth > 16 || c.Timeout == 0 ||
		!coreInit(m) || uint64(c.BaseAddr)+m.window > addressLimit {
		return nil, fmt.Errorf("invalid MPI/TL configuration")
	}
	m.ports = make([]busState, 1)
	coreReset(m)
	return m, nil
}

// Read performs a blocking bus transfer at a byte offset from the base address.
// Drive the bus with Tick for cycle-level control. Read assumes an idle bus.
func (m *Model) Read(offset uint32, bytes uint32) (uint32, Status) {
	var value uint32
	status := m.transfer(false, offset, bytes, &value)
	return value, status
}

// Write performs a blocking bus transfer with right-justified data.
func (m *Model) Write(offset uint32, bytes uint32, value uint32) Status {
	return m.transfer(true, offset, bytes, &value)
}

// Peek inspects a full MMIO word without side effects or advancing the clock.
func (m *Model) Peek(address uint32) (uint32, Status) {
	var value uint32
	status := readWord(m, address, 15, false, &value)
	return value, status
}

// bit encodes a hardware flag in a register or signal word.
func bit(value bool) uint32 {
	if value {
		return 1
	}
	return 0
}
