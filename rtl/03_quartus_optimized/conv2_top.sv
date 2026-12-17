`timescale 1ns/1ps
// Point 7: Conv2 scheduled as 4x4 tiles on the existing output-stationary array.
module conv2_top #(
 parameter int DATA_W=16, ACC_W=32, IN_CH=6, IN_SIZE=14, NFILT=16, KH=5, KW=5,
 parameter int OUT_SIZE=10, TILE_ROWS=4, TILE_COLS=4
) (
 input logic clk,rst_n,start,
 input logic signed [DATA_W-1:0] image[IN_CH][IN_SIZE][IN_SIZE],
 input logic signed [DATA_W-1:0] weight[NFILT][IN_CH][KH][KW], input logic signed [DATA_W-1:0] bias[NFILT],
 output logic signed [DATA_W-1:0] out_mem[NFILT][OUT_SIZE][OUT_SIZE], output logic busy,done
);
 localparam int K=IN_CH*KH*KW, NP=OUT_SIZE*OUT_SIZE, PG=(NP+TILE_ROWS-1)/TILE_ROWS, FG=(NFILT+TILE_COLS-1)/TILE_COLS;
 logic [$clog2(NP+1)-1:0] patch_base; logic [$clog2(NFILT+1)-1:0] filter_base;
 logic signed [DATA_W-1:0] xt[TILE_ROWS][K], wt[K][TILE_COLS], ai[TILE_ROWS], bi[TILE_COLS];
 logic signed [ACC_W-1:0] bc[TILE_COLS], init[TILE_ROWS][TILE_COLS], ot[TILE_ROWS][TILE_COLS];
 logic av[TILE_ROWS],bv[TILE_COLS],load,tstart,tbusy,tdone; logic [$clog2(PG)-1:0] pg; logic [$clog2(FG)-1:0] fg;
 conv2_mapper #(.DATA_W(DATA_W),.ACC_W(ACC_W),.IN_CH(IN_CH),.IN_SIZE(IN_SIZE),.NFILT(NFILT),.KH(KH),.KW(KW),.OUT_SIZE(OUT_SIZE)) map(.image(image),.weight(weight),.bias(bias),.x_tile(xt),.w_tile(wt),.bias_col(bc),.patch_base(patch_base),.filter_base(filter_base));
 systolic_tile_ctrl #(.K(K)) ctl(.clk,.rst_n,.start(tstart),.x_mat(xt),.w_mat(wt),.bias_col(bc),.a_in(ai),.a_valid_in(av),.b_in(bi),.b_valid_in(bv),.acc_load(load),.acc_init(init),.busy(tbusy),.done(tdone));
 systolic_4x4 arr(.clk,.rst_n,.a_in(ai),.a_valid_in(av),.b_in(bi),.b_valid_in(bv),.acc_clear(1'b0),.acc_load(load),.acc_init(init),.out_tile(ot));
 function automatic logic signed [DATA_W-1:0] rq(input logic signed [ACC_W-1:0] a); logic signed [ACC_W-1:0] q,m; begin if(a>=0)q=(a+128)>>>8; else begin m=-a;q=-((m+128)>>>8);end rq=q[DATA_W-1:0];end endfunction
 typedef enum logic[1:0]{IDLE,ISSUE,WAIT,STORE} st_t; st_t st;
 always_ff @(posedge clk or negedge rst_n) if(!rst_n) begin st<=IDLE;busy<=0;done<=0;tstart<=0;pg<=0;fg<=0;patch_base<=0;filter_base<=0;end else begin tstart<=0;done<=0; case(st)
 IDLE:if(start)begin busy<=1;pg<=0;fg<=0;patch_base<=0;filter_base<=0;st<=ISSUE;end
 ISSUE:begin tstart<=1;st<=WAIT;end
 WAIT:if(tdone)st<=STORE;
 STORE:begin for(int p=0;p<TILE_ROWS;p++)for(int c=0;c<TILE_COLS;c++)if(patch_base+p<NP && filter_base+c<NFILT)out_mem[filter_base+c][(patch_base+p)/OUT_SIZE][(patch_base+p)%OUT_SIZE]<=rq(ot[p][c]); if(fg==FG-1)if(pg==PG-1)begin busy<=0;done<=1;st<=IDLE;end else begin pg<=pg+1;fg<=0;patch_base<=patch_base+TILE_ROWS;filter_base<=0;st<=ISSUE;end else begin fg<=fg+1;filter_base<=filter_base+TILE_COLS;st<=ISSUE;end end
 endcase end
endmodule
