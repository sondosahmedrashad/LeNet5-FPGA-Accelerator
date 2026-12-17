`timescale 1ns/1ps
//=============================================================================
// systolic_4x4.sv  -- POINT 2
//
// 4x4 Output-Stationary systolic array built from 16 instances of the
// already-verified pe_os PE (pe_os.sv / tb_pe_os.sv PASSED).
//
// Dataflow:
//   activations enter on the LEFT edge and flow RIGHT   (row i, a_in[i])
//   weights     enter on the TOP  edge and flow DOWN    (col j, b_in[j])
//
//        b_in[0] b_in[1] b_in[2] b_in[3]
//           |       |       |       |
// a_in[0]--PE00----PE01----PE02----PE03
//           |       |       |       |
// a_in[1]--PE10----PE11----PE12----PE13
//           |       |       |       |
// a_in[2]--PE20----PE21----PE22----PE23
//           |       |       |       |
// a_in[3]--PE30----PE31----PE32----PE33
//
// Each PE keeps its own partial sum locally (Output Stationary) for the
// whole K reduction. acc_out[i][j] is the final result for tile element
// (i,j) once the controller says the tile is complete.
//=============================================================================
module systolic_4x4 #(
    parameter int ROWS   = 4,
    parameter int COLS   = 4,
    parameter int DATA_W = 16,
    parameter int ACC_W  = 32
) (
    input  logic                          clk,
    input  logic                          rst_n,

    // External activation entry, one value per row, driven on the left edge
    input  logic signed [DATA_W-1:0]      a_in      [ROWS],
    input  logic                          a_valid_in[ROWS],

    // External weight entry, one value per column, driven on the top edge
    input  logic signed [DATA_W-1:0]      b_in      [COLS],
    input  logic                          b_valid_in[COLS],

    // Accumulator control, broadcast to every PE
    input  logic                          acc_clear,
    input  logic                          acc_load,
    input  logic signed [ACC_W-1:0]       acc_init  [ROWS][COLS],

    // Output tile -- valid combinationally, controller decides when to sample
    output logic signed [ACC_W-1:0]       out_tile  [ROWS][COLS]
);

    // Internal horizontal (activation) and vertical (weight) links.
    // a_link[i][j] is the activation value flowing INTO PE[i][j].
    // b_link[i][j] is the weight     value flowing INTO PE[i][j].
    logic signed [DATA_W-1:0] a_link [ROWS][COLS+1];
    logic                     a_vlink[ROWS][COLS+1];
    logic signed [DATA_W-1:0] b_link [ROWS+1][COLS];
    logic                     b_vlink[ROWS+1][COLS];

    genvar gi, gj;
    generate
        for (gi = 0; gi < ROWS; gi++) begin : g_row
            assign a_link [gi][0] = a_in[gi];
            assign a_vlink[gi][0] = a_valid_in[gi];
        end
        for (gj = 0; gj < COLS; gj++) begin : g_col
            assign b_link [0][gj] = b_in[gj];
            assign b_vlink[0][gj] = b_valid_in[gj];
        end

        for (gi = 0; gi < ROWS; gi++) begin : g_pe_row
            for (gj = 0; gj < COLS; gj++) begin : g_pe_col
                pe_os #(
                    .DATA_W (DATA_W),
                    .ACC_W  (ACC_W)
                ) u_pe (
                    .clk         (clk),
                    .rst_n       (rst_n),

                    .a_in        (a_link [gi][gj]),
                    .b_in        (b_link [gi][gj]),
                    .a_valid_in  (a_vlink[gi][gj]),
                    .b_valid_in  (b_vlink[gi][gj]),

                    .acc_clear   (acc_clear),
                    .acc_load    (acc_load),
                    .acc_init    (acc_init[gi][gj]),

                    .a_out       (a_link [gi][gj+1]),
                    .b_out       (b_link [gi+1][gj]),
                    .a_valid_out (a_vlink[gi][gj+1]),
                    .b_valid_out (b_vlink[gi+1][gj]),

                    .acc_out     (out_tile[gi][gj])
                );
            end
        end
    endgenerate

endmodule
