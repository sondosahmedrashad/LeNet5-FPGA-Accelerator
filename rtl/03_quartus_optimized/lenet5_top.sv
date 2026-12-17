`timescale 1ns/1ps

module lenet5_top #(
    parameter int DATA_W = 16,
    parameter int ACC_W  = 32
) (
    input  logic clk,
    input  logic rst_n,
    input  logic start,

    input  logic signed [DATA_W-1:0] image[32][32],

    // ============================================================
    // Conv1 weights are now stored internally in ROM
    // ============================================================

    input  logic signed [DATA_W-1:0] c1_b[6],

    // ============================================================
    // Conv2 weights are stored internally in ROM
    // ============================================================

    input  logic signed [DATA_W-1:0] c2_b[16],

    // ============================================================
    // FC weights are stored internally in ROM
    // ============================================================

    input  logic signed [DATA_W-1:0] fc1_b[120],
    input  logic signed [DATA_W-1:0] fc2_b[84],
    input  logic signed [DATA_W-1:0] fc3_b[10],

    output logic signed [DATA_W-1:0] final_out[10],

    output logic busy,
    output logic done
);


    // ============================================================
    // Intermediate Tensors and Vectors
    // ============================================================

    logic signed [DATA_W-1:0] c1_out[6][28][28];

    logic signed [DATA_W-1:0] r1_out[6][28][28];

    logic signed [DATA_W-1:0] p1_out[6][14][14];


    logic signed [DATA_W-1:0] c2_out[16][10][10];

    logic signed [DATA_W-1:0] r2_out[16][10][10];

    logic signed [DATA_W-1:0] p2_out[16][5][5];


    logic signed [DATA_W-1:0] flat_vec[400];


    logic signed [DATA_W-1:0] fc1_out[120];

    logic signed [DATA_W-1:0] r_fc1_out[120];


    logic signed [DATA_W-1:0] fc2_out[84];

    logic signed [DATA_W-1:0] r_fc2_out[84];


    // ============================================================
    // Handshake Signals
    // ============================================================

    logic c1_st;
    logic r1_st;
    logic p1_st;

    logic c2_st;
    logic r2_st;
    logic p2_st;

    logic fl_st;

    logic fc1_st;
    logic rfc1_st;

    logic fc2_st;
    logic rfc2_st;

    logic fc3_st;


    logic c1_dn;
    logic r1_dn;
    logic p1_dn;

    logic c2_dn;
    logic r2_dn;
    logic p2_dn;

    logic fl_dn;

    logic fc1_dn;
    logic rfc1_dn;

    logic fc2_dn;
    logic rfc2_dn;

    logic fc3_dn;


    // ============================================================
    // Conv1 - INTERNAL WEIGHT ROM
    //
    // Conv1 weights are no longer top-level inputs.
    // ============================================================

    conv1_layer_rom_top #(
        .DATA_W    (DATA_W),
        .ACC_W     (ACC_W),

        .IMG_SIZE  (32),

        .KH        (5),
        .KW        (5),
        .K         (25),

        .OUT_SIZE  (28),
        .NFILT     (6),

        .TILE_ROWS (4),
        .TILE_COLS (4)
    ) u_c1 (
        .clk     (clk),
        .rst_n   (rst_n),
        .start   (c1_st),

        .image   (image),
        .bias    (c1_b),

        .out_mem (c1_out),

        .busy    (),
        .done    (c1_dn)
    );


    // ============================================================
    // ReLU1
    //
    // 6 x 28 x 28
    // ============================================================

    relu_tensor #(
        .CH   (6),
        .ROWS (28),
        .COLS (28)
    ) u_r1 (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (r1_st),

        .data_in  (c1_out),
        .data_out (r1_out),

        .done     (r1_dn)
    );


    // ============================================================
    // Pool1
    //
    // 6 x 28 x 28 -> 6 x 14 x 14
    // ============================================================

    maxpool_tensor #(
        .CH      (6),
        .IN_ROWS (28),
        .IN_COLS (28)
    ) u_p1 (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (p1_st),

        .data_in  (r1_out),
        .data_out (p1_out),

        .done     (p1_dn)
    );


    // ============================================================
    // Conv2 - INTERNAL WEIGHT ROM
    //
    // Conv2 weights are no longer top-level inputs.
    // ============================================================

    conv2_layer_rom_top #(
        .DATA_W   (DATA_W),
        .ACC_W    (ACC_W),

        .IN_CH    (6),
        .IN_SIZE  (14),

        .NFILT    (16),

        .KH       (5),
        .KW       (5),

        .OUT_SIZE (10)
    ) u_c2 (
        .clk     (clk),
        .rst_n   (rst_n),
        .start   (c2_st),

        .image   (p1_out),
        .bias    (c2_b),

        .out_mem (c2_out),

        .busy    (),
        .done    (c2_dn)
    );


    // ============================================================
    // ReLU2
    // ============================================================

    relu_tensor #(
        .CH   (16),
        .ROWS (10),
        .COLS (10)
    ) u_r2 (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (r2_st),

        .data_in  (c2_out),
        .data_out (r2_out),

        .done     (r2_dn)
    );


    // ============================================================
    // Pool2
    // ============================================================

    maxpool_tensor #(
        .CH      (16),
        .IN_ROWS (10),
        .IN_COLS (10)
    ) u_p2 (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (p2_st),

        .data_in  (r2_out),
        .data_out (p2_out),

        .done     (p2_dn)
    );


    // ============================================================
    // Flatten
    //
    // 16 x 5 x 5 -> 400
    // ============================================================

    flatten #(
        .CH   (16),
        .ROWS (5),
        .COLS (5)
    ) u_flt (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (fl_st),

        .tensor (p2_out),
        .vector (flat_vec),

        .done   (fl_dn)
    );


    // ============================================================
    // FC1 - INTERNAL WEIGHT ROM
    // ============================================================

    fc1_layer_rom_top #(
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W),
        .K      (400),
        .N      (120)
    ) u_fc1 (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (fc1_st),

        .vector (flat_vec),
        .bias   (fc1_b),

        .result (fc1_out),

        .busy   (),
        .done   (fc1_dn)
    );


    // ============================================================
    // FC1 ReLU
    // ============================================================

    relu_vector #(
        .N (120)
    ) u_rfc1 (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (rfc1_st),

        .data_in  (fc1_out),
        .data_out (r_fc1_out),

        .done     (rfc1_dn)
    );


    // ============================================================
    // FC2 - INTERNAL WEIGHT ROM
    // ============================================================

    fc2_layer_rom_top #(
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W),
        .K      (120),
        .N      (84)
    ) u_fc2 (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (fc2_st),

        .vector (r_fc1_out),
        .bias   (fc2_b),

        .result (fc2_out),

        .busy   (),
        .done   (fc2_dn)
    );


    // ============================================================
    // FC2 ReLU
    // ============================================================

    relu_vector #(
        .N (84)
    ) u_rfc2 (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (rfc2_st),

        .data_in  (fc2_out),
        .data_out (r_fc2_out),

        .done     (rfc2_dn)
    );


    // ============================================================
    // FC3 - INTERNAL WEIGHT ROM
    // ============================================================

    fc3_layer_rom_top #(
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W),
        .K      (84),
        .N      (10)
    ) u_fc3 (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (fc3_st),

        .vector (r_fc2_out),
        .bias   (fc3_b),

        .result (final_out),

        .busy   (),
        .done   (fc3_dn)
    );


    // ============================================================
    // Master Control FSM
    // ============================================================

    typedef enum logic [3:0] {

        IDLE,

        S_C1,
        S_R1,
        S_P1,

        S_C2,
        S_R2,
        S_P2,

        S_FLT,

        S_FC1,
        S_RFC1,

        S_FC2,
        S_RFC2,

        S_FC3

    } state_t;


    state_t st;


    // ============================================================
    // Master FSM
    // ============================================================

    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            st   <= IDLE;

            busy <= 1'b0;
            done <= 1'b0;


            c1_st <= 1'b0;
            r1_st <= 1'b0;
            p1_st <= 1'b0;


            c2_st <= 1'b0;
            r2_st <= 1'b0;
            p2_st <= 1'b0;


            fl_st <= 1'b0;


            fc1_st  <= 1'b0;
            rfc1_st <= 1'b0;


            fc2_st  <= 1'b0;
            rfc2_st <= 1'b0;


            fc3_st <= 1'b0;

        end


        else begin

            // ====================================================
            // Default start pulses
            // ====================================================

            c1_st <= 1'b0;
            r1_st <= 1'b0;
            p1_st <= 1'b0;


            c2_st <= 1'b0;
            r2_st <= 1'b0;
            p2_st <= 1'b0;


            fl_st <= 1'b0;


            fc1_st  <= 1'b0;
            rfc1_st <= 1'b0;


            fc2_st  <= 1'b0;
            rfc2_st <= 1'b0;


            fc3_st <= 1'b0;


            done <= 1'b0;


            // ====================================================
            // State Machine
            // ====================================================

            case (st)

                // ------------------------------------------------
                // IDLE
                // ------------------------------------------------

                IDLE: begin

                    if (start) begin

                        busy  <= 1'b1;

                        c1_st <= 1'b1;

                        st <= S_C1;

                    end

                end


                // ------------------------------------------------
                // Conv1
                // ------------------------------------------------

                S_C1: begin

                    if (c1_dn) begin

                        r1_st <= 1'b1;

                        st <= S_R1;

                    end

                end


                // ------------------------------------------------
                // ReLU1
                // ------------------------------------------------

                S_R1: begin

                    if (r1_dn) begin

                        p1_st <= 1'b1;

                        st <= S_P1;

                    end

                end


                // ------------------------------------------------
                // Pool1
                // ------------------------------------------------

                S_P1: begin

                    if (p1_dn) begin

                        c2_st <= 1'b1;

                        st <= S_C2;

                    end

                end


                // ------------------------------------------------
                // Conv2 ROM
                // ------------------------------------------------

                S_C2: begin

                    if (c2_dn) begin

                        r2_st <= 1'b1;

                        st <= S_R2;

                    end

                end


                // ------------------------------------------------
                // ReLU2
                // ------------------------------------------------

                S_R2: begin

                    if (r2_dn) begin

                        p2_st <= 1'b1;

                        st <= S_P2;

                    end

                end


                // ------------------------------------------------
                // Pool2
                // ------------------------------------------------

                S_P2: begin

                    if (p2_dn) begin

                        fl_st <= 1'b1;

                        st <= S_FLT;

                    end

                end


                // ------------------------------------------------
                // Flatten
                // ------------------------------------------------

                S_FLT: begin

                    if (fl_dn) begin

                        fc1_st <= 1'b1;

                        st <= S_FC1;

                    end

                end


                // ------------------------------------------------
                // FC1
                // ------------------------------------------------

                S_FC1: begin

                    if (fc1_dn) begin

                        rfc1_st <= 1'b1;

                        st <= S_RFC1;

                    end

                end


                // ------------------------------------------------
                // FC1 ReLU
                // ------------------------------------------------

                S_RFC1: begin

                    if (rfc1_dn) begin

                        fc2_st <= 1'b1;

                        st <= S_FC2;

                    end

                end


                // ------------------------------------------------
                // FC2
                // ------------------------------------------------

                S_FC2: begin

                    if (fc2_dn) begin

                        rfc2_st <= 1'b1;

                        st <= S_RFC2;

                    end

                end


                // ------------------------------------------------
                // FC2 ReLU
                // ------------------------------------------------

                S_RFC2: begin

                    if (rfc2_dn) begin

                        fc3_st <= 1'b1;

                        st <= S_FC3;

                    end

                end


                // ------------------------------------------------
                // FC3
                // ------------------------------------------------

                S_FC3: begin

                    if (fc3_dn) begin

                        done <= 1'b1;

                        busy <= 1'b0;

                        st <= IDLE;

                    end

                end


                // ------------------------------------------------
                // Default
                // ------------------------------------------------

                default: begin

                    st <= IDLE;

                end

            endcase

        end

    end

endmodule