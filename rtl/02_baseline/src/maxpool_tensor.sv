`timescale 1ns/1ps
module maxpool_tensor #(parameter int DATA_W=16,CH=16,IN_ROWS=10,IN_COLS=10,OUT_ROWS=IN_ROWS/2,OUT_COLS=IN_COLS/2)(input logic clk,rst_n,start,input logic signed [DATA_W-1:0] data_in[CH][IN_ROWS][IN_COLS],output logic signed [DATA_W-1:0] data_out[CH][OUT_ROWS][OUT_COLS],output logic done);
 logic signed [DATA_W-1:0] m;
 always_ff @(posedge clk or negedge rst_n)if(!rst_n)done<=0;else begin done<=0;if(start)begin for(int c=0;c<CH;c++)for(int r=0;r<OUT_ROWS;r++)for(int x=0;x<OUT_COLS;x++)begin m=data_in[c][2*r][2*x];if(data_in[c][2*r][2*x+1]>m)m=data_in[c][2*r][2*x+1];if(data_in[c][2*r+1][2*x]>m)m=data_in[c][2*r+1][2*x];if(data_in[c][2*r+1][2*x+1]>m)m=data_in[c][2*r+1][2*x+1];data_out[c][r][x]<=m;end done<=1;end end
endmodule
