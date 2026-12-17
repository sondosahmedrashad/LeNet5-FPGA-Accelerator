`timescale 1ns/1ps

module relu_tensor #(
    parameter int DATA_W = 16,
    parameter int CH     = 16,
    parameter int ROWS   = 10,
    parameter int COLS   = 10
)(
    input  logic clk,
    input  logic rst_n,
    input  logic start,

    input  logic signed [DATA_W-1:0]
        data_in [CH][ROWS][COLS],

    output logic signed [DATA_W-1:0]
        data_out [CH][ROWS][COLS],

    output logic done
);

    // ============================================================
    // Combinational ReLU
    // No output tensor registers
    // ============================================================

    always_comb begin

        for (int c = 0; c < CH; c = c + 1) begin
            for (int r = 0; r < ROWS; r = r + 1) begin
                for (int x = 0; x < COLS; x = x + 1) begin

                    if (data_in[c][r][x][DATA_W-1])
                        data_out[c][r][x] = '0;
                    else
                        data_out[c][r][x] = data_in[c][r][x];

                end
            end
        end

    end


    // ============================================================
    // Done pulse
    // Preserve same control behavior
    // ============================================================

    always_ff @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin
            done <= 1'b0;
        end

        else begin

            done <= 1'b0;

            if (start)
                done <= 1'b1;

        end

    end

endmodule