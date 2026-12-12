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

#ifndef MPSOC_MPI_AXI4_PERIPHERAL_DESIGN_HPP
#define MPSOC_MPI_AXI4_PERIPHERAL_DESIGN_HPP
#include <array>
#include <cstddef>
#include <cstdint>
#include <memory>

namespace mpsoc
{
namespace mpi
{
namespace axi4
{

enum Status {
    PERIPHERAL_OK = 0,
    PERIPHERAL_ACCESS_ERROR = 2,
    PERIPHERAL_DECODE_ERROR = 3,
    PERIPHERAL_TIMEOUT = 4
};

/* Options supplied when allocating an independent model instance. */
struct Config {
    std::uint32_t base_addr{};
    unsigned wait_states{}, id_width{}, timeout{};
    bool word_addressed{};
    unsigned endpoints{}, flit_width{};
    std::size_t depth{};
};

/* Packet length and payload share the DATA register. STATUS enables discovery replies. */
enum Register {
    MPI_ENDPOINT_STRIDE = 0x2000,
    MPI_DATA = 0,
    MPI_STATUS = 4,
    PERIPHERAL_MAX_ENDPOINTS = 127
};
struct NoCInput {
    bool in_valid{}, in_last{}, out_ready{};
    std::uint64_t in_flit{};
};
struct NoCOutput {
    bool in_ready{}, out_valid{}, out_last{};
    std::uint64_t out_flit{};
};

/* AXI4 accepts independent AW, W and AR handshakes and retains stalled responses. */
struct Input {
    bool reset{}, awvalid{}, awlock{}, wvalid{}, wlast{true}, bready{}, arvalid{}, arlock{},
        rready{};
    std::uint32_t awaddr{}, araddr{}, wdata{};
    unsigned awid{}, awlen{}, awsize{2}, awburst{1}, wstrb{15}, arid{}, arlen{}, arsize{2},
        arburst{1};
    /* Unused endpoint entries are ignored. */
    std::array<NoCInput, PERIPHERAL_MAX_ENDPOINTS> noc{};
    /* These AXI sidebands have no effect on the register window. */
    unsigned awcache{}, awprot{}, awqos{}, awregion{}, arcache{}, arprot{}, arqos{}, arregion{};
};
struct Output {
    bool awready{}, wready{}, bvalid{}, arready{}, rvalid{}, rlast{};
    std::uint32_t rdata{};
    unsigned bid{}, bresp{}, rid{}, rresp{};

    bool irq{};
    std::array<NoCOutput, PERIPHERAL_MAX_ENDPOINTS> noc{};
};

namespace detail
{
struct ModelState;
}

/* An independently owned peripheral and its AXI4 bus state. */
class PeripheralDesign
{
  public:
    static Config defaults() noexcept;

    // Allocate the model and reject invalid configuration with std::invalid_argument.
    explicit PeripheralDesign(const Config &config = defaults());
    ~PeripheralDesign();

    // Sample bus and peripheral outputs, then advance one clock.
    Output tick(const Input &input = Input{});

    // Drive a blocking 1-, 2- or 4-byte transfer with right-justified data.
    // Call while the bus is idle. A failed read leaves value unchanged.
    Status transfer(bool write, std::uint32_t offset, unsigned bytes, std::uint32_t &value);

    // Inspect a word by absolute byte address without side effects or a clock edge.
    Status peek(std::uint32_t address, std::uint32_t &value) const;
    std::uint64_t cycle() const noexcept;

  private:
    std::unique_ptr<detail::ModelState> state_;
};

} // namespace axi4
} // namespace mpi
} // namespace mpsoc

#endif // MPSOC_MPI_AXI4_PERIPHERAL_DESIGN_HPP
