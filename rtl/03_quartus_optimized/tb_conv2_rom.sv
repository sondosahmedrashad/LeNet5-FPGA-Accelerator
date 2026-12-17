`timescale 1ns/1ps

module tb_conv2_rom;

    localparam int DATA_W   = 16;
    localparam int ACC_W    = 32;

    localparam int IN_CH    = 6;
    localparam int IN_SIZE  = 14;

    localparam int NFILT    = 16;

    localparam int KH       = 5;
    localparam int KW       = 5;

    localparam int OUT_SIZE = 10;


    // ============================================================
    // Clock / Reset / Start
    // ============================================================

    logic clk;
    logic rst_n;

    logic start_old;
    logic start_rom;

    logic busy_old;
    logic done_old;

    logic busy_rom;
    logic done_rom;


    // ============================================================
    // Input / Parameters
    // ============================================================

    logic signed [DATA_W-1:0]
        image [IN_CH][IN_SIZE][IN_SIZE];

    logic signed [DATA_W-1:0]
        weight [NFILT][IN_CH][KH][KW];

    logic signed [DATA_W-1:0]
        bias [NFILT];


    // ============================================================
    // Outputs
    // ============================================================

    logic signed [DATA_W-1:0]
        out_old [NFILT][OUT_SIZE][OUT_SIZE];

    logic signed [DATA_W-1:0]
        out_rom [NFILT][OUT_SIZE][OUT_SIZE];


    // ============================================================
    // Clock
    // ============================================================

    initial begin
        clk = 1'b0;

        forever #5 clk = ~clk;
    end


    // ============================================================
    // OLD Conv2
    // ============================================================

    conv2_top #(
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W)
    ) dut_old (
        .clk     (clk),
        .rst_n   (rst_n),
        .start   (start_old),

        .image   (image),
        .weight  (weight),
        .bias    (bias),

        .out_mem (out_old),

        .busy    (busy_old),
        .done    (done_old)
    );


    // ============================================================
    // NEW Conv2 ROM
    // ============================================================

    conv2_layer_rom_top #(
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W)
    ) dut_rom (
        .clk     (clk),
        .rst_n   (rst_n),
        .start   (start_rom),

        .image   (image),
        .bias    (bias),

        .out_mem (out_rom),

        .busy    (busy_rom),
        .done    (done_rom)
    );


    // ============================================================
    // Load Pool1 Input
    //
    // Expected ordering:
    // channel -> row -> column
    // 6 x 14 x 14 = 1176 values
    // ============================================================

    task automatic load_pool1;

        integer fd;
        integer rc;
        integer value;

        begin

            fd = $fopen(
                "D:/Vlsi/golden_outputs/pool1.txt",
                "r"
            );

            if (fd == 0) begin

                $display(
                    "ERROR: Could not open pool1.txt"
                );

                $finish;

            end


            for (int ch = 0; ch < IN_CH; ch++) begin

                for (int r = 0; r < IN_SIZE; r++) begin

                    for (int c = 0; c < IN_SIZE; c++) begin

                        rc = $fscanf(
                            fd,
                            "%d",
                            value
                        );

                        if (rc != 1) begin

                            $display(
                                "ERROR reading pool1 at ch=%0d r=%0d c=%0d",
                                ch,
                                r,
                                c
                            );

                            $finish;

                        end

                        image[ch][r][c] =
                            value;

                    end

                end

            end


            $fclose(fd);

            $display(
                "Loaded Pool1 input: 1176 values"
            );

        end

    endtask


    // ============================================================
    // Load OLD Conv2 Weights
    //
    // Ordering:
    // filter -> channel -> kernel row -> kernel col
    //
    // 16 x 6 x 5 x 5 = 2400 values
    // ============================================================

    task automatic load_weights;

        integer fd;
        integer rc;
        integer value;

        begin

            fd = $fopen(
                "D:/Vlsi/weights/feature_extractor_3_weight.txt",
                "r"
            );

            if (fd == 0) begin

                $display(
                    "ERROR: Could not open Conv2 weight file"
                );

                $finish;

            end


            for (int f = 0; f < NFILT; f++) begin

                for (int ch = 0; ch < IN_CH; ch++) begin

                    for (int kr = 0; kr < KH; kr++) begin

                        for (int kc = 0; kc < KW; kc++) begin

                            rc = $fscanf(
                                fd,
                                "%d",
                                value
                            );

                            if (rc != 1) begin

                                $display(
                                    "ERROR reading weight f=%0d ch=%0d kr=%0d kc=%0d",
                                    f,
                                    ch,
                                    kr,
                                    kc
                                );

                                $finish;

                            end

                            weight[f][ch][kr][kc] =
                                value;

                        end

                    end

                end

            end


            $fclose(fd);

            $display(
                "Loaded OLD Conv2 weights: 2400 values"
            );

        end

    endtask


    // ============================================================
    // Load Conv2 Biases
    // ============================================================

    task automatic load_bias;

        integer fd;
        integer rc;
        integer value;

        begin

            fd = $fopen(
                "D:/Vlsi/weights/feature_extractor_3_bias.txt",
                "r"
            );

            if (fd == 0) begin

                $display(
                    "ERROR: Could not open Conv2 bias file"
                );

                $finish;

            end


            for (int f = 0; f < NFILT; f++) begin

                rc = $fscanf(
                    fd,
                    "%d",
                    value
                );

                if (rc != 1) begin

                    $display(
                        "ERROR reading bias f=%0d",
                        f
                    );

                    $finish;

                end

                bias[f] = value;

            end


            $fclose(fd);

            $display(
                "Loaded Conv2 biases: 16 values"
            );

        end

    endtask


    // ============================================================
    // Test
    // ============================================================

    initial begin

        integer exact;
        integer total;
        integer diff;
        integer abs_diff;
        integer worst_abs_diff;

        integer worst_f;
        integer worst_r;
        integer worst_c;


        // --------------------------------------------------------
        // Initial values
        // --------------------------------------------------------

        rst_n     = 1'b0;

        start_old = 1'b0;
        start_rom = 1'b0;


        // --------------------------------------------------------
        // Load files
        // --------------------------------------------------------

        load_pool1();
        load_weights();
        load_bias();


        // --------------------------------------------------------
        // Reset
        // --------------------------------------------------------

        repeat (5)
            @(posedge clk);

        rst_n = 1'b1;

        repeat (3)
            @(posedge clk);


        // --------------------------------------------------------
        // Start both implementations
        // --------------------------------------------------------

        @(posedge clk);

        start_old = 1'b1;
        start_rom = 1'b1;

        @(posedge clk);

        start_old = 1'b0;
        start_rom = 1'b0;


        // --------------------------------------------------------
        // Wait independently
        //
        // Do NOT use:
        // wait(done_old && done_rom)
        //
        // because their done pulses may occur on different cycles.
        // --------------------------------------------------------

        fork

            begin

                wait(done_old == 1'b1);

                $display(
                    "OLD Conv2 finished at time %0t",
                    $time
                );

            end


            begin

                wait(done_rom == 1'b1);

                $display(
                    "ROM Conv2 finished at time %0t",
                    $time
                );

            end

        join


        // Give outputs one extra clock
        @(posedge clk);


        // --------------------------------------------------------
        // Compare all 1600 outputs
        // --------------------------------------------------------

        exact          = 0;
        total          = 0;

        worst_abs_diff = 0;

        worst_f = 0;
        worst_r = 0;
        worst_c = 0;


        for (int f = 0; f < NFILT; f++) begin

            for (int r = 0; r < OUT_SIZE; r++) begin

                for (int c = 0; c < OUT_SIZE; c++) begin

                    total = total + 1;

                    diff =
                        $signed(out_rom[f][r][c])
                        -
                        $signed(out_old[f][r][c]);

                    if (diff < 0)
                        abs_diff = -diff;
                    else
                        abs_diff = diff;


                    if (abs_diff == 0)
                        exact = exact + 1;


                    if (abs_diff > worst_abs_diff) begin

                        worst_abs_diff = abs_diff;

                        worst_f = f;
                        worst_r = r;
                        worst_c = c;

                    end

                end

            end

        end


        // --------------------------------------------------------
        // Results
        // --------------------------------------------------------

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "CONV2 ROM VS OLD"
        );

        $display(
            "============================================================"
        );

        $display(
            "Exact matches   = %0d / %0d",
            exact,
            total
        );

        $display(
            "Worst abs diff  = %0d",
            worst_abs_diff
        );

        $display(
            "Worst position  = filter %0d, row %0d, col %0d",
            worst_f,
            worst_r,
            worst_c
        );

        $display(
            "OLD value       = %0d",
            $signed(
                out_old
                [worst_f]
                [worst_r]
                [worst_c]
            )
        );

        $display(
            "ROM value       = %0d",
            $signed(
                out_rom
                [worst_f]
                [worst_r]
                [worst_c]
            )
        );

        $display(
            "============================================================"
        );


        if (
            exact == 1600
            &&
            worst_abs_diff == 0
        ) begin

            $display(
                "PASS: Conv2 ROM exactly matches old Conv2"
            );

        end

        else begin

            $display(
                "FAIL: Conv2 ROM does NOT exactly match old Conv2"
            );

        end


        $display(
            "============================================================"
        );

        $display("");


        $finish;

    end

endmodule
