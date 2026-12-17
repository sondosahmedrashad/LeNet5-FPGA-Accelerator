# Points 10b/10c — Final shared-array architecture

One 4×4 array is reused across Conv1, Conv2 and FC1–FC3. Activation BRAMs, packed weight and bias ROMs, a layer sequencer and streamed operands replace the baseline wide tensor interfaces.

- `rtl/lenet5_pkg.sv`: constants and memory map.
- `rtl/lenet5_memories.sv`: dual-port RAM and synchronous ROM.
- `rtl/pe_os.sv`, `rtl/systolic_4x4.sv`: MAC array.
- `rtl/systolic_stream_ctrl.sv`: streamed, skewed operands.
- `rtl/lenet5_accel_core.sv`: layer FSM, pooling, requantization, ReLU and argmax.
- `rtl/lenet5_zynq_top.sv`: standalone switch/button/LED top.
- `rtl/lenet5_axi_lite.sv`: alternative AXI4-Lite interface.

## Vivado project setup

Create a project for the desired part. For the reported Artix-7 evaluation use `xc7a100tcsg324-1` and the timing-only constraint. Add the eight SystemVerilog sources (package first in compile order) and three `.mem` initialization files; select `lenet5_zynq_top` as top. Add `constraints/lenet5_timing.xdc` (100 MHz). For the ZedBoard part `xc7z020clg484-1` additionally use `constraints/zedboard_pins.xdc`. Do not use the ZedBoard pin mapping on the Artix-7 target. Confirm the board VADJ configuration against the supplied XDC *before* physical programming.

Run synthesis and implementation. The original Vivado project/build scripts and raw utilization/timing/power reports are not included, so these directions are not a claim that the historical build was reproduced.

The ROM files are supplied in `mem/` and load by filename. The ROM arrays contain 15,422 packed weight words, 60 packed bias words and 10,240 image words. The standalone top selects one of 10 stored input images using SW, starts via BTNC, resets via BTND and indicates the result/status on LD. See [the technical report](../../docs/Research.pdf) for AXI register offsets and documented results.

No final testbenches or bit-accurate comparison scripts were supplied within the handover archive; see [reproducibility notes](../../docs/Reproducibility.md).
