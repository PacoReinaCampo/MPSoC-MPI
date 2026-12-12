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

use core_library_axi4::code::peripheral_design::*;

fn main() {
    let mut invalid = Config::default();
    invalid.base_addr |= 1;
    assert!(Model::new(invalid).is_err());

    let config = Config::default();
    let mut model = Model::new(config).expect("valid configuration");

    let mut idle = Input::default();
    let mut value: u32 = 0;
    assert_eq!(model.cycle(), 0);
    idle.reset = true;
    model.tick(idle);
    idle.reset = false;
    assert_eq!(model.cycle(), 1);
    assert_eq!(read_into(&mut model, 0, 4, &mut value), STATUS_OK);
    assert_eq!(value, config.endpoints);
    value = 2;
    assert_eq!(model.write(MPI_ENDPOINT_STRIDE, 4, value), STATUS_OK);
    value = 0x12345678;
    assert_eq!(model.write(MPI_ENDPOINT_STRIDE, 4, value), STATUS_OK);
    assert!(!model.tick(idle).noc[0].out_valid);
    value += 1;
    assert_eq!(model.write(MPI_ENDPOINT_STRIDE, 4, value), STATUS_OK);
    let out = model.tick(idle);
    assert!(out.noc[0].out_valid && !out.noc[0].out_last && out.noc[0].out_flit == (value - 1) as u64);
    idle.noc[0].out_ready = true;
    assert_eq!(model.tick(idle).noc[0].out_flit, (value - 1) as u64);
    assert!(model.tick(idle).noc[0].out_last);
    idle.noc[0].in_valid = true;
    idle.noc[0].in_last = true;
    idle.noc[0].in_flit = value as u64;
    assert!(model.tick(idle).noc[0].in_ready);
    idle.noc[0].in_valid = false;
    assert!(model.tick(idle).irq);
    assert_eq!(read_into(&mut model, MPI_ENDPOINT_STRIDE, 4, &mut value), STATUS_OK);
    assert_eq!(value, 1);
    assert_eq!(read_into(&mut model, MPI_ENDPOINT_STRIDE, 4, &mut value), STATUS_OK);
    assert_eq!(value, 0x12345679);
    assert!(!model.tick(idle).irq);
    println!("MPI / AXI4 passed");
}

fn read_into(model: &mut Model, offset: u32, bytes: u32, value: &mut u32) -> Status {
    let (data, status) = model.read(offset, bytes);
    if status == STATUS_OK {
        *value = data;
    }
    status
}
