`timescale 1ns/1ps
// Forms one 4-patch by 4-filter Conv2 tile. Tensor order is [channel][row][col].
module conv2_mapper #(
    parameter int DATA_W=16, ACC_W=32, IN_CH=6, IN_SIZE=14, NFILT=16,
    parameter int KH=5, KW=5, OUT_SIZE=10, TILE_ROWS=4, TILE_COLS=4
) (
    input logic signed [DATA_W-1:0] image [IN_CH][IN_SIZE][IN_SIZE],
    input logic signed [DATA_W-1:0] weight[NFILT][IN_CH][KH][KW],
    input logic signed [DATA_W-1:0] bias[NFILT],
    input int unsigned patch_base, filter_base,
    output logic signed [DATA_W-1:0] x_tile[TILE_ROWS][IN_CH*KH*KW],
    output logic signed [DATA_W-1:0] w_tile[IN_CH*KH*KW][TILE_COLS],
    output logic signed [ACC_W-1:0] bias_col[TILE_COLS]
);
    always_comb begin
        for (int p=0;p<TILE_ROWS;p++) begin
            int unsigned pi, r, c;
            pi=patch_base+p; r=pi/OUT_SIZE; c=pi%OUT_SIZE;
            for (int ch=0;ch<IN_CH;ch++) for (int kr=0;kr<KH;kr++) for (int kc=0;kc<KW;kc++)
                x_tile[p][(ch*KH+kr)*KW+kc] = (pi<OUT_SIZE*OUT_SIZE) ? image[ch][r+kr][c+kc] : '0;
        end
        for (int col=0;col<TILE_COLS;col++) begin
            int unsigned f; f=filter_base+col;
            for (int ch=0;ch<IN_CH;ch++) for (int kr=0;kr<KH;kr++) for (int kc=0;kc<KW;kc++)
                w_tile[(ch*KH+kr)*KW+kc][col] = (f<NFILT) ? weight[f][ch][kr][kc] : '0;
            bias_col[col] = (f<NFILT) ? ($signed({{(ACC_W-DATA_W){bias[f][DATA_W-1]}},bias[f]}) <<< 8) : '0;
        end
    end
endmodule
