`timescale 1ns/1ps
module relu_tensor #(parameter int DATA_W=16,CH=16,ROWS=10,COLS=10)(input logic clk,rst_n,start,input logic signed [DATA_W-1:0] data_in[CH][ROWS][COLS],output logic signed [DATA_W-1:0] data_out[CH][ROWS][COLS],output logic done);
 always_ff @(posedge clk or negedge rst_n)if(!rst_n)done<=0;else begin done<=0;if(start)begin for(int c=0;c<CH;c++)for(int r=0;r<ROWS;r++)for(int x=0;x<COLS;x++)data_out[c][r][x]<=data_in[c][r][x][DATA_W-1]?'0:data_in[c][r][x];done<=1;end end
endmodule
