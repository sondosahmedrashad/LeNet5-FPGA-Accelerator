`timescale 1ns/1ps
//=============================================================================
// conv1_mapper.sv  -- POINT 4 (mapper half)
//
// Purely combinational im2col + weight/bias tiling for ONE 4x4 tile of the
// Conv1 GEMM:  X(784x25) * W(25x6) = Y(784x6).
//
// Given a patch_base (0,4,8,...,780 -> 196 groups of 4 consecutive patches)
// and a filter_base (0 or 4 -> covers filters 0-3, then 4-5 padded with 2
// dummy zero columns), it produces:
//
//   x_tile[4][25]  -- 4 patches, each a flattened 5x5 im2col window
//   w_tile[25][4]  -- up to 4 filters' 25 weights each (zero-padded)
//   bias_col[4]    -- per-filter bias, already aligned to product scale
//                     (Q8.8 bias << 8, per architecture spec), 0 if unused
//
// Patch numbering matches row-major raster order over the 28x28 output:
//   patch_idx = row*28 + col,  row,col in [0,27]
//   window    = image[row : row+5, col : col+5], flattened row-major (25)
//
// Weight file layout assumed PyTorch conv weight order (out_ch, kh, kw)
// flattened row-major: weight[f][kr][kc], filter-major.
//=============================================================================
module conv1_mapper #(
    parameter int DATA_W    = 16,
    parameter int ACC_W     = 32,
    parameter int IMG_SIZE  = 32,
    parameter int KH        = 5,
    parameter int KW        = 5,
    parameter int K         = 25,   // KH*KW
    parameter int OUT_SIZE  = 28,   // IMG_SIZE-KH+1
    parameter int NFILT     = 6,
    parameter int TILE_ROWS = 4,
    parameter int TILE_COLS = 4
) (
    input  logic signed [DATA_W-1:0] image  [IMG_SIZE][IMG_SIZE],
    input  logic signed [DATA_W-1:0] weight [NFILT][KH][KW],
    input  logic signed [DATA_W-1:0] bias   [NFILT],

    input  int unsigned              patch_base,   // 0,4,...,780
    input  int unsigned              filter_base,  // 0 or 4

    output logic signed [DATA_W-1:0] x_tile   [TILE_ROWS][K],
    output logic signed [DATA_W-1:0] w_tile   [K][TILE_COLS],
    output logic signed [ACC_W-1:0]  bias_col [TILE_COLS]
);

    always_comb begin
        // ---- activations: 4 patches x 25 im2col values ----
        for (int p = 0; p < TILE_ROWS; p++) begin
            automatic int unsigned patch_idx = patch_base + p;
            automatic int unsigned prow      = patch_idx / OUT_SIZE;
            automatic int unsigned pcol      = patch_idx % OUT_SIZE;
            for (int kr = 0; kr < KH; kr++) begin
                for (int kc = 0; kc < KW; kc++) begin
                    if (patch_idx < OUT_SIZE*OUT_SIZE)
                        x_tile[p][kr*KW+kc] = image[prow+kr][pcol+kc];
                    else
                        x_tile[p][kr*KW+kc] = '0;   // past the last patch, pad zero
                end
            end
        end

        // ---- weights + bias: up to 4 filters x 25 weights ----
        for (int c = 0; c < TILE_COLS; c++) begin
            automatic int unsigned f = filter_base + c;
            if (f < NFILT) begin
                for (int kr = 0; kr < KH; kr++)
                    for (int kc = 0; kc < KW; kc++)
                        w_tile[kr*KW+kc][c] = weight[f][kr][kc];
                // Bias is Q8.8; accumulator is kept at product scale (2^16),
                // so align it here: acc_init = bias_q88 <<< 8  (per arch spec).
                bias_col[c] = $signed({{(ACC_W-DATA_W){bias[f][DATA_W-1]}}, bias[f]}) <<< 8;
            end else begin
                for (int kr = 0; kr < KH; kr++)
                    for (int kc = 0; kc < KW; kc++)
                        w_tile[kr*KW+kc][c] = '0;
                bias_col[c] = '0;
            end
        end
    end

endmodule
