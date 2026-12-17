LeNet-5 100-Image Regression Package

Input:
32 x 32 x 1

Architecture:
Conv1 (1 -> 6, 5x5)
ReLU1
MaxPool1 (2x2, stride 2)
Conv2 (6 -> 16, 5x5)
ReLU2
MaxPool2 (2x2, stride 2)
Flatten
FC1 (400 -> 120)
ReLU
FC2 (120 -> 84)
ReLU
FC3 (84 -> 10)

Fixed-point format:
Signed INT16
Q8.8
Scale = 256

FC1/FC2/FC3 golden outputs are computed with bit-accurate fixed-point
arithmetic (fixed_point_fc), matching the RTL's rounding exactly -- not
derived from the floating-point model.

Number of test images:
100

Test images:
MNIST test dataset, indices 0-99

Folder structure:

test_inputs/
    Contains the 100 input images.

weights/
    Contains quantized weights and biases.

golden_outputs/
    Contains expected intermediate outputs for every image.

100_image_summary.csv
    Contains true labels, predicted labels, and correctness.

Each golden output is stored in Q8.8 signed INT16 format.
