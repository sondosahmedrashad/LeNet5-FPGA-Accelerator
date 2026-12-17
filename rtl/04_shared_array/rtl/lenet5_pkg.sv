`timescale 1ns/1ps
//=============================================================================
// lenet5_pkg.sv  -- POINT 10 (Zynq edition): shared constants / memory map
//
// The verified RTL of Points 1-9 kept every tensor and every weight in
// flip-flops / top-level ports. On an FPGA those belong in block RAM, so the
// Zynq edition organises all data into four memories:
//
//   ACT RAM   16-bit : the INPUT tensor of every compute layer
//   CONV RAM  16-bit : Conv1 / Conv2 outputs (after ReLU, before pooling)
//   WEIGHT ROM 64-bit: one word per (layer, filter group, tap k) holding the
//                      4 weights that feed the 4 columns of the systolic tile
//   BIAS ROM  64-bit : one word per (layer, filter group) = 4 biases
//
// Tensor order everywhere is channel-major, row-major (same as the golden
// files, conv1_mapper.sv and flatten.sv).
//=============================================================================
package lenet5_pkg;

    localparam int DATA_W = 16;          // Q8.8
    localparam int ACC_W  = 32;          // PE accumulator, product scale 2^16

    // ---------------- ACT RAM : layer inputs ----------------
    localparam int ACT_DEPTH = 2804;
    localparam int ACT_AW    = 12;
    localparam int ACT_IMG   = 0;        // 1  x 32 x 32 = 1024  (Conv1 input)
    localparam int ACT_P1    = 1024;     // 6  x 14 x 14 = 1176  (Conv2 input)
    localparam int ACT_P2    = 2200;     // 16 x 5  x 5  =  400  (flatten == FC1 input)
    localparam int ACT_FC1   = 2600;     // 120                  (FC2 input, after ReLU)
    localparam int ACT_FC2   = 2720;     // 84                   (FC3 input, after ReLU)

    // ---------------- CONV RAM : conv outputs before pooling ----------------
    localparam int CONV_DEPTH = 6304;
    localparam int CONV_AW    = 13;
    localparam int CONV_C1    = 0;       // 6  x 28 x 28 = 4704
    localparam int CONV_C2    = 4704;    // 16 x 10 x 10 = 1600

    // ---------------- WEIGHT ROM ----------------
    localparam int WROM_DEPTH = 15422;
    localparam int WROM_AW    = 14;
    localparam int WROM_C1    = 0;       //  2 groups x  25 taps
    localparam int WROM_C2    = 50;      //  4 groups x 150 taps
    localparam int WROM_FC1   = 650;     // 30 groups x 400 taps
    localparam int WROM_FC2   = 12650;   // 21 groups x 120 taps
    localparam int WROM_FC3   = 15170;   //  3 groups x  84 taps

    // ---------------- BIAS ROM ----------------
    localparam int BROM_DEPTH = 60;
    localparam int BROM_AW    = 6;
    localparam int BROM_C1    = 0;
    localparam int BROM_C2    = 2;
    localparam int BROM_FC1   = 6;
    localparam int BROM_FC2   = 36;
    localparam int BROM_FC3   = 57;

    typedef enum logic [2:0] {LY_CONV1, LY_CONV2, LY_FC1, LY_FC2, LY_FC3} layer_t;

    // Requantisation Q16.16-scale accumulator -> Q8.8, round half away from
    // zero, keep 16 LSBs. Mathematically identical to rq()/requant() of the
    // Point 4/7/8 RTL:
    //   a >= 0 :  (a + 128) >>> 8
    //   a <  0 : -((-a + 128) >>> 8)  ==  (a + 127) >>> 8
    // and since only bits [23:8] of the result are kept, a 24-bit add suffices.
    function automatic logic signed [DATA_W-1:0] requant_q88(input logic signed [ACC_W-1:0] a);
        logic [23:0] s;
        s = a[23:0] + (a[ACC_W-1] ? 24'd127 : 24'd128);
        return s[23:8];
    endfunction

endpackage
