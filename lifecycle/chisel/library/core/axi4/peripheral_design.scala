// Copyright (c) 2022-2023 by the author(s)
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
// Author(s):
// Paco Reina Campo <pacoreinacampo@queenfield.tech>

package lifecycle.mpi.axi4

import chisel3._
import chisel3.util._

// Normalize each bus beat into a byte-masked access to the peripheral.
class RegisterAccess extends Bundle {
  val active = Output(Bool())
  val commit = Output(Bool())
  val write = Output(Bool())
  val address = Output(UInt(32.W))
  val data = Output(UInt(32.W))
  val lanes = Output(UInt(4.W))
  val readData = Input(UInt(32.W))
  val response = Input(UInt(2.W))
}

object ByteLanes {
  def mask(lanes: UInt): UInt = Cat((3 to 0 by -1).map(lane => Fill(8, lanes(lane))))

  def aligned(address: UInt, size: UInt): Bool =
    size === 0.U || (size === 1.U && !address(0)) ||
      (size === 2.U && address(1, 0) === 0.U)

  def select(address: UInt, size: UInt): UInt = {
    val lanes = MuxLookup(size, 0.U(4.W))(Seq(0.U -> 1.U, 1.U -> 3.U, 2.U -> 15.U))
    (lanes << address(1, 0))(3, 0)
  }
}

class BusPort(val idWidth: Int = 4) extends Bundle {
  val awvalid = Input(Bool())
  val awaddr = Input(UInt(32.W))
  val awlen = Input(UInt(8.W))
  val awsize = Input(UInt(3.W))
  val awburst = Input(UInt(2.W))
  val awid = Input(UInt(idWidth.W))
  val awlock = Input(Bool())
  val wvalid = Input(Bool())
  val wdata = Input(UInt(32.W))
  val wstrb = Input(UInt(4.W))
  val wlast = Input(Bool())
  val bready = Input(Bool())
  val arvalid = Input(Bool())
  val araddr = Input(UInt(32.W))
  val arlen = Input(UInt(8.W))
  val arsize = Input(UInt(3.W))
  val arburst = Input(UInt(2.W))
  val arid = Input(UInt(idWidth.W))
  val arlock = Input(Bool())
  val rready = Input(Bool())
  val awready = Output(Bool())
  val wready = Output(Bool())
  val bvalid = Output(Bool())
  val bresp = Output(UInt(2.W))
  val bid = Output(UInt(idWidth.W))
  val arready = Output(Bool())
  val rvalid = Output(Bool())
  val rdata = Output(UInt(32.W))
  val rresp = Output(UInt(2.W))
  val rid = Output(UInt(idWidth.W))
  val rlast = Output(Bool())
}

// A single protocol endpoint. Chisel reset clears pending bus transactions.
class BusAdapter(idWidth: Int = 4) extends Module {
  require(idWidth >= 1 && idWidth <= 16)
  val io = IO(new Bundle {
    val bus = new BusPort(idWidth)
    val register = new RegisterAccess
  })
  // Store one descriptor per direction and an independent W beat.
  class Descriptor extends Bundle {
    val address = UInt(32.W)
    val remaining = UInt(8.W)
    val size = UInt(3.W)
    val burst = UInt(2.W)
    val id = UInt(idWidth.W)
    val wrapMask = UInt(32.W)
    val invalid = Bool()
  }

  def initialize(desc: Descriptor, address: UInt, length: UInt, size: UInt,
      burst: UInt, id: UInt, locked: Bool): Unit = {
    val count = length +& 1.U
    val span = (count << size)
    val wrapLength = length === 1.U || length === 3.U || length === 7.U || length === 15.U
    val extent = Mux(burst === 0.U, 1.U << size, span)
    val end = address +& extent - 1.U

    desc.address := address
    desc.remaining := length
    desc.size := size
    desc.burst := burst
    desc.id := id
    desc.wrapMask := span - 1.U
    desc.invalid := !ByteLanes.aligned(address, size) || locked || burst === 3.U ||
      (burst === 0.U && length > 15.U) || (burst === 2.U && !wrapLength) ||
      (burst =/= 2.U && end(end.getWidth - 1, 12) =/= address(31, 12))
  }

