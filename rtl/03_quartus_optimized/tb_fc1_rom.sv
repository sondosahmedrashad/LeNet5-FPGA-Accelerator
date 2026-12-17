`timescale 1ns/1ps

module tb_fc1_rom;

    localparam int W = 16;
    localparam int K = 400;
    localparam int N = 120;

    logic clk = 0;
    logic rst_n = 0;
    logic start = 0;
    logic busy;
    logic done;

    logic signed [W-1:0] vector[K];
    logic signed [W-1:0] bias[N];
    logic signed [W-1:0] result[N];
    logic signed [W-1:0] gold[N];

    logic signed [W-1:0] vf[0:K-1];
    logic signed [W-1:0] bf[0:N-1];
    logic signed [W-1:0] gf[0:N-1];

    fc1_layer_rom_top #(
        .K(K),
        .N(N)
    ) dut (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (start),
        .vector (vector),
        .bias   (bias),
        .result (result),
        .busy   (busy),
        .done   (done)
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

        exact = 0;
        worst = 0;
        worst_neuron = 0;

        // ------------------------------------------------------------
        // Read flattened FC1 input
        // ------------------------------------------------------------
        fd = $fopen(
            "D:/Vlsi/golden_outputs/flattened.txt",
            "r"
        );

        if (!fd)
            $fatal(1, "flatten open");

        for (n = 0; n < K; n++) begin
            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(1, "flatten read");

            vf[n] = val;
        end

        $fclose(fd);


        // ------------------------------------------------------------
        // Read FC1 bias
        // ------------------------------------------------------------
        fd = $fopen(
            "D:/Vlsi/weights/classifier_0_bias.txt",
            "r"
        );

        if (!fd)
            $fatal(1, "fc1 bias open");

        for (n = 0; n < N; n++) begin
            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(1, "fc1 bias read");

            bf[n] = val;
        end

        $fclose(fd);


        // ------------------------------------------------------------
        // Read corrected integer-Q8.8 FC1 golden output
        // ------------------------------------------------------------
        fd = $fopen(
            "D:/Vlsi/golden_outputs/fc1_rtl_golden.txt",
            "r"
        );

        if (!fd)
            $fatal(1, "fc1 golden open");

        for (n = 0; n < N; n++) begin
            code = $fscanf(fd, "%d", val);

            if (code != 1)
                $fatal(1, "fc1 golden read");

            gf[n] = val;
        end

        $fclose(fd);


        // ------------------------------------------------------------
        // Load DUT inputs
        // ------------------------------------------------------------
        for (n = 0; n < K; n++)
            vector[n] = vf[n];

        for (n = 0; n < N; n++)
            bias[n] = bf[n];


        // ------------------------------------------------------------
        // Reset
        // ------------------------------------------------------------
        repeat (3)
            @(negedge clk);

        rst_n = 1;


        // ------------------------------------------------------------
        // Start FC1 ROM version
        // ------------------------------------------------------------
        repeat (2)
            @(negedge clk);

        start = 1;

        @(negedge clk);

        start = 0;


        // ------------------------------------------------------------
        // Wait for completion
        // ------------------------------------------------------------
        wait(done);

        @(negedge clk);


        // ------------------------------------------------------------
        // Compare DUT output against golden output
        // ------------------------------------------------------------
        for (n = 0; n < N; n++) begin

            d = result[n] - gf[n];

            if (d < 0)
                d = -d;

            if (d > worst) begin
                worst = d;
                worst_neuron = n;
            end

            if (d == 0)
                exact++;

        end


        $display(
            "============================================================"
        );

        $display(
            "FC1 ROM: exact=%0d/%0d worst_abs_diff=%0d at neuron %0d",
            exact,
            N,
            worst,
            worst_neuron
        );

        $display(
            "============================================================"
        );


        if (worst > 3)
            $fatal(1, "FC1 ROM residual exceeds 3 LSB");


        $display("PASS: FC1 ROM within +/-3 LSB");

        $finish;
    end

endmodule
