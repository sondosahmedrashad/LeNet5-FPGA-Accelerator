// =============================================================================
// FILE: maxpool1_top.sv
// PURPOSE: Applies maxpool1_pe across the ENTIRE ReLU1 tensor: 6 channels x
//          28 x 28 -> 6 channels x 14 x 14 (2x2 window, stride 2, so the
//          output is exactly half the height and half the width).
//
// INTERFACE STYLE: like relu1_top.sv, the ports are ONE big packed bit bus
// rather than an array-of-values port. This is done on purpose for tool
// compatibility -- see the long comment in relu1_top.sv for why. Internally,
// we immediately convert the bus into a normal indexable array.
//
// *** THE PART MOST BUGS HAPPEN IN: INDEXING, NOT MATH ***
// The max-of-4 math is trivial (see maxpool1_pe.sv). Nearly all MaxPool bugs
// come from grabbing the WRONG 4 input values. This file computes those
// indices very explicitly and with comments, on purpose.
// =============================================================================

module maxpool1_top #(
    parameter int WIDTH    = 16,
    parameter int CH       = 6,
    parameter int IN_ROWS  = 28,
    parameter int IN_COLS  = 28,
    parameter int OUT_ROWS = IN_ROWS/2,   // 14
    parameter int OUT_COLS = IN_COLS/2,   // 14
    parameter int N_IN     = CH*IN_ROWS*IN_COLS,     // 4704
    parameter int N_OUT    = CH*OUT_ROWS*OUT_COLS    // 1176
)(
    input  logic clk,
    input  logic rst_n,
    input  logic start,
    input  logic [WIDTH*N_IN-1:0]  pool_in_flat,   // flattened ReLU1 tensor (6x28x28), packed
    output logic [WIDTH*N_OUT-1:0] pool_out_flat,  // flattened Pool1 tensor (6x14x14), packed
    output logic done
);

    // -------------------------------------------------------------------
    // Unpack the input bus into a normal indexable array (no computation,
    // just slicing WIDTH bits at a time).
    // -------------------------------------------------------------------
    logic signed [WIDTH-1:0] pool_in   [0:N_IN-1];
    logic signed [WIDTH-1:0] pool_comb [0:N_OUT-1];
    logic signed [WIDTH-1:0] pool_out  [0:N_OUT-1];

    genvar gi;
    generate
        for (gi = 0; gi < N_IN; gi++) begin : unpack_loop
            assign pool_in[gi] = pool_in_flat[(gi+1)*WIDTH-1 -: WIDTH];
        end
    endgenerate

    genvar ch, row, col;
    generate
        for (ch = 0; ch < CH; ch++) begin : g_ch
            for (row = 0; row < OUT_ROWS; row++) begin : g_row
                for (col = 0; col < OUT_COLS; col++) begin : g_col

                    // -----------------------------------------------------
                    // INDEX MAPPING (this is the part to double-check
                    // against your team's actual data ordering):
                    //
                    // Flat index into a [CH][ROWS][COLS] tensor stored in
                    // row-major order (same order golden .txt files use):
                    //     flat_idx = channel*ROWS*COLS + row*COLS + col
                    //
                    // For OUTPUT pixel (ch, row, col) in the 14x14 grid,
                    // the 2x2 INPUT window in the 28x28 grid sits at:
                    //     top-left      : (2*row,   2*col)
                    //     top-right     : (2*row,   2*col+1)
                    //     bottom-left   : (2*row+1, 2*col)
                    //     bottom-right  : (2*row+1, 2*col+1)
                    // -----------------------------------------------------
                    localparam int IN_BASE  = ch*IN_ROWS*IN_COLS;
                    localparam int OUT_BASE = ch*OUT_ROWS*OUT_COLS;

                    localparam int IDX_TL = IN_BASE + (2*row)  *IN_COLS + (2*col);
                    localparam int IDX_TR = IN_BASE + (2*row)  *IN_COLS + (2*col+1);
                    localparam int IDX_BL = IN_BASE + (2*row+1)*IN_COLS + (2*col);
                    localparam int IDX_BR = IN_BASE + (2*row+1)*IN_COLS + (2*col+1);
                    localparam int IDX_OUT = OUT_BASE + row*OUT_COLS + col;

                    maxpool1_pe #(.WIDTH(WIDTH)) u_pool (
                        .a       (pool_in[IDX_TL]),
                        .b       (pool_in[IDX_TR]),
                        .c       (pool_in[IDX_BL]),
                        .d       (pool_in[IDX_BR]),
                        .max_out (pool_comb[IDX_OUT])
                    );

                end
            end
        end
    endgenerate

    // Same simple one-cycle "capture and flag done" pattern as relu1_top.sv,
    // kept consistent on purpose so both modules feel identical to use.
    integer k;  // loop variable, used only inside this always_ff

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            done <= 1'b0;
        end else if (start) begin
            for (k = 0; k < N_OUT; k = k + 1)
                pool_out[k] <= pool_comb[k];
            done <= 1'b1;
        end else begin
            done <= 1'b0;
        end
    end

    // Pack the registered output array back into one big output bus.
    generate
        for (gi = 0; gi < N_OUT; gi++) begin : pack_loop
            assign pool_out_flat[(gi+1)*WIDTH-1 -: WIDTH] = pool_out[gi];
        end
    endgenerate

endmodule