  def advance(desc: Descriptor): Unit = {
    val incremented = desc.address + (1.U << desc.size)
    val wrapped = (desc.address & ~desc.wrapMask) | (incremented & desc.wrapMask)
    desc.address := MuxLookup(desc.burst, incremented)(Seq(0.U -> desc.address, 2.U -> wrapped))
    desc.remaining := desc.remaining - 1.U
  }

  val aw = Reg(new Descriptor)
  val ar = Reg(new Descriptor)
  val hasAw = RegInit(false.B)
  val hasAr = RegInit(false.B)
  val hasW = RegInit(false.B)
  val wData = Reg(UInt(32.W))
  val wMask = Reg(UInt(4.W))
  val wLast = Reg(Bool())
  val hasB = RegInit(false.B)
  val bCode = RegInit(0.U(2.W))
  val hasR = RegInit(false.B)
  val rCode = Reg(UInt(2.W))
  val rData = Reg(UInt(32.W))
  val rLast = Reg(Bool())
  val enabled = !reset.asBool

  io.bus.awready := enabled && !hasAw && !hasB
  io.bus.arready := enabled && !hasAr && !hasR
  io.bus.wready := enabled && !hasW && !hasB
  io.bus.bvalid := enabled && hasB
  io.bus.bid := Mux(hasB, aw.id, 0.U)
  io.bus.bresp := Mux(hasB, bCode, 0.U)
  io.bus.rvalid := enabled && hasR
  io.bus.rid := Mux(hasR, ar.id, 0.U)
  io.bus.rresp := Mux(hasR, rCode, 0.U)
  io.bus.rdata := Mux(hasR, rData, 0.U)
  io.bus.rlast := hasR && rLast

  when(io.bus.awvalid && io.bus.awready) {
    initialize(aw, io.bus.awaddr, io.bus.awlen, io.bus.awsize, io.bus.awburst, io.bus.awid, io.bus.awlock)
    hasAw := true.B
    bCode := 0.U
  }
  when(io.bus.arvalid && io.bus.arready) {
    initialize(ar, io.bus.araddr, io.bus.arlen, io.bus.arsize, io.bus.arburst, io.bus.arid, io.bus.arlock)
    hasAr := true.B
  }
  when(io.bus.wvalid && io.bus.wready) {
    hasW := true.B
    wData := io.bus.wdata
    wMask := io.bus.wstrb
    wLast := io.bus.wlast
  }
  when(io.bus.bvalid && io.bus.bready) { hasB := false.B }
  when(io.bus.rvalid && io.bus.rready) {
    hasR := false.B
    when(rLast) { hasAr := false.B }
  }

  // Share the peripheral port. A write beat wins when both directions are ready.
  val writeBeat = enabled && hasAw && hasW
  val readBeat = enabled && hasAr && !hasR && !writeBeat
  val address = Mux(writeBeat, aw.address, ar.address)
  val size = Mux(writeBeat, aw.size, ar.size)
  val lanes = ByteLanes.select(address, size)
  val badWrite = aw.invalid || (wMask & ~lanes) =/= 0.U || wLast =/= (aw.remaining === 0.U)
  val malformed = Mux(writeBeat, badWrite, ar.invalid)

  io.register.active := (writeBeat || readBeat) && !malformed
  io.register.commit := io.register.active && io.register.response === 0.U
  io.register.address := address
  io.register.write := writeBeat
  io.register.data := wData
  io.register.lanes := Mux(writeBeat, wMask, lanes)
  val code = Mux(malformed, 2.U, io.register.response)

  when(writeBeat) {
    hasW := false.B
    bCode := Mux(code > bCode, code, bCode)
    when(aw.remaining === 0.U || wLast) {
      hasAw := false.B
      hasB := true.B
    }.otherwise {
      advance(aw)
    }
  }
  when(readBeat) {
    hasR := true.B
    rCode := code
    rData := Mux(code === 0.U, io.register.readData, 0.U)
    rLast := ar.remaining === 0.U
    when(ar.remaining =/= 0.U) { advance(ar) }
  }
}

