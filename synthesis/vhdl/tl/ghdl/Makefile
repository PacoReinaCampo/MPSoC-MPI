###################################################################################
##                                            __ _      _     _                  ##
##                                           / _(_)    | |   | |                 ##
##                __ _ _   _  ___  ___ _ __ | |_ _  ___| | __| |                 ##
##               / _` | | | |/ _ \/ _ \ '_ \|  _| |/ _ \ |/ _` |                 ##
##              | (_| | |_| |  __/  __/ | | | | | |  __/ | (_| |                 ##
##               \__, |\__,_|\___|\___|_| |_|_| |_|\___|_|\__,_|                 ##
##                  | |                                                          ##
##                  |_|                                                          ##
##                                                                               ##
##                                                                               ##
##              MPSoC-MPI CPU                                                    ##
##              Synthesis Test Makefile                                          ##
##                                                                               ##
###################################################################################

###################################################################################
##                                                                               ##
## Copyright (c) 2018-2019 by the author(s)                                      ##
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
##   Francisco Javier Reina Campo <pacoreinacampo@queenfield.tech>               ##
##                                                                               ##
###################################################################################

GHDL ?= ghdl

SOURCES = ../../../../rtl/vhdl/code/pkg/core/vhdl_pkg.vhd \
          ../../../../rtl/vhdl/code/core/peripheral_noc_buffer.vhd \
          ../../../../rtl/vhdl/code/core/peripheral_mpi_buffer_endpoint.vhd \
          ../../../../rtl/vhdl/code/core/peripheral_mpi_buffer.vhd \
          ../../../../rtl/vhdl/code/peripheral/tl/peripheral_mpi_tl.vhd

.PHONY: all synthesize clean

all: synthesize

synthesize:
	$(GHDL) --synth --std=08 $(SOURCES) -e peripheral_mpi_tl > system.raw
	# GHDL 1.0 emits scalar signals for one-bit vector outputs.
	if grep -q 'signal wrap_noc_out_last: std_logic;' system.raw; then \
	  sed -E 's/std_ulogic_vector\((wrap_(noc_out_last|noc_out_valid|noc_in_ready|tl_d_sink_o))\)/(0 => \1)/g' system.raw > system.vhd; \
	else \
	  cp system.raw system.vhd; \
	fi
	$(GHDL) -s --std=08 system.vhd

clean:
	rm -f system.raw system.vhd
