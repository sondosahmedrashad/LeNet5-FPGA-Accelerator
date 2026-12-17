`timescale 1ns/1ps
// Point 8 dense layer. It reuses the 4x4 systolic array; one input vector is
// broadcast to four rows and only row 0 is committed, so each tile yields four neurons.
module fc_layer_top #(
 parameter int DATA_W=16, ACC_W=32, K=400, N=120, TILE_ROWS=4, TILE_COLS=4
) (
 input logic clk,rst_n,start, input logic signed [DATA_W-1:0] vector[K],
 input logic signed [DATA_W-1:0] weight[N][K], input logic signed [DATA_W-1:0] bias[N],
 output logic signed [DATA_W-1:0] result[N], output logic busy,done
);
 localparam int NG=(N+TILE_COLS-1)/TILE_COLS;
 logic signed [DATA_W-1:0] xm[TILE_ROWS][K],wm[K][TILE_COLS],ai[TILE_ROWS],bi[TILE_COLS];
 logic signed [ACC_W-1:0] bc[TILE_COLS],ini[TILE_ROWS][TILE_COLS],ot[TILE_ROWS][TILE_COLS]; logic av[TILE_ROWS],bv[TILE_COLS],load,ts,tb,td;
 logic [$clog2(N+1)-1:0] base; logic [$clog2(NG)-1:0] group;
 always_comb begin for(int r=0;r<TILE_ROWS;r++)for(int k=0;k<K;k++)xm[r][k]=vector[k]; for(int c=0;c<TILE_COLS;c++)begin for(int k=0;k<K;k++)wm[k][c]=(base+c<N)?weight[base+c][k]:'0; bc[c]=(base+c<N)?($signed({{(ACC_W-DATA_W){bias[base+c][DATA_W-1]}},bias[base+c]})<<<8):'0;end end
 systolic_tile_ctrl #(.K(K)) ctl(.clk,.rst_n,.start(ts),.x_mat(xm),.w_mat(wm),.bias_col(bc),.a_in(ai),.a_valid_in(av),.b_in(bi),.b_valid_in(bv),.acc_load(load),.acc_init(ini),.busy(tb),.done(td));
 systolic_4x4 arr(.clk,.rst_n,.a_in(ai),.a_valid_in(av),.b_in(bi),.b_valid_in(bv),.acc_clear(1'b0),.acc_load(load),.acc_init(ini),.out_tile(ot));
 function automatic logic signed [DATA_W-1:0] rq(input logic signed [ACC_W-1:0] a);logic signed[ACC_W-1:0]q,m;begin if(a>=0)q=(a+128)>>>8;else begin m=-a;q=-((m+128)>>>8);end rq=q[DATA_W-1:0];end endfunction
 typedef enum logic[1:0]{I,S,W,O} st_t;st_t st;
 always_ff @(posedge clk or negedge rst_n)if(!rst_n)begin st<=I;busy<=0;done<=0;ts<=0;base<=0;group<=0;end else begin ts<=0;done<=0;case(st)
 I:if(start)begin busy<=1;base<=0;group<=0;st<=S;end
 S:begin ts<=1;st<=W;end
 W:if(td)st<=O;
 O:begin for(int c=0;c<TILE_COLS;c++)if(base+c<N)result[base+c]<=rq(ot[0][c]);if(group==NG-1)begin busy<=0;done<=1;st<=I;end else begin group<=group+1;base<=base+TILE_COLS;st<=S;end end
 endcase end
endmodule
