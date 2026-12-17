# LeNet-5 FPGA Accelerator

**Fixed-point CNN inference with a reusable 4×4 output-stationary systolic array**

Research internship: Machine Learning — Digital Design Perspective, Zewail City of Science, Technology and Innovation. The project develops a SystemVerilog hardware implementation of LeNet-5 for MNIST digit classification, beginning with a PyTorch reference and culminating in a memory-based accelerator that reuses a single 16-PE array.

## Project highlights

- Signed 16-bit Q8.8 inputs, weights and activations; 32-bit MAC accumulation.
- Tiled convolution and fully connected layers using a 4×4 output-stationary systolic array.
- Progressive verification from processing elements to full inference.
- Internal ROMs, streamed weights, BRAM activation buffers, sequential pooling and resource optimization.
- Standalone board-style interface and an alternative AXI4-Lite processor interface.

## Architecture

```mermaid
flowchart LR
  I["32×32 image"] --> C1["Conv1 · 6×28×28"]
  C1 --> P1["ReLU + MaxPool · 6×14×14"]
  P1 --> C2["Conv2 · 16×10×10"]
  C2 --> P2["ReLU + MaxPool · 16×5×5"]
  P2 --> F["Flatten · 400"]
  F --> F1["FC1 + ReLU · 120"]
  F1 --> F2["FC2 + ReLU · 84"]
  F2 --> F3["FC3 · 10"]
  F3 --> A["Argmax"]
```

The baseline instantiates a dedicated array for each of the five MAC layers. The final architecture multiplexes those layers onto one array.

```mermaid
flowchart LR
  HOST["Image / host interface"] --> ACT["Activation BRAM"]
  ROM["Weight and bias ROMs"] --> SA["4×4 systolic array · 16 PEs"]
  ACT --> SA
  SEQ["Layer sequencer / stream controller"] --> ACT
  SEQ --> SA
  SA --> POST["Requantize / ReLU / pool"]
  POST --> ACT
  POST --> OUT["Logits / predicted class"]
```

## Reported results

These are historical results documented in the [technical report](docs/Research.pdf), not new simulation or physical-board measurements.

| Evaluation | Result |
| --- | --- |
| Baseline RTL, ten-image classification | 10/10 correct |
| Extended RTL classification, separate updated reference model | 99/100 correct |
| Original RTL versus bit-accurate model | All 13 internal tensors matched for 10 images (reported dated regression) |
| Quartus synthesis, Cyclone V | 1,224,211 → 193,102 combinational ALUTs (84.2% reduction; synthesis estimates) |
| Final shared-array architecture | 16 PEs instead of 80 |
| Vivado Artix-7 post-route utilization | 1,395 LUTs, 2,069 FFs, 48 RAMB36, 16 DSP48E1 |
| Timing target | 100 MHz, WNS +1.183 ns |
| Core inference | 66,003 cycles; derived 0.660 ms and ~1,515 images/s at 100 MHz |
| Vectorless on-chip power estimate | 0.242 W |

The extended 100-image data and ten-image reference use different learned parameters. Neither the full MNIST RTL accuracy nor physical ZedBoard measurements have been established. See the report for the experiment scopes and qualifications.

## Repository layout

| Directory | Contents |
| --- | --- |
| [software/](software/) | PyTorch notebook, Q8.8 exports, checkpoints and separate 10-/100-image references |
| [rtl/01_checkpoints/](rtl/01_checkpoints/) | Points 1–8: PE, array, convolution, activation, pooling and dense checkpoints |
| [rtl/02_baseline/](rtl/02_baseline/) | Integrated baseline design and original 10-/100-image testbenches |
| [rtl/03_quartus_optimized/](rtl/03_quartus_optimized/) | Point 10a: ROM-based synthesis optimization, Quartus project settings and supplied HEX files |
| [rtl/04_shared_array/](rtl/04_shared_array/) | Points 10b/10c: final accelerator, memory initialization and Vivado constraints |
| [docs/](docs/) | Technical reports, instructions, source inventory and reproducibility notes |
| [scripts/](scripts/) | Static package verification script |

## Getting started

1. Clone or download the repository and extract it.
2. Open [software/LeNet5_PyTorch.ipynb](software/LeNet5_PyTorch.ipynb) to inspect training, quantization and data export. Install notebook dependencies with `pip install -r requirements.txt` if rerunning.
3. Use the stage-specific instructions for [baseline simulation](rtl/02_baseline/README.md), [Quartus synthesis](rtl/03_quartus_optimized/README.md) or [Vivado implementation](rtl/04_shared_array/README.md).
4. Run `python scripts/check_package.py` to check packaged reference data and ROM sizes (no EDA simulator needed).

Each stage is a different design snapshot; do not compile all SystemVerilog files in the repository together.

## Documentation

- [Comprehensive technical report](docs/Research.pdf)
- [Internship final report](docs/Internship_Final_Report.pdf)
- [Reproducibility and missing assets](docs/Reproducibility.md)
- [Source inventory](docs/source_inventory.csv)
- [Related work](docs/References.md)

## Team

Sondos Ahmed · Omar Ashraf · Maher Hashem · Mai Ahmed · Malak Emad

**Supervisor:** Dr. Rania Osama Hassan.

Original team-authored source code is retained. No open-source license has been assigned; confirm the team's and supervisor's publication permissions before distributing the repository.
