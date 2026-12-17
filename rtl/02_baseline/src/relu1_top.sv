// =============================================================================
// FILE: relu1_top.sv
// PURPOSE: Applies relu1_pe to an ENTIRE Conv1 output tensor: 6 channels x
//          28 x 28 = 4704 values, all at once. This is the module your
//          testbench (and later, your full LeNet5 top-level) will actually
//          talk to -- it hides the fact that internally it's just 4704 tiny
//          ReLU units.
//
// WHY THE PORTS LOOK LIKE ONE GIANT BUS INSTEAD OF AN ARRAY:
//     You might expect a port like "output logic signed [15:0] data [4704]".
//     That is legal SystemVerilog, but different simulators (and even
//     different versions of the same tool) handle "array-of-values" ports
//     inconsistently -- some genuinely don't move the data through the
//     connection correctly. To guarantee this works everywhere, including
//     ModelSim, the ports here are declared as ONE big "packed" bit vector
//     (a single wide bus), and we convert to/from a normal array
//     immediately inside the module. This is a very common, very safe
//     pattern in real RTL for exactly this reason.
//
//     WIDTH*N bits total = 16*4704 = 75,264 bits wide. That sounds huge, but
//     it's just a name for "4704 numbers glued together" -- each 16-bit
//     chunk is one value, same as before.
// =============================================================================

module relu1_top #(
    parameter int WIDTH   = 16,
    parameter int CH      = 6,
    parameter int ROWS    = 28,
    parameter int COLS    = 28,
    parameter int N       = CH*ROWS*COLS   // = 4704
)(
    input  logic clk,                              // clock (used to latch outputs)
    input  logic rst_n,                             // active-low reset
    input  logic start,                             // pulse high for 1 cycle to begin
    input  logic [WIDTH*N-1:0] conv1_in_flat,        // full Conv1 tensor, packed into one bus
    output logic [WIDTH*N-1:0] relu1_out_flat,       // full ReLU1 tensor, packed into one bus
    output logic done                                // goes high once output is valid
);

    // -------------------------------------------------------------------
    // STEP A: "Unpack" the incoming bus into a normal array we can index
    // like conv1_in[0], conv1_in[1], ... conv1_in[4703]. This is just
    // slicing WIDTH bits at a time out of the big bus -- no computation.
    // -------------------------------------------------------------------
    logic signed [WIDTH-1:0] conv1_in   [0:N-1];
    logic signed [WIDTH-1:0] relu1_comb [0:N-1];  // combinational (instant) ReLU results
    logic signed [WIDTH-1:0] relu1_out  [0:N-1];  // registered (clocked) ReLU results

    genvar i;
    generate
        for (i = 0; i < N; i++) begin : unpack_loop
            // element i lives at bits [ (i+1)*WIDTH-1 : i*WIDTH ] of the bus
            assign conv1_in[i] = conv1_in_flat[(i+1)*WIDTH-1 -: WIDTH];
        end
    endgenerate

    // -------------------------------------------------------------------
    // STEP B: The actual hardware -- N=4704 SEPARATE copies of relu1_pe,
    // all wired up at once, all working in parallel. (Different from a
    // software for-loop, which runs one iteration at a time -- in
    // hardware, all 4704 exist simultaneously and compute at the same
    // time.)
    // -------------------------------------------------------------------
    generate
        for (i = 0; i < N; i++) begin : relu_array
            relu1_pe #(.WIDTH(WIDTH)) u_relu (
                .data_in  (conv1_in[i]),
                .data_out (relu1_comb[i])
            );
        end
    endgenerate

    // -------------------------------------------------------------------
    // STEP C: Simple one-cycle "register the output" behavior, matching
    // the style controllers in your project use elsewhere (Conv1
    // controller, systolic array): start -> one clock later -> done.
    // Since ReLU itself is instant combinational logic, we don't need
    // multiple cycles -- just one, to sample and flag "done".
    // -------------------------------------------------------------------
    integer k;  // loop variable, used only inside this always_ff

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            done <= 1'b0;
        end else if (start) begin
            for (k = 0; k < N; k = k + 1)
                relu1_out[k] <= relu1_comb[k];
            done <= 1'b1;
        end else begin
            done <= 1'b0;
        end
    end

    // -------------------------------------------------------------------
    // STEP D: "Pack" the registered array back into one big output bus,
    // the mirror image of STEP A.
    // -------------------------------------------------------------------
    generate
        for (i = 0; i < N; i++) begin : pack_loop
            assign relu1_out_flat[(i+1)*WIDTH-1 -: WIDTH] = relu1_out[i];
        end
    endgenerate

endmodule
