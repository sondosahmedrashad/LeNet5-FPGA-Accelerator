`timescale 1ns/1ps

module tb_conv1_rom;

    localparam int DATA_W   = 16;
    localparam int ACC_W    = 32;
    localparam int IMG_SIZE = 32;
    localparam int KH       = 5;
    localparam int KW       = 5;
    localparam int NFILT    = 6;
    localparam int OUT_SIZE = 28;

    logic clk;
    logic rst_n;

    logic start_old;
    logic start_rom;

    logic busy_old;
    logic done_old;

    logic busy_rom;
    logic done_rom;

    logic signed [DATA_W-1:0]
        image [IMG_SIZE][IMG_SIZE];

    logic signed [DATA_W-1:0]
        weight [NFILT][KH][KW];

    logic signed [DATA_W-1:0]
        bias [NFILT];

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
    // OLD Conv1
    // ============================================================

    conv1_top #(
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
    // NEW Conv1 ROM
    // ============================================================

    conv1_layer_rom_top #(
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
    // Load test image
    // ============================================================

    task automatic load_image;

        integer fd;
        integer rc;
        integer value;

        begin

            fd = $fopen(
                "D:/Vlsi/test_inputs/image_0_label_7.txt",
                "r"
            );

            if (fd == 0) begin
                $display("ERROR: Could not open test image");
                $finish;
            end

            for (int r = 0; r < IMG_SIZE; r++) begin

                for (int c = 0; c < IMG_SIZE; c++) begin

                    rc = $fscanf(
                        fd,
                        "%d",
                        value
                    );

                    if (rc != 1) begin

                        $display(
                            "ERROR reading image at r=%0d c=%0d",
                            r,
                            c
                        );

                        $finish;

                    end

                    image[r][c] = value;

                end

            end

            $fclose(fd);

            $display(
                "Loaded Conv1 input image: 1024 values"
            );

        end

    endtask


    // ============================================================
    // Load OLD Conv1 weights
    // ============================================================

    task automatic load_weights;

        integer fd;
        integer rc;
        integer value;

        begin

            fd = $fopen(
                "D:/Vlsi/weights/feature_extractor_0_weight.txt",
                "r"
            );

            if (fd == 0) begin
                $display("ERROR: Could not open Conv1 weight file");
                $finish;
            end

            for (int f = 0; f < NFILT; f++) begin

                for (int kr = 0; kr < KH; kr++) begin

                    for (int kc = 0; kc < KW; kc++) begin

                        rc = $fscanf(
                            fd,
                            "%d",
                            value
                        );

                        if (rc != 1) begin

                            $display(
                                "ERROR reading weight f=%0d kr=%0d kc=%0d",
                                f,
                                kr,
                                kc
                            );

                            $finish;

                        end

                        weight[f][kr][kc] = value;

                    end

                end

            end

            $fclose(fd);

            $display(
                "Loaded OLD Conv1 weights: 150 values"
            );

        end

    endtask


    // ============================================================
    // Load Conv1 biases
    // ============================================================

    task automatic load_bias;

        integer fd;
        integer rc;
        integer value;

        begin

            fd = $fopen(
                "D:/Vlsi/weights/feature_extractor_0_bias.txt",
                "r"
            );

            if (fd == 0) begin
                $display("ERROR: Could not open Conv1 bias file");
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
                "Loaded Conv1 biases: 6 values"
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


        rst_n     = 1'b0;

        start_old = 1'b0;
        start_rom = 1'b0;


        load_image();
        load_weights();
        load_bias();


        // ========================================================
        // Reset
        // ========================================================

        repeat (5)
            @(posedge clk);

        rst_n = 1'b1;

        repeat (3)
            @(posedge clk);


        // ========================================================
        // Start both implementations
        // ========================================================

        @(posedge clk);

        start_old = 1'b1;
        start_rom = 1'b1;

        @(posedge clk);

        start_old = 1'b0;
        start_rom = 1'b0;


        // ========================================================
        // Wait independently
        // ========================================================

        fork

            begin

                wait(done_old == 1'b1);

                $display(
                    "OLD Conv1 finished at time %0t",
                    $time
                );

            end

            begin

                wait(done_rom == 1'b1);

                $display(
                    "ROM Conv1 finished at time %0t",
                    $time
                );

            end

        join


        @(posedge clk);


        // ========================================================
        // Compare all outputs
        //
        // 6 × 28 × 28 = 4704
        // ========================================================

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


        // ========================================================
        // Results
        // ========================================================

        $display("");
        $display(
            "============================================================"
        );

        $display(
            "CONV1 ROM VS OLD"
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
            exact == 4704
            &&
            worst_abs_diff == 0
        ) begin

            $display(
                "PASS: Conv1 ROM exactly matches old Conv1"
            );

        end

        else begin

            $display(
                "FAIL: Conv1 ROM does NOT exactly match old Conv1"
            );

        end


        $display(
            "============================================================"
        );

        $display("");

        $finish;

    end

endmodule
