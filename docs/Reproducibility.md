# Reproducibility and packaging notes

This repository reorganizes the user-supplied project archives. Original design files have not been altered. It has been statically checked, not compiled or simulated in QuestaSim, Quartus or Vivado.

## Source selection

- The separate Python golden archive and the handover ten-image data match. Duplicate full copies were removed; the Point 4 checkpoint keeps its local fixtures to preserve its original self-contained layout.
- Both 100-image data sets are retained because the weights, golden outputs and model checkpoints differ. The integrated 100-image test uses the updated handover package.
- The two copies of the baseline design sources are identical; one is retained. Three revised 100-image testbenches are separated from the 10-image versions. Alternate unit test modules are preserved separately.
- The final handover's shared-array RTL, MEM files and XDC files are retained together. The Quartus source snapshot is retained independently.
- PowerPoint files, third-party paper PDFs, redundant report drafts, tool-generated work/cache/waveform files, backups and duplicate nested ZIP archives were omitted. Milestone packages were extracted. Literature is cited instead of republishing papers.
- The source inventory records the original path and SHA-256 of each copied file. Generated README files and verification script are new documentation.

## Missing or unresolved

1. Exact Quartus Conv1/Conv2 memory banks, bias ROM files and synthesis image HEX file are missing; archived absolute paths require adaptation.
2. The external fixed-point reference model and dedicated layer-comparison, final-core, board-interface and AXI testbenches mentioned in the reports are not in the supplied handover.
3. No original Vivado `.xpr` or Tcl project, raw post-route reports, hardware bitstream or physical-board test evidence is supplied.
4. Some unit/alternate testbenches use legacy paths or require generated inputs not included in their folder; they are preserved as historical checkpoints, not asserted runnable.
5. Historical result numbers are quoted from the supplied reports; the exact executable revision of the extended RTL run is not established. The two 100-image software CSVs show 99/100, not independently rerun RTL results.

The reports contain team names and university identifiers. Confirm publication permission and decide whether to redact identifiers before changing repository visibility to public.
