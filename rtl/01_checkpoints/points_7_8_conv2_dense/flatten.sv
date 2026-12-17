`timescale 1ns/1ps
// LeNet flatten preserves channel-major, row-major order: [16][5][5] -> [400].
module flatten #(parameter int DATA_W=16, CH=16, ROWS=5, COLS=5)(
 input logic clk,rst_n,start, input logic signed [DATA_W-1:0] tensor[CH][ROWS][COLS],
 output logic signed [DATA_W-1:0] vector[CH*ROWS*COLS], output logic done);
 always_ff @(posedge clk or negedge rst_n)if(!rst_n)done<=0;else begin done<=0;if(start)begin for(int c=0;c<CH;c++)for(int r=0;r<ROWS;r++)for(int x=0;x<COLS;x++)vector[(c*ROWS+r)*COLS+x]<=tensor[c][r][x];done<=1;end end
endmodule
