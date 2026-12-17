# LeNet-5 CNN Accelerator on FPGA — Handover

Internship project at Zewail City, "Machine Learning: Digital Design Perspective" (supervisor: Dr. Rania Osama Hassan).
LeNet-5 (MNIST digits) runs on a 4×4 output-stationary systolic array of 16-bit Q8.8 processing elements.
The project went from a PyTorch model, to SystemVerilog RTL verified step by step (Points 1–9), to an
FPGA-optimized RTL synthesized and placed-and-routed in Vivado (Point 10).

**Start with the report:** `1_Final_Report/LeNet5_FPGA_Internship_Final_Report.pdf` (the `.docx` is the editable copy).

## Contents

| Folder | What it is |
|---|---|
| `1_Final_Report/` | Final report of the whole internship (PDF + Word) |
| `2_Original_RTL/` | Original RTL of Points 1–9, exactly as the team delivered it (`SV_files/`: 19 design files + 8 testbenches). The verified reference design; simulation-only, far too large for an FPGA. Its README explains how to simulate it |
| `3_FPGA_Optimized_RTL/` | FPGA version, the "Zynq edition": `rtl/` (8 SystemVerilog files), `mem/` (ROM contents) and `constraints/` (Vivado constraints), described below |
| `4_Reference_Model/` | PyTorch notebook (training, Q8.8 quantization, export) and its exported data: `weights/`, `test_inputs/` (10 MNIST images), `golden_outputs/` (every layer for image 0) |

Tools used: QuestaSim 2021.1, Vivado 2018.2, Python 3 with PyTorch and torchvision (notebook).

## Where the project stands

**Done**

| Step | Result |
|---|---|
| PyTorch model | 98.33 % (FP32) / 98.35 % (Q8.8 weights) on the MNIST test set |
| Original RTL, Points 1–9 (QuestaSim 2021.1) | `lenet5_top` classifies the 10 test images correctly and equals a bit-accurate fixed-point model on all 13 layers |
| Point 10a, Quartus on Cyclone V (a teammate) | synthesis only: 1.22 M ALUTs for the original RTL, 193 K for the teammate's optimized version (report Section 6) |
| Point 10b, FPGA-optimized RTL | bit-exact with the original on 13 layers × 10 images; 66,003 clock cycles per image (0.66 ms at 100 MHz); board top and AXI4-Lite wrapper pass in simulation |
| Point 10c, Vivado 2018.2 synthesis + place-and-route | Artix-7 xc7a100tcsg324-1: 1,395 LUT, 2,069 FF, 48 RAMB36, 16 DSP48E1; 100 MHz met (WNS +1.183 ns, about 113 MHz max); 0.242 W. On a Zynq-7020 this is about 2.6 % of the LUTs and 34 % of the block RAM |

**Still to do (next steps)**

1. **Place-and-route on a real Zynq part.** The Vivado 2018.2 installation used here has no Zynq-7000 device files
   (only Artix/Kintex/Spartan/Virtex-7), so the flow ran on an Artix-7, which has the same 7-series logic as the Zynq-7000 PL.
   With a Vivado that includes Zynq-7000 (for example, the free Vivado ML Standard edition), build the optimized RTL for
   `xc7z020clg484-1` (ZedBoard), and optionally for `xc7z010clg400-1`, as described below. Then add the results to
   Section 8 of the report.
2. **Test on a ZedBoard:** program the bitstream, pick an image with the switches and read the digit on the LEDs (see below).
3. **Processor-driven system:** connect `lenet5_axi_lite.sv` to the Zynq processing system (block design + bare-metal
   driver) and run the full MNIST test set; the notebook can export more test images in the same format.
4. **Optimizations** from report Section 10:
   - a synchronous reset in the PE, so Vivado can pack the accumulator into the DSP48E1 (higher Fmax);
   - a narrower accumulator (about 22 bits instead of 32);
   - more parallelism (8×8 array, several arrays) to cut the 66,003-cycle latency.

## FPGA-optimized RTL (`3_FPGA_Optimized_RTL`)

The arithmetic is the same as in the original RTL, and every layer output is bit-identical to it. What changed is where
the data lives: weights and biases are in ROM, feature maps are in block RAM, and one 4×4 array is shared by Conv1,
Conv2, FC1, FC2 and FC3.

**`rtl/`**

| File | Role |
|---|---|
| `lenet5_pkg.sv` | constants and memory map (RAM/ROM base address of every layer) |
| `lenet5_memories.sv` | block-RAM / ROM templates `ram_dp` and `rom_sync` (2-cycle read) |
| `pe_os.sv`, `systolic_4x4.sv` | PE and 4×4 array of Points 1–2, unchanged |
| `systolic_stream_ctrl.sv` | feeds the array from block RAM: bias load, then K activation/weight pairs with the row/column skew |
| `lenet5_accel_core.sv` | the accelerator: layer sequencer, requantize + ReLU store pipeline, MaxPool, argmax |
| `lenet5_zynq_top.sv` | stand-alone ZedBoard top level: test-image ROM, switches, buttons, LEDs |
| `lenet5_axi_lite.sv` | AXI4-Lite slave around the core for the Zynq processor (register map: report Appendix B) |

**`mem/` and `constraints/`**

| File | Content |
|---|---|
| `mem/weight_rom.mem`, `mem/bias_rom.mem` | contents of the weight and bias ROMs: 64-bit words, each holding the 4 values that feed one tile (format: report Section 7.3 and Appendix A) |
| `mem/test_images.mem` | the 10 test images (Q8.8) held in the board top's image ROM |
| `constraints/lenet5_timing.xdc` | 100 MHz clock on `GCLK`; buttons, switches and LEDs are excluded from timing |
| `constraints/zedboard_pins.xdc` | ZedBoard pins (xc7z020clg484-1). Buttons and switches use LVCMOS18, which assumes the VADJ jumper (J18) is set to 1.8 V |

**Building it in Vivado:**
- Create a project and add the first seven files of `rtl/`, the three files of `mem/` and `constraints/lenet5_timing.xdc`
  (plus `constraints/zedboard_pins.xdc` for the ZedBoard). Set `lenet5_zynq_top` as the top level, then run synthesis
  and implementation (report Section 8.2).
- The `.mem` files only need to be in the project: the ROMs load them with `$readmemh` by file name (parameters
  `WROM_FILE`, `BROM_FILE` and `IMG_FILE`). If the weights change, rebuild them from `4_Reference_Model` in the same format.

**On the ZedBoard:**
- **Inputs:** SW3..SW0 select image 0–9, BTNC starts, BTND resets.
- **Outputs:** LD3..LD0 show the predicted digit in binary; LD4 = result valid, LD5 = busy, LD6 = prediction equals the
  stored label, LD7 = heartbeat.
