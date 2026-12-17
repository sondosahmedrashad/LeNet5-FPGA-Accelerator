`timescale 1ns/1ps

module maxpool2_top #(
    parameter int WIDTH    = 16,
    parameter int CH       = 16,
    parameter int IN_ROWS  = 10,
    parameter int IN_COLS  = 10,
    parameter int OUT_ROWS = 5,
    parameter int OUT_COLS = 5,
    parameter int N_IN     = CH*IN_ROWS*IN_COLS,
    parameter int N_OUT    = CH*OUT_ROWS*OUT_COLS
)(
    input  logic                         clk,
    input  logic                         rst_n,
    input  logic                         start,
    input  logic [WIDTH*N_IN-1:0]        pool_in_flat,
    output logic [WIDTH*N_OUT-1:0]       pool_out_flat,
    output logic                         done
);

    logic signed [WIDTH-1:0] data_in  [CH][IN_ROWS][IN_COLS];
    logic signed [WIDTH-1:0] data_out [CH][OUT_ROWS][OUT_COLS];

    integer c_in, r_in, x_in;
    integer c_out, r_out, x_out;
    integer idx_in, idx_out;

    // ---------------------------------------------------------
    // Unpack input flat bus -> 3D array
    // ---------------------------------------------------------
    always_comb begin
        for (c_in = 0; c_in < CH; c_in = c_in + 1)
            for (r_in = 0; r_in < IN_ROWS; r_in = r_in + 1)
                for (x_in = 0; x_in < IN_COLS; x_in = x_in + 1) begin

                    idx_in = c_in*IN_ROWS*IN_COLS
                           + r_in*IN_COLS
                           + x_in;

                    data_in[c_in][r_in][x_in] =
                        pool_in_flat[idx_in*WIDTH +: WIDTH];
                end
    end

    // ---------------------------------------------------------
    // Generic MaxPool module
    // ---------------------------------------------------------
    maxpool_tensor #(
        .DATA_W   (WIDTH),
        .CH       (CH),
        .IN_ROWS  (IN_ROWS),
        .IN_COLS   (IN_COLS),
        .OUT_ROWS (OUT_ROWS),
        .OUT_COLS (OUT_COLS)
    ) u_maxpool_tensor (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .data_in  (data_in),
        .data_out (data_out),
        .done     (done)
    );

    // ---------------------------------------------------------
    // Pack output 3D array -> flat bus
    // ---------------------------------------------------------
    always_comb begin
        for (c_out = 0; c_out < CH; c_out = c_out + 1)
            for (r_out = 0; r_out < OUT_ROWS; r_out = r_out + 1)
                for (x_out = 0; x_out < OUT_COLS; x_out = x_out + 1) begin

                    idx_out = c_out*OUT_ROWS*OUT_COLS
                            + r_out*OUT_COLS
                            + x_out;

                    pool_out_flat[idx_out*WIDTH +: WIDTH] =
                        data_out[c_out][r_out][x_out];
                end
    end

endmodule