`timescale 1ns/1ps
// Self-checking Point 7 test. Run from this directory after creating data/ links
// (or change the four file constants below to absolute/reference-relative paths).
module tb_conv2;
 localparam int W=16, CH=6, IS=14, NF=16, OS=10, KH=5, KW=5;
 logic clk=0,rst_n=0,start=0,busy,done;
 logic signed[W-1:0] image[CH][IS][IS],weight[NF][CH][KH][KW],bias[NF],out_mem[NF][OS][OS],gold[NF][OS][OS];
 conv2_top dut(.*);
 always #5 clk=~clk;
 logic signed[W-1:0] pf[0:1175],wf[0:2399],bf[0:15],gf[0:1599];
 initial begin
   int n=0,exact=0,worst=0,d,fd,val,code;
   fd=$fopen("../../../lenet python implementation/python/LeNet5_Q8_8_Reference/golden_outputs/pool1.txt","r"); if(!fd)$fatal(1,"pool1 open"); for(n=0;n<1176;n++)begin code=$fscanf(fd,"%d",val);if(code!=1)$fatal(1,"pool1 read");pf[n]=val;end $fclose(fd);
   fd=$fopen("../../../lenet python implementation/python/LeNet5_Q8_8_Reference/weights/feature_extractor_3_weight.txt","r"); if(!fd)$fatal(1,"weight open"); for(n=0;n<2400;n++)begin code=$fscanf(fd,"%d",val);if(code!=1)$fatal(1,"weight read");wf[n]=val;end $fclose(fd);
   fd=$fopen("../../../lenet python implementation/python/LeNet5_Q8_8_Reference/weights/feature_extractor_3_bias.txt","r"); if(!fd)$fatal(1,"bias open"); for(n=0;n<16;n++)begin code=$fscanf(fd,"%d",val);if(code!=1)$fatal(1,"bias read");bf[n]=val;end $fclose(fd);
   fd=$fopen("../../../lenet python implementation/python/LeNet5_Q8_8_Reference/golden_outputs/conv2.txt","r"); if(!fd)$fatal(1,"conv2 open"); for(n=0;n<1600;n++)begin code=$fscanf(fd,"%d",val);if(code!=1)$fatal(1,"conv2 read");gf[n]=val;end $fclose(fd);
   n=0;for(int c=0;c<CH;c++)for(int r=0;r<IS;r++)for(int x=0;x<IS;x++)image[c][r][x]=pf[n++];
   n=0;for(int f=0;f<NF;f++)for(int c=0;c<CH;c++)for(int r=0;r<KH;r++)for(int x=0;x<KW;x++)weight[f][c][r][x]=wf[n++];
   for(int f=0;f<NF;f++)bias[f]=bf[f]; n=0;for(int f=0;f<NF;f++)for(int r=0;r<OS;r++)for(int x=0;x<OS;x++)gold[f][r][x]=gf[n++];
   repeat(3)@(negedge clk);rst_n=1;repeat(2)@(negedge clk);start=1;@(negedge clk);start=0;wait(done);@(negedge clk);
   for(int f=0;f<NF;f++)for(int r=0;r<OS;r++)for(int x=0;x<OS;x++)begin d=out_mem[f][r][x]-gold[f][r][x];if(d<0)d=-d;if(d>worst)worst=d;if(d==0)exact++;end
   $display("POINT 7 CONV2: exact=%0d/1600 worst_abs_diff=%0d",exact,worst); if(worst>3)$fatal(1,"Conv2 residual exceeds 3 LSB"); $display("PASS: Conv2 within +/-3 LSB");$finish;
 end
endmodule
