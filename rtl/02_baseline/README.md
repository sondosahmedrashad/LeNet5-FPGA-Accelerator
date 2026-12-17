# Original tensor-interface RTL (Points 1–9)

`src/` contains the common baseline design. The two integrated testbenches define the same module name, so compile and simulate them separately. The 10-image testbenches come from the standalone RTL folder; the 100-image testbenches are from the later handover.

## Integrated simulation (QuestaSim / ModelSim)

Start QuestaSim in the repository root. Run these lines in the Transcript **for the 10-image suite**:

```tcl
cd software/reference/10_images
vlib work
vlog -sv ../../../rtl/02_baseline/src/*.sv
vlog -sv ../../../rtl/02_baseline/testbenches/10_images/tb_lenet5_top.sv
vsim work.tb_lenet5_top
run -all
```

For the 100-image suite, start a fresh session in the repository root:

```tcl
cd software/reference
vlib work
vlog -sv ../../rtl/02_baseline/src/*.sv
vlog -sv ../../rtl/02_baseline/testbenches/100_images/tb_lenet5_top.sv
vsim work.tb_lenet5_top
run -all
```

The latter working directory is necessary because the original 100-image testbench loads the relative `updated_LeNet5_100_Regression/` paths. Use the updated reference, not the earlier 100-image model.

The commands above are an organizational guide; they have not been rerun with an EDA simulator here. The original unit testbenches and `unit_test_data/` are preserved for inspection. Some unit testbenches need path or fixture adjustments (e.g. Conv2, FLATTEN, ReLU/MaxPool), and alternate unit testbenches define overlapping module names. Do not compile all of them simultaneously.
