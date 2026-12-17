module pe_os #(
    parameter int DATA_W = 16,
    parameter int ACC_W  = 32
) (
    input  logic                         clk,
    input  logic                         rst_n,

    // Systolic data inputs
    input  logic signed [DATA_W-1:0]     a_in,
    input  logic signed [DATA_W-1:0]     b_in,
    input  logic                         a_valid_in,
    input  logic                         b_valid_in,

    // Accumulator control
    input  logic                         acc_clear,
    input  logic                         acc_load,
    input  logic signed [ACC_W-1:0]      acc_init,

    // Forwarded systolic data
    output logic signed [DATA_W-1:0]     a_out,
    output logic signed [DATA_W-1:0]     b_out,
    output logic                         a_valid_out,
    output logic                         b_valid_out,

    // Local output-stationary partial sum
    output logic signed [ACC_W-1:0]      acc_out
);

    localparam int PROD_W = 2 * DATA_W;

    logic signed [PROD_W-1:0] product;
    logic signed [ACC_W-1:0]  product_ext;
    logic                     mac_en;

    assign product     = $signed(a_in) * $signed(b_in);
    assign product_ext = {{(ACC_W-PROD_W){product[PROD_W-1]}}, product};
    assign mac_en      = a_valid_in && b_valid_in;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            a_out       <= '0;
            b_out       <= '0;
            a_valid_out <= 1'b0;
            b_valid_out <= 1'b0;
            acc_out     <= '0;
        end else begin
            // Forward activations horizontally and weights vertically.
            a_out       <= a_in;
            b_out       <= b_in;
            a_valid_out <= a_valid_in;
            b_valid_out <= b_valid_in;

            // Controller should assert acc_load/acc_clear outside a MAC cycle.
            if (acc_load)
                acc_out <= acc_init;
            else if (acc_clear)
                acc_out <= '0;
            else if (mac_en)
                acc_out <= acc_out + product_ext;
        end
    end

endmodule
