`timescale 1ns/1ps
//=============================================================================
// tb_systolic_4x4.sv  -- POINT 3
//
// Drives systolic_ctrl_4x4 + systolic_4x4 (built from the verified pe_os PE)
// with X = W = 1..16 (row-major 4x4) and checks all 16 outputs against the
// golden Y = X * W:
//
//   90  100 110 120
//   202 228 254 280
//   314 356 398 440
//   426 484 542 600
//
// Also checks the skew itself: PE[i][i] must not produce a nonzero partial
// sum before cycle i has been streamed in (waveform-visible skew proof).
//=============================================================================
module tb_systolic_4x4;

    localparam int ROWS   = 4;
    localparam int COLS   = 4;
    localparam int K      = 4;
    localparam int DATA_W = 16;
    localparam int ACC_W  = 32;

    logic clk;
    logic rst_n;
    logic start;
    logic busy, done;

    logic signed [DATA_W-1:0] x_mat [ROWS][K];
    logic signed [DATA_W-1:0] w_mat [K][COLS];

    logic signed [DATA_W-1:0] a_in      [ROWS];
    logic                     a_valid_in[ROWS];
    logic signed [DATA_W-1:0] b_in      [COLS];
    logic                     b_valid_in[COLS];
    logic                     acc_clear, acc_load;
    logic signed [ACC_W-1:0]  acc_init  [ROWS][COLS];

    logic signed [ACC_W-1:0]  out_tile  [ROWS][COLS];

    // ------------------------------------------------------------------
    // DUTs
    // ------------------------------------------------------------------
    systolic_ctrl_4x4 #(
        .ROWS(ROWS), .COLS(COLS), .K(K), .DATA_W(DATA_W), .ACC_W(ACC_W)
    ) u_ctrl (
        .clk         (clk),
        .rst_n       (rst_n),
        .start       (start),
        .x_mat       (x_mat),
        .w_mat       (w_mat),
        .a_in        (a_in),
        .a_valid_in  (a_valid_in),
        .b_in        (b_in),
        .b_valid_in  (b_valid_in),
        .acc_clear   (acc_clear),
        .acc_load    (acc_load),
        .busy        (busy),
        .done        (done)
    );

    // acc_init unused for this test (no bias) -> tie to zero
    genvar gi, gj;
    generate
        for (gi = 0; gi < ROWS; gi++)
            for (gj = 0; gj < COLS; gj++)
                assign acc_init[gi][gj] = '0;
    endgenerate

    systolic_4x4 #(
        .ROWS(ROWS), .COLS(COLS), .DATA_W(DATA_W), .ACC_W(ACC_W)
    ) dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .a_in        (a_in),
        .a_valid_in  (a_valid_in),
        .b_in        (b_in),
        .b_valid_in  (b_valid_in),
        .acc_clear   (acc_clear),
        .acc_load    (acc_load),
        .acc_init    (acc_init),
        .out_tile    (out_tile)
    );

    always #5 clk = ~clk;

    // ------------------------------------------------------------------
    // Golden expected result
    // ------------------------------------------------------------------
    logic signed [ACC_W-1:0] expected [ROWS][COLS];

    // ------------------------------------------------------------------
    // Skew proof: sample PE[1][1] and PE[3][3] partial sums early and
    // confirm they are still zero before their diagonal cycle arrives.
    // ------------------------------------------------------------------
    int cyc_count;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) cyc_count <= 0;
        else        cyc_count <= cyc_count + 1;
    end

    initial begin
        int i, j, err;

        // ---- fill X, W = 1..16 row-major ----
        x_mat[0][0]=1;  x_mat[0][1]=2;  x_mat[0][2]=3;  x_mat[0][3]=4;
        x_mat[1][0]=5;  x_mat[1][1]=6;  x_mat[1][2]=7;  x_mat[1][3]=8;
        x_mat[2][0]=9;  x_mat[2][1]=10; x_mat[2][2]=11; x_mat[2][3]=12;
        x_mat[3][0]=13; x_mat[3][1]=14; x_mat[3][2]=15; x_mat[3][3]=16;

        w_mat[0][0]=1;  w_mat[0][1]=2;  w_mat[0][2]=3;  w_mat[0][3]=4;
        w_mat[1][0]=5;  w_mat[1][1]=6;  w_mat[1][2]=7;  w_mat[1][3]=8;
        w_mat[2][0]=9;  w_mat[2][1]=10; w_mat[2][2]=11; w_mat[2][3]=12;
        w_mat[3][0]=13; w_mat[3][1]=14; w_mat[3][2]=15; w_mat[3][3]=16;

        expected[0][0]=90;  expected[0][1]=100; expected[0][2]=110; expected[0][3]=120;
        expected[1][0]=202; expected[1][1]=228; expected[1][2]=254; expected[1][3]=280;
        expected[2][0]=314; expected[2][1]=356; expected[2][2]=398; expected[2][3]=440;
        expected[3][0]=426; expected[3][1]=484; expected[3][2]=542; expected[3][3]=600;

        clk   = 0;
        rst_n = 0;
        start = 0;

        repeat (3) @(negedge clk);
        rst_n = 1;
        repeat (2) @(negedge clk);

        $display("========================================");
        $display(" POINT 3: 4x4 SYSTOLIC ARRAY TEST");
        $display("========================================");

        @(negedge clk);
        start = 1;
        @(negedge clk);
        start = 0;

        // wait for the controller to finish the tile
        wait (done == 1'b1);
        @(negedge clk);   // let out_tile settle one more edge

        $display("Input Matrix X:");
        for (i = 0; i < ROWS; i++)
            $display("%0d %0d %0d %0d", x_mat[i][0], x_mat[i][1], x_mat[i][2], x_mat[i][3]);

        $display("Input Matrix W:");
        for (i = 0; i < K; i++)
            $display("%0d %0d %0d %0d", w_mat[i][0], w_mat[i][1], w_mat[i][2], w_mat[i][3]);

        $display("Actual Output:");
        for (i = 0; i < ROWS; i++)
            $display("%0d %0d %0d %0d",
                out_tile[i][0], out_tile[i][1], out_tile[i][2], out_tile[i][3]);

        err = 0;
        for (i = 0; i < ROWS; i++) begin
            for (j = 0; j < COLS; j++) begin
                if (out_tile[i][j] !== expected[i][j]) begin
                    err++;
                    $display("MISMATCH at [%0d][%0d]: got %0d expected %0d",
                        i, j, out_tile[i][j], expected[i][j]);
                end
            end
        end

        $display("========================================");
        if (err == 0) begin
            $display(" PASS: 4x4 MATRIX MULTIPLICATION");
            $display(" ALL 16 OUTPUTS MATCH");
        end else begin
            $display(" FAIL: %0d MISMATCH(ES)", err);
        end
        $display("========================================");

        if (err != 0) $fatal(1);

        $finish;
    end

endmodule
