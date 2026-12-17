`timescale 1ns/1ps
module tb_fc1;
 localparam int W=16,K=400,N=120; logic clk=0,rst_n=0,start=0,busy,done;
 logic signed[W-1:0] vector[K],weight[N][K],bias[N],result[N],gold[N];
 logic signed[W-1:0] vf[0:K-1],wf[0:N*K-1],bf[0:N-1],gf[0:N-1];
 fc_layer_top #(.K(K),.N(N)) dut(.*); always #5 clk=~clk;
 initial begin
   int fd,val,code,n,exact,d,worst; exact=0;worst=0;
   fd=$fopen("../../../lenet python implementation/python/LeNet5_Q8_8_Reference/golden_outputs/flattened.txt","r");if(!fd)$fatal(1,"flatten open");for(n=0;n<K;n++)begin code=$fscanf(fd,"%d",val);if(code!=1)$fatal(1,"flatten read");vf[n]=val;end $fclose(fd);
   fd=$fopen("../../../lenet python implementation/python/LeNet5_Q8_8_Reference/weights/classifier_0_weight.txt","r");if(!fd)$fatal(1,"fc1 weight open");for(n=0;n<N*K;n++)begin code=$fscanf(fd,"%d",val);if(code!=1)$fatal(1,"fc1 weight read");wf[n]=val;end $fclose(fd);
   fd=$fopen("../../../lenet python implementation/python/LeNet5_Q8_8_Reference/weights/classifier_0_bias.txt","r");if(!fd)$fatal(1,"fc1 bias open");for(n=0;n<N;n++)begin code=$fscanf(fd,"%d",val);if(code!=1)$fatal(1,"fc1 bias read");bf[n]=val;end $fclose(fd);
   fd=$fopen("../../../lenet python implementation/python/LeNet5_Q8_8_Reference/golden_outputs/fc1.txt","r");if(!fd)$fatal(1,"fc1 golden open");for(n=0;n<N;n++)begin code=$fscanf(fd,"%d",val);if(code!=1)$fatal(1,"fc1 golden read");gf[n]=val;end $fclose(fd);
   for(n=0;n<K;n++)vector[n]=vf[n]; n=0;for(int f=0;f<N;f++)for(int k=0;k<K;k++)weight[f][k]=wf[n++];for(n=0;n<N;n++)bias[n]=bf[n];
   repeat(3)@(negedge clk);rst_n=1;repeat(2)@(negedge clk);start=1;@(negedge clk);start=0;wait(done);@(negedge clk);
   for(n=0;n<N;n++)begin d=result[n]-gf[n];if(d<0)d=-d;if(d>worst)worst=d;if(d==0)exact++;end $display("POINT 8 FC1: exact=%0d/%0d worst_abs_diff=%0d",exact,N,worst);if(worst>3)$fatal(1,"FC1 residual exceeds 3 LSB");$display("PASS: FC1 within +/-3 LSB");$finish;
 end
endmodule