// Bus reset clears protocol and peripheral state. RAM contents survive bus reset.
class PeripheralDesign(baseAddress: BigInt = 0, endpoints: Int = 1, depth: Int = 16, flitWidth: Int = 32, idWidth: Int = 4) extends Module {
  require(baseAddress >= 0 && baseAddress % 4 == 0 && baseAddress < BigInt("4294967296"))
  val io = IO(new Bundle {
    val busReset = Input(Bool())
    val bus = Vec(1, new BusPort(idWidth))
    val incoming = Vec(endpoints, Flipped(Decoupled(new Bundle {
      val flit = UInt(flitWidth.W)
      val last = Bool()
    })))
    val outgoing = Vec(endpoints, Decoupled(new Bundle {
      val flit = UInt(flitWidth.W)
      val last = Bool()
    }))
    val irq = Output(Bool())
  })

  val activeReset = reset.asBool || io.busReset
  val adapters = Seq.fill(1)(withReset(activeReset) { Module(new BusAdapter(idWidth)) })
  for (port <- 0 until 1) {
    adapters(port).io.bus <> io.bus(port)
  }

  withReset(activeReset) {
    require(endpoints >= 1 && endpoints <= 127 && depth >= 1 && flitWidth >= 32 && flitWidth <= 64)
    val ptrWidth = math.max(1, log2Ceil(depth))
    val countWidth = math.max(1, log2Ceil(depth + 1))
    def pointer(): UInt = RegInit(0.U(ptrWidth.W))
    def count(): UInt = RegInit(0.U(countWidth.W))
    def at(pointer: UInt, distance: UInt): UInt =
      if (depth == 1) 0.U else ((pointer +& distance) % depth.U)(ptrWidth - 1, 0)

    class Flit extends Bundle {
      val value = UInt(flitWidth.W)
      val last = Bool()
    }

    val endpointData = Wire(Vec(endpoints, UInt(32.W)))
    val endpointStatus = Wire(Vec(endpoints, UInt(2.W)))
    val rejectedLength = Wire(Vec(endpoints, Bool()))
    val startRead = WireDefault(false.B)
    val writeData = WireDefault(false.B)
    val enable = WireDefault(false.B)
    val selected = WireDefault(0.U(7.W))
    val payload = WireDefault(0.U(32.W))
    val readyIrq = Wire(Vec(endpoints, Bool()))
    io.irq := readyIrq.asUInt.orR

    for (i <- 0 until endpoints) {
      val tx = Reg(Vec(depth, new Flit))
      val rx = Reg(Vec(depth, new Flit))
      val txHead = pointer()
      val txTail = pointer()
      val rxHead = pointer()
      val rxTail = pointer()
      val txCount = count()
      val rxCount = count()
      val txLeft = count()
      val txPending = count()
      val rxPending = count()
      val rxLeft = count()
      val discarding = RegInit(false.B)
      val enabled = RegInit(false.B)
      val controlValid = RegInit(false.B)
      val control = Reg(UInt(flitWidth.W))
      val locked = RegInit(false.B)
      val addressed = selected === (i + 1).U

      val in = io.incoming(i)
      val out = io.outgoing(i)
      val query = in.valid && in.bits.last && !in.bits.flit(0) && in.bits.flit(26, 24) === 7.U &&
        rxPending === 0.U && !discarding
      val useControl = controlValid && !locked
      out.valid := useControl || txCount.orR
      out.bits.flit := Mux(useControl, control, Mux(txCount.orR, tx(txHead).value, 0.U))
      out.bits.last := useControl || (txCount.orR && tx(txHead).last)
      in.ready := Mux(query, !controlValid, discarding || (rxCount +& rxPending) < depth.U)
      val txPop = out.fire && !useControl
      val rxPop = addressed && startRead && rxLeft.orR
      val txPublish = WireDefault(0.U(countWidth.W))
      val rxPublish = WireDefault(0.U(countWidth.W))

      val lastSlots = VecInit((0 until depth).map { pos =>
        pos.U < rxCount && rx(at(rxHead, pos.U)).last
      })
      val packetLength = Mux(lastSlots.asUInt.orR, PriorityEncoder(lastSlots.asUInt) +& 1.U, 0.U)
      endpointData(i) := Mux(rxLeft.orR, rx(rxHead).value(31, 0), packetLength)
      endpointStatus(i) := Cat(txCount.orR || controlValid, rxCount.orR)
      rejectedLength(i) := !txLeft.orR && (payload === 0.U || payload > depth.U - txCount)
      readyIrq(i) := rxCount.orR

      when(addressed && enable) { enabled := true.B }
      when(addressed && startRead) {
        when(rxPop) {
          rxHead := at(rxHead, 1.U)
          rxLeft := rxLeft - 1.U
        }.otherwise {
          rxLeft := packetLength
        }
      }

      // Stage TX payload and publish the packet atomically when its final flit arrives.
      when(addressed && writeData) {
        when(!txLeft.orR) {
          txLeft := payload(countWidth - 1, 0)
        }.otherwise {
          val index = at(txTail, txPending)
          tx(index).value := payload
          tx(index).last := txLeft === 1.U
          txLeft := txLeft - 1.U
          when(txLeft === 1.U) {
            txPublish := txPending + 1.U
            txTail := at(index, 1.U)
            txPending := 0.U
          }.otherwise {
            txPending := txPending + 1.U
          }
        }
      }
      txCount := txCount + txPublish - txPop.asUInt
      when(txPop) { txHead := at(txHead, 1.U) }
      when(out.valid && !useControl) { locked := !(out.ready && out.bits.last) }
      when(out.fire && useControl) { controlValid := false.B }

      // Reply to discovery independently of the data FIFO and collect complete RX packets.
      when(in.fire) {
        when(query) {
          val flit = in.bits.flit
          val preserved = flit & ~((BigInt(31) << 27) | (BigInt(31) << 19) | 3).U(flitWidth.W)
          control := preserved | (flit(23, 19) << 27) | (flit(31, 27) << 19) | Cat(enabled, true.B)
          controlValid := true.B
        }.elsewhen(discarding) {
          discarding := !in.bits.last
        }.elsewhen(rxPending === (depth - 1).U && !in.bits.last) {
          rxPending := 0.U
          discarding := true.B
        }.otherwise {
          val index = at(rxTail, rxPending)
          rx(index).value := in.bits.flit
          rx(index).last := in.bits.last
          when(in.bits.last) {
            rxPublish := rxPending + 1.U
            rxTail := at(index, 1.U)
            rxPending := 0.U
          }.otherwise {
            rxPending := rxPending + 1.U
          }
        }
      }
      rxCount := rxCount + rxPublish - rxPop.asUInt
    }

    for (port <- (0 until 1).reverse) {
      val access = adapters(port).io.register
      val address = access.address
      val offset = (address - baseAddress.U(32.W)) & "hfffffffc".U
      val mask = ByteLanes.mask(access.lanes)
      val maskedData = access.data & mask
      val write = access.commit && access.write && mask.orR
      def merge(value: UInt): UInt = (value.pad(32) & ~mask) | maskedData
      def outside(window: BigInt): Bool = {
        require(baseAddress + window <= BigInt("4294967296"))
        address < baseAddress.U || offset >= window.U
      }

      val endpoint = offset >> 13
      val endpointWidth = math.max(1, log2Ceil(endpoints))
      val endpointIndex = (endpoint - 1.U)(endpointWidth - 1, 0)
      val register = offset(12, 0)
      val discover = offset === 0.U
      val dataRegister = !discover && register === 0.U
      val validEndpoint = endpoint >= 1.U && endpoint <= endpoints.U &&
        (register === 0.U || register === 4.U)
      val full = access.lanes === 15.U
      val lengthRejected = if (endpoints == 1) rejectedLength(0) else rejectedLength(endpointIndex)
      val data = if (endpoints == 1) endpointData(0) else endpointData(endpointIndex)
      val status = if (endpoints == 1) endpointStatus(0) else endpointStatus(endpointIndex)
      val invalid = Mux(access.write,
        mask.orR && (discover || dataRegister && (!full || lengthRejected)),
        dataRegister && !full)
      val value = Mux(discover, endpoints.U, Mux(dataRegister, data, status))

      selected := endpoint(6, 0)
      payload := access.data
      access.readData := value & mask
      access.response := Mux((!discover && !validEndpoint) || outside(BigInt(endpoints) * 8192 + 8),
        3.U, Mux(invalid, 2.U, 0.U))
      enable := write && register === 4.U && access.lanes(0)
      writeData := write && dataRegister
      startRead := access.commit && !access.write && dataRegister
    }
  }
}
