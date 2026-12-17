`timescale 1ns/1ps

module lenet5_top #(
    parameter int DATA_W = 16,
    parameter int ACC_W  = 32
) (
    input  logic clk,
    input  logic rst_n,
    input  logic start,

    input  logic signed [DATA_W-1:0] image[32][32],

    // Weight & Bias Ports
    input  logic signed [DATA_W-1:0] c1_w[6][5][5],
    input  logic signed [DATA_W-1:0] c1_b[6],
    input  logic signed [DATA_W-1:0] c2_w[16][6][5][5],
    input  logic signed [DATA_W-1:0] c2_b[16],
    input  logic signed [DATA_W-1:0] fc1_w[120][400],
    input  logic signed [DATA_W-1:0] fc1_b[120],
    input  logic signed [DATA_W-1:0] fc2_w[84][120],
    input  logic signed [DATA_W-1:0] fc2_b[84],
    input  logic signed [DATA_W-1:0] fc3_w[10][84],
    input  logic signed [DATA_W-1:0] fc3_b[10],

    output logic signed [DATA_W-1:0] final_out[10],
    output logic busy,
    output logic done
);

    // --- Intermediate Tensors and Vectors ---
    logic signed [DATA_W-1:0] c1_out[6][28][28];
    logic [DATA_W*6*28*28-1:0] c1_flat;
    logic [DATA_W*6*28*28-1:0] r1_flat;
    logic [DATA_W*6*14*14-1:0] p1_flat;
    logic signed [DATA_W-1:0] p1_out[6][14][14];

    logic signed [DATA_W-1:0] c2_out[16][10][10];
    logic signed [DATA_W-1:0] r2_out[16][10][10];
    logic signed [DATA_W-1:0] p2_out[16][5][5];

    logic signed [DATA_W-1:0] flat_vec[400];
    logic signed [DATA_W-1:0] fc1_out[120];
    logic signed [DATA_W-1:0] r_fc1_out[120];
    logic signed [DATA_W-1:0] fc2_out[84];
    logic signed [DATA_W-1:0] r_fc2_out[84];

    // --- Handshake Signals ---
    logic c1_st, r1_st, p1_st, c2_st, r2_st, p2_st, fl_st, fc1_st, rfc1_st, fc2_st, rfc2_st, fc3_st;
    logic c1_dn, r1_dn, p1_dn, c2_dn, r2_dn, p2_dn, fl_dn, fc1_dn, rfc1_dn, fc2_dn, rfc2_dn, fc3_dn;

    // --- Layer Instantiations ---
    conv1_top u_c1 (
        .clk(clk), .rst_n(rst_n), .start(c1_st),
        .image(image), .weight(c1_w), .bias(c1_b),
        .out_mem(c1_out), .busy(), .done(c1_dn)
    );

    // Pack Conv1 output for flat bus
    genvar i;
    generate
        for (i=0; i<6*28*28; i++) begin : pack_c1
            assign c1_flat[(i+1)*DATA_W-1 -: DATA_W] = c1_out[i/(28*28)][(i/28)%28][i%28];
        end
    endgenerate

    relu1_top u_r1 (
        .clk(clk), .rst_n(rst_n), .start(r1_st),
        .conv1_in_flat(c1_flat), .relu1_out_flat(r1_flat), .done(r1_dn)
    );

    maxpool1_top u_p1 (
        .clk(clk), .rst_n(rst_n), .start(p1_st),
        .pool_in_flat(r1_flat), .pool_out_flat(p1_flat), .done(p1_dn)
    );

    // Unpack Pool1 flat bus back to array
    generate
        for (i=0; i<6*14*14; i++) begin : unpack_p1
            assign p1_out[i/(14*14)][(i/14)%14][i%14] = p1_flat[(i+1)*DATA_W-1 -: DATA_W];
        end
    endgenerate

    conv2_top u_c2 (
        .clk(clk), .rst_n(rst_n), .start(c2_st),
        .image(p1_out), .weight(c2_w), .bias(c2_b),
        .out_mem(c2_out), .busy(), .done(c2_dn)
    );

    relu_tensor #(.CH(16), .ROWS(10), .COLS(10)) u_r2 (
        .clk(clk), .rst_n(rst_n), .start(r2_st),
        .data_in(c2_out), .data_out(r2_out), .done(r2_dn)
    );

    maxpool_tensor #(.CH(16), .IN_ROWS(10), .IN_COLS(10)) u_p2 (
        .clk(clk), .rst_n(rst_n), .start(p2_st),
        .data_in(r2_out), .data_out(p2_out), .done(p2_dn)
    );

    flatten #(.CH(16), .ROWS(5), .COLS(5)) u_flt (
        .clk(clk), .rst_n(rst_n), .start(fl_st),
        .tensor(p2_out), .vector(flat_vec), .done(fl_dn)
    );

    fc_layer_top #(.K(400), .N(120)) u_fc1 (
        .clk(clk), .rst_n(rst_n), .start(fc1_st),
        .vector(flat_vec), .weight(fc1_w), .bias(fc1_b),
        .result(fc1_out), .busy(), .done(fc1_dn)
    );

    relu_vector #(.N(120)) u_rfc1 (
        .clk(clk), .rst_n(rst_n), .start(rfc1_st),
        .data_in(fc1_out), .data_out(r_fc1_out), .done(rfc1_dn)
    );

    fc_layer_top #(.K(120), .N(84)) u_fc2 (
        .clk(clk), .rst_n(rst_n), .start(fc2_st),
        .vector(r_fc1_out), .weight(fc2_w), .bias(fc2_b),
        .result(fc2_out), .busy(), .done(fc2_dn)
    );

    relu_vector #(.N(84)) u_rfc2 (
        .clk(clk), .rst_n(rst_n), .start(rfc2_st),
        .data_in(fc2_out), .data_out(r_fc2_out), .done(rfc2_dn)
    );

    fc_layer_top #(.K(84), .N(10)) u_fc3 (
        .clk(clk), .rst_n(rst_n), .start(fc3_st),
        .vector(r_fc2_out), .weight(fc3_w), .bias(fc3_b),
        .result(final_out), .busy(), .done(fc3_dn)
    );

    // --- Master Control FSM ---
    typedef enum logic [3:0] {
        IDLE, S_C1, S_R1, S_P1, S_C2, S_R2, S_P2,
        S_FLT, S_FC1, S_RFC1, S_FC2, S_RFC2, S_FC3
    } state_t;
    state_t st;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= IDLE; busy <= 0; done <= 0;
            c1_st<=0; r1_st<=0; p1_st<=0; c2_st<=0; r2_st<=0; p2_st<=0;
            fl_st<=0; fc1_st<=0; rfc1_st<=0; fc2_st<=0; rfc2_st<=0; fc3_st<=0;
        end else begin
            c1_st<=0; r1_st<=0; p1_st<=0; c2_st<=0; r2_st<=0; p2_st<=0;
            fl_st<=0; fc1_st<=0; rfc1_st<=0; fc2_st<=0; rfc2_st<=0; fc3_st<=0;
            done <= 0;

            case (st)
                IDLE:   if (start)   begin busy <= 1; c1_st <= 1; st <= S_C1; end
                S_C1:   if (c1_dn)   begin r1_st <= 1; st <= S_R1; end
                S_R1:   if (r1_dn)   begin p1_st <= 1; st <= S_P1; end
                S_P1:   if (p1_dn)   begin c2_st <= 1; st <= S_C2; end
                S_C2:   if (c2_dn)   begin r2_st <= 1; st <= S_R2; end
                S_R2:   if (r2_dn)   begin p2_st <= 1; st <= S_P2; end
                S_P2:   if (p2_dn)   begin fl_st <= 1; st <= S_FLT; end
                S_FLT:  if (fl_dn)   begin fc1_st <= 1; st <= S_FC1; end
                S_FC1:  if (fc1_dn)  begin rfc1_st <= 1; st <= S_RFC1; end
                S_RFC1: if (rfc1_dn) begin fc2_st <= 1; st <= S_FC2; end
                S_FC2:  if (fc2_dn)  begin rfc2_st <= 1; st <= S_RFC2; end
                S_RFC2: if (rfc2_dn) begin fc3_st <= 1; st <= S_FC3; end
                S_FC3:  if (fc3_dn)  begin done <= 1; busy <= 0; st <= IDLE; end
            endcase
        end
    end
endmodule
