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

#include "../../../library/core/apb4/peripheral_design.h"

#include <stdio.h>
#include <stdlib.h>

#define CHECK(expression)                                                                          \
    do {                                                                                           \
        if (!(expression)) {                                                                       \
            fprintf(stderr, "%s:%d: %s\n", "MPI / APB4", __LINE__, #expression);                   \
            peripheral_destroy(model);                                                             \
            return EXIT_FAILURE;                                                                   \
        }                                                                                          \
    } while (0)

int main(void)
{
    peripheral_config config = peripheral_defaults();
    peripheral_design *model = peripheral_create(&config);
    peripheral_input idle = {0};
    uint32_t value;
    CHECK(model != NULL);
    CHECK(peripheral_cycle(model) == 0);
    idle.reset = true;
    peripheral_tick(model, idle);
    idle.reset = false;
    CHECK(peripheral_cycle(model) == 1);

    CHECK(peripheral_transfer(model, false, 0, 4, &value) == PERIPHERAL_OK);
    CHECK(value == config.endpoints);
    value = 2;
    CHECK(peripheral_transfer(model, true, MPI_ENDPOINT_STRIDE, 4, &value) == PERIPHERAL_OK);
    value = UINT32_C(0x12345678);
    CHECK(peripheral_transfer(model, true, MPI_ENDPOINT_STRIDE, 4, &value) == PERIPHERAL_OK);
    CHECK(!peripheral_tick(model, idle).noc[0].out_valid);
    ++value;
    CHECK(peripheral_transfer(model, true, MPI_ENDPOINT_STRIDE, 4, &value) == PERIPHERAL_OK);
    peripheral_noc_input net = {0};
    idle.noc = &net;
    peripheral_output out = peripheral_tick(model, idle);
    CHECK(out.noc[0].out_valid && !out.noc[0].out_last && out.noc[0].out_flit == value - 1);
    net.out_ready = true;
    CHECK(peripheral_tick(model, idle).noc[0].out_flit == value - 1);
    CHECK(peripheral_tick(model, idle).noc[0].out_last);
    net.in_valid = net.in_last = true;
    net.in_flit = value;
    CHECK(peripheral_tick(model, idle).noc[0].in_ready);
    net.in_valid = false;
    CHECK(peripheral_tick(model, idle).irq);
    CHECK(peripheral_transfer(model, false, MPI_ENDPOINT_STRIDE, 4, &value) == PERIPHERAL_OK);
    CHECK(value == 1);
    CHECK(peripheral_transfer(model, false, MPI_ENDPOINT_STRIDE, 4, &value) == PERIPHERAL_OK);
    CHECK(value == UINT32_C(0x12345679));
    CHECK(!peripheral_tick(model, idle).irq);

    peripheral_destroy(model);
    puts("MPI / APB4 passed");
    return EXIT_SUCCESS;
}
