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

package main

import (
	"fmt"
	bus "go/library/core/axi4"
	"os"
	"runtime"
)

func check(ok bool) {
	if !ok {
		_, _, line, _ := runtime.Caller(1)
		fmt.Fprintf(os.Stderr, "MPI / AXI4 failed at line %d\n", line)
		os.Exit(1)
	}
}

func main() {
	invalid := bus.DefaultConfig()
	invalid.BaseAddr |= 1
	_, invalidErr := bus.New(invalid)
	check(invalidErr != nil)
	config := bus.DefaultConfig()
	model, err := bus.New(config)
	check(err == nil)
	idle := bus.Input{}
	var value uint32
	check(model.Cycle() == 0)
	idle.Reset = true
	model.Tick(idle)
	idle.Reset = false
	check(model.Cycle() == 1)
	check(uint32(readInto(model, 0, 4, &value)) == bus.StatusOK)
	check(value == config.Endpoints)
	value = 2
	check(uint32(model.Write(bus.MPIEndpointStride, 4, value)) == bus.StatusOK)
	value = 0x12345678
	check(uint32(model.Write(bus.MPIEndpointStride, 4, value)) == bus.StatusOK)
	check(!model.Tick(idle).NoC[0].OutValid)
	value++
	check(uint32(model.Write(bus.MPIEndpointStride, 4, value)) == bus.StatusOK)
	net := &idle.NoC[0]
	out := model.Tick(idle)
	check(out.NoC[0].OutValid && !out.NoC[0].OutLast && out.NoC[0].OutFlit == uint64(value-1))
	net.OutReady = true
	check(model.Tick(idle).NoC[0].OutFlit == uint64(value-1))
	check(model.Tick(idle).NoC[0].OutLast)
	net.InValid, net.InLast = true, true
	net.InFlit = uint64(value)
	check(model.Tick(idle).NoC[0].InReady)
	net.InValid = false
	check(model.Tick(idle).IRQ)
	check(uint32(readInto(model, bus.MPIEndpointStride, 4, &value)) == bus.StatusOK)
	check(value == 1)
	check(uint32(readInto(model, bus.MPIEndpointStride, 4, &value)) == bus.StatusOK)
	check(value == 0x12345679)
	check(!model.Tick(idle).IRQ)
	fmt.Println("MPI / AXI4 passed")
}

func readInto(model *bus.Model, offset, bytes uint32, value *uint32) bus.Status {
	data, status := model.Read(offset, bytes)
	if status == bus.StatusOK {
		*value = data
	}
	return status
}
