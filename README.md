# Code and results for "Accuracy–Resource Trade-offs of Time-Domain EMG Features on an FPGA for Gesture Recognition"

No EMG data are included. Download the datasets from their sources:
- EMG Data for Gestures, UCI Machine Learning Repository, https://doi.org/10.24432/C5ZP5C
- NinaPro DB5, Zenodo, https://doi.org/10.5281/zenodo.1000116 (CC BY-ND 4.0; files s1.zip–s10.zip)

## Contents
| Folder | What it is |
|---|---|
| `rtl/original` | Original Verilog feature modules (MAV, WL, ZC, RMS with multiplying square root) |
| `rtl/pipelined` | Pipelined square root (design C) and its equivalence test bench |
| `rtl/design_d` | Final parallel design: registered inputs and product (`rms_d.v`, `emg_fpga_top_d.v`), equivalence test, timing wrapper |
| `rtl/feature_sets` | Top level with each feature selectable, dead-band ZC module, cost script |
| `rtl/timeshared` | Time-shared eight-channel design (`ts_feat.v`), test bench, SSC module, synthesis scripts |
| `rtl/verification` | Test benches and scripts that compare RTL output with the integer model |
| `scripts_synthesis` | Yosys / nextpnr scripts for timing runs (several seeds) and channel scaling |
| `analysis` | Python: integer feature model, classifiers, analyses of both datasets, MAT-file reader |
| `results` | Synthesis summaries and accuracy results (JSON) used for the tables and figures |
| `protocol` | Analysis protocol for NinaPro DB5, written before the dataset was obtained |

## Requirements
- OSS CAD Suite (Yosys 0.70+360, nextpnr-ecp5 0.11.1-88, Icarus Verilog), used under Ubuntu 26.04 (WSL, ARM64).
- Python 3 with NumPy (and Matplotlib for figures). No other Python packages are needed.

## Running
Scripts take paths as command-line arguments (see the docstring at the top of each file). Typical order:
1. Synthesis and timing: `scripts_synthesis/run_timing_all.sh`, `run_timing_95.sh`; feature costs: `rtl/feature_sets/run_cost.sh`; time-shared: `rtl/timeshared/run_ts.sh`.
2. First dataset: `analysis/uci_study.py`, `subset_study.py`, `reg_sensitivity.py`.
3. NinaPro DB5: `analysis/confirm_db5.py` (pre-specified), `db5_secondary.py`, `db5_standard.py` (one subject per call; combine with `db5_standard_summary.py`).

Some scripts were written for the author's folder layout and may need path changes.

## Licence
MIT License, see `LICENSE`. The EMG datasets are not included and keep their own licences.
