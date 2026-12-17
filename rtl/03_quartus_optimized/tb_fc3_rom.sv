`timescale 1ns/1ps

module tb_fc3_rom;

    localparam int W = 16;
    localparam int K = 84;
    localparam int N = 10;

    logic clk = 0;
    logic rst_n = 0;
    logic start = 0;

    logic busy_ref;
    logic done_ref;

    logic busy_rom;
    logic done_rom;

    logic signed [W-1:0] vector [K];

    logic signed [W-1:0] weight [N][K];
    logic signed [W-1:0] bias   [N];

    logic signed [W-1:0] result_ref [N];
    logic signed [W-1:0] result_rom [N];

    logic signed [W-1:0] wf [0:N*K-1];
    logic signed [W-1:0] bf [0:N-1];


    // ============================================================
    // OLD FC3 implementation
    // ============================================================
    fc_layer_top #(
        .K (K),
        .N (N)
    ) dut_ref (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (start),

        .vector (vector),
        .weight (weight),
        .bias   (bias),

        .result (result_ref),
        .busy   (busy_ref),
        .done   (done_ref)
    );


    // ============================================================
    // NEW FC3 ROM implementation
    // ============================================================
    fc3_layer_rom_top #(
        .K (K),
        .N (N)
    ) dut_rom (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (start),

        .vector (vector),
        .bias   (bias),

        .result (result_rom),
        .busy   (busy_rom),
        .done   (done_rom)
    );


    always #5 clk = ~clk;


    initial begin

        int fd;
        int val;
        int code;
        int n;

        int exact;
        int d;
        int worst;
        int worst_neuron;

        exact        = 0;
        worst        = 0;
        worst_neuron = 0;


        // ========================================================
        // Create deterministic FC3 input vector
        // Same input goes to OLD and ROM implementations.
        // ========================================================
        for (n = 0; n < K; n++) begin

            if ((n % 3) == 0)
                vector[n] = (n * 7) + 25;

            else if ((n % 3) == 1)
                vector[n] = (n * 3) + 11;

            else
                vector[n] = 0;

        end


        // ========================================================
        // Read FC3 weights
        // ========================================================
        fd = $fopen(
            "D:/Vlsi/weights/classifier_4_weight.txt",
            "r"
        );

        if (!fd)
            $fatal(1, "FC3 weight open failed");

        for (n = 0; n < N*K; n++) begin

            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(1, "FC3 weight read failed");

            wf[n] = val;

        end

        $fclose(fd);


        // ========================================================
        // Load weights into OLD reference implementation
        // ========================================================
        n = 0;

        for (int f = 0; f < N; f++) begin

            for (int k = 0; k < K; k++) begin

                weight[f][k] = wf[n];
                n++;

            end

        end


        // ========================================================
        // Read FC3 biases
        // ========================================================
        fd = $fopen(
            "D:/Vlsi/weights/classifier_4_bias.txt",
            "r"
        );

        if (!fd)
            $fatal(1, "FC3 bias open failed");

        for (n = 0; n < N; n++) begin

            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(1, "FC3 bias read failed");

            bf[n] = val;

        end

        $fclose(fd);


        for (n = 0; n < N; n++)
            bias[n] = bf[n];


        // ========================================================
        // Reset
        // ========================================================
        repeat (3)
            @(negedge clk);

        rst_n = 1'b1;


        // ========================================================
        // Start both
        // ========================================================
        repeat (2)
            @(negedge clk);

        start = 1'b1;

        @(negedge clk);

        start = 1'b0;


        // ========================================================
        // Wait for both independently
        // ========================================================
        fork

            begin
                wait(done_ref == 1'b1);

                $display(
                    "Reference FC3 finished at time %0t",
                    $time
                );
            end

            begin
                wait(done_rom == 1'b1);

                $display(
                    "ROM FC3 finished at time %0t",
                    $time
                );
            end

        join


        @(negedge clk);


        // ========================================================
        // Compare OLD vs ROM FC3
        // ========================================================
        for (n = 0; n < N; n++) begin

            d = result_ref[n] - result_rom[n];

            if (d < 0)
                d = -d;

            if (d > worst) begin
                worst        = d;
                worst_neuron = n;
            end

            if (d == 0)
                exact++;

        end


        $display(
            "============================================================"
        );

        $display(
            "FC3 ROM vs OLD: exact=%0d/%0d worst_abs_diff=%0d at neuron %0d",
            exact,
            N,
            worst,
            worst_neuron
        );

        $display(
            "============================================================"
        );


        if (worst != 0)
            $fatal(
                1,
                "FC3 ROM does not exactly match old FC3"
            );


        $display(
            "PASS: FC3 ROM exactly matches old FC3"
        );

        $finish;

    end

endmodule
