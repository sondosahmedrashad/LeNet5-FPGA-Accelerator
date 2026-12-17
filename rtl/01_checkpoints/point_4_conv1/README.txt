
LeNet-5 Python Reference

Input size : 32 x 32 x 1

Architecture:
Conv1 (1->6, 5x5)
ReLU
MaxPool 2x2
Conv2 (6->16, 5x5)
ReLU
MaxPool 2x2
Flatten
FC1 (400->120)
ReLU
FC2 (120->84)
ReLU
FC3 (84->10)

Fixed-point format:
Signed INT16
Q8.8
Scale = 256

Observed global activation range:
-21.58 to +21.06

Weight range:
-0.586 to +0.401
