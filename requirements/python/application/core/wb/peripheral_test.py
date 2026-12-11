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

"""Exercise the MPI register map and NoC handshakes over Wishbone."""

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "library" / "core" / "wb"))
from peripheral_design import PeripheralDesign


def main():
    model = PeripheralDesign(base_addr=0x100, endpoints=2, depth=3, flit_width=40)
    # Each tuple drives one cycle and checks the listed outputs.
    steps = [

        # Reset and discover the mapped MPI endpoints.
        (dict(rst_i=1),
         dict(noc_in_ready=(0, 0), noc_out_valid=(0, 0), irq=0)),
        (dict(),
         dict(noc_in_ready=(1, 1), noc_out_valid=(0, 0), irq=0)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x100),
         dict(ack_o=1, err_o=0, dat_o=2)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x104),
         dict(ack_o=0, err_o=1)),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x100, dat_i=1),
         dict(ack_o=0, err_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2104),
         dict(ack_o=1, err_o=0, dat_o=0)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0)),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100),
         dict(ack_o=0, err_o=1)),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=4),
         dict(ack_o=0, err_o=1)),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2104),
         dict(ack_o=1, err_o=0)),

        # Publish a complete transmit packet and reject a length that exceeds available space.
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=2),
         dict(ack_o=1, err_o=0)),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=0xa1b23456),
         dict(ack_o=1, err_o=0)),
        (dict(),
         dict(noc_out_valid=(0, 0))),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=0xabcd5555),
         dict(ack_o=1, err_o=0)),
        (dict(),
         dict(noc_out_valid=(1, 0), noc_out_flit=(0xa1b23456, 0), noc_out_last=(0, 0))),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=2),
         dict(ack_o=0, err_o=1)),

        # Hold the data packet while a discovery reply waits.
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x1f281234, 0), noc_in_last=(1, 0)),
         dict(noc_out_valid=(1, 0), noc_out_flit=(0xa1b23456, 0), noc_in_ready=(1, 1))),
        (dict(noc_in_flit=(0x1f281234, 0), noc_in_valid=(1, 0), noc_in_last=(1, 0)),
         dict(noc_in_ready=(0, 1), noc_out_flit=(0xa1b23456, 0), noc_out_valid=(1, 0))),
        (dict(noc_out_ready=(1, 0)),
         dict(noc_out_valid=(1, 0), noc_out_last=(0, 0), noc_out_flit=(0xa1b23456, 0))),
        (dict(noc_out_ready=(1, 0)),
         dict(noc_out_valid=(1, 0), noc_out_last=(1, 0), noc_out_flit=(0xabcd5555, 0))),
        (dict(noc_out_ready=(0, 0)),
         dict(noc_out_valid=(1, 0), noc_out_last=(1, 0), noc_out_flit=(0x2f181237, 0))),
        (dict(noc_out_ready=(1, 0)),
         dict(noc_out_valid=(1, 0), noc_out_last=(1, 0), noc_out_flit=(0x2f181237, 0))),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2104),
         dict(ack_o=1, err_o=0, dat_o=0)),

        # Route traffic independently on the second endpoint.
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x4100, dat_i=1),
         dict(ack_o=1, err_o=0)),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x4100, dat_i=0xf1239876),
         dict(ack_o=1, err_o=0)),
        (dict(noc_out_ready=(1, 0)),
         dict(noc_out_valid=(0, 1), noc_out_last=(0, 1), noc_out_flit=(0, 0xf1239876))),
        (dict(noc_out_ready=(0, 1)),
         dict(noc_out_valid=(0, 1), noc_out_last=(0, 1), noc_out_flit=(0, 0xf1239876))),

        # Expose received packets only after LAST and read their length before their payload.
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x7fcafe1234, 0), noc_in_last=(0, 0)),
         dict(irq=0, noc_in_ready=(1, 1))),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0)),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x1f281234, 0), noc_in_last=(1, 0)),
         dict(irq=0, noc_in_ready=(1, 1))),
        (dict(noc_in_valid=(0, 1), noc_in_flit=(0, 0x89eeeeddcc), noc_in_last=(0, 1)),
         dict(irq=1, noc_out_valid=(0, 0))),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2104),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x4104),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=2)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0xcafe1234)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0x1f281234)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0)),
        (dict(),
         dict(irq=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x4100),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x4100),
         dict(ack_o=1, err_o=0, dat_o=0xeeeeddcc)),
        (dict(),
         dict(irq=0)),

        # Apply backpressure to a full receive FIFO and resume after a read.
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x500, 0), noc_in_last=(1, 0)),
         dict()),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x501, 0), noc_in_last=(1, 0)),
         dict()),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x502, 0), noc_in_last=(1, 0)),
         dict()),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x600, 0), noc_in_last=(1, 0)),
         dict(noc_in_ready=(0, 1))),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0x500)),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x600, 0), noc_in_last=(1, 0)),
         dict(noc_in_ready=(1, 1))),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0x501)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0x502)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0x600)),

        # Discard an oversized packet without changing an earlier completed packet.
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x700, 0), noc_in_last=(1, 0)),
         dict()),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x711, 0), noc_in_last=(0, 0)),
         dict()),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x722, 0), noc_in_last=(0, 0)),
         dict()),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x733, 0), noc_in_last=(0, 0)),
         dict(noc_in_ready=(0, 1))),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0x700)),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x733, 0), noc_in_last=(0, 0)),
         dict()),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x744, 0), noc_in_last=(1, 0)),
         dict()),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0)),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x755, 0), noc_in_last=(1, 0)),
         dict()),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0x755)),

        # Exercise bus-specific transfers and simultaneous network handshakes.
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=1),
         dict(ack_o=1, err_o=0)),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=0xa00001),
         dict(ack_o=1, err_o=0)),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=1),
         dict(ack_o=1, err_o=0)),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=0xb00002, noc_out_ready=(1, 0)),
         dict(ack_o=1, noc_out_valid=(1, 0), noc_out_last=(1, 0), noc_out_flit=(0xa00001, 0))),
        (dict(noc_out_ready=(1, 0)),
         dict(noc_out_valid=(1, 0), noc_out_last=(1, 0), noc_out_flit=(0xb00002, 0))),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0x800, 0), noc_in_last=(1, 0)),
         dict()),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100, noc_in_valid=(1, 0), noc_in_last=(1, 0), noc_in_flit=(0x801, 0)),
         dict(ack_o=1, dat_o=0x800, noc_in_ready=(1, 1))),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=1)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0x801)),

        # Reset with queued and partial packets.
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=1),
         dict(ack_o=1, err_o=0)),
        (dict(cyc_i=1, stb_i=1, we_i=1, adr_i=0x2100, dat_i=0xffff1234),
         dict(ack_o=1, err_o=0)),
        (dict(noc_in_valid=(1, 0), noc_in_flit=(0xeedd, 0), noc_in_last=(0, 0)),
         dict()),
        (dict(rst_i=1),
         dict(noc_in_ready=(0, 0), noc_out_valid=(0, 0), irq=0)),
        (dict(),
         dict(noc_in_ready=(1, 1), noc_out_valid=(0, 0), irq=0)),
        (dict(cyc_i=1, stb_i=1, adr_i=0x2100),
         dict(ack_o=1, err_o=0, dat_o=0)),
    ]

    for cycle, (inputs, expected) in enumerate(steps, 1):
        actual = model.tick(**inputs)
        for signal, value in expected.items():
            assert actual[signal] == value, (
                f"Cycle {cycle}, {signal}: expected {value}, got {actual[signal]}"
            )

    print(f"Wishbone MPI passed {len(steps)} cycles.")


if __name__ == "__main__":
    main()
