`timescale 1ns/1ps
module relu_vector #(parameter int DATA_W=16,N=120)(input logic clk,rst_n,start,input logic signed [DATA_W-1:0] data_in[N],output logic signed [DATA_W-1:0] data_out[N],output logic done);
 always_ff @(posedge clk or negedge rst_n)if(!rst_n)done<=0;else begin done<=0;if(start)begin for(int i=0;i<N;i++)data_out[i]<=data_in[i][DATA_W-1]?'0:data_in[i];done<=1;end end
endmodule
