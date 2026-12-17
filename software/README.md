# Software reference

The notebook contains the PyTorch LeNet-5 training and Q8.8 export workflow. The three supplied reference packages must stay separate:

| Path (inside reference/) | Purpose |
| --- | --- |
| `10_images/` | Original 10-image weights, images, and golden outputs for one image. Use with the 10-image integrated testbench. |
| `100_images_earlier/` | Earlier 100-image package, including its own checkpoint and 100 per-image golden output directories. |
| `updated_LeNet5_100_Regression/` | Later 100-image handover package, including the matching checkpoint and 100 per-image golden output directories; used by the handover 100-image testbenches. |

The two 100-image packages contain identical input pixel values but different weights, checkpoints and golden outputs. The separate CSVs record historical *software* predictions. Do not substitute these for RTL test logs.

The `.pth` files are original PyTorch checkpoints; load only trusted checkpoints, and do not assume they are interchangeable. Notebook reruns may retrain and replace exports, so use a separate directory when experimenting.
