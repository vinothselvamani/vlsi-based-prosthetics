# Pre-specified protocol for the confirmatory dataset

Written 25 Nov 2026, before any second dataset was downloaded or analysed.
Everything measured on the UCI dataset is exploratory; only this protocol is confirmatory.

## Question
Are RMS, WL and ZC worth their hardware cost over MAV alone for gesture recognition with per-user training?

## Hypotheses (softmax regression is primary; template and LDA are secondary)
- H1 (non-inferiority): MAV only is not worse than MAV+RMS+WL+ZC by more than 1.0 percentage point.
  Supported if the lower bound of the 95% CI of (MAV - all four) is above -1.0.
- H2 (equivalence of RMS and MAV): the 95% CI of (RMS - MAV) lies within +/-1.0 point.
- H3: ZC with the dead band (threshold 2048 in 16-bit units, fixed from the UCI data) gives a positive (all four with dead-band ZC) - (all four) difference; supported if the 95% CI is above 0.

Any result not meeting these rules is reported as not supported. No margin, threshold or feature set is changed afterwards.

### Amendment 1 (25 Nov 2026, still before download)
A sensitivity test on the UCI data showed that MAV versus all four depends on regularization (softmax L2 and LDA shrinkage): the deficit of all four shrank to about zero with strong settings. To avoid favouring either feature set, the primary analysis uses tuned classifiers: for each feature set and subject, the setting is chosen by leave-one-repetition-out within the training repetitions only (softmax L2 from 1e-4, 1e-3, 1e-2, 1e-1; LDA shrinkage from 0.001, 0.05, 0.2, 0.5; 400 iterations, lr 0.5). The untuned fixed settings are reported as a secondary analysis. H1 to H3 are unchanged and are evaluated with the tuned classifiers. The claim tested is no meaningful gain from extra features, not that they hurt.

## Data handling
- All subjects; no exclusion except files that cannot be read (listed in the paper).
- Native sampling rate as documented by the dataset. No resampling unless the documented rate differs from the file; then use the documented rate.
- Samples scaled to signed 16 bits by one fixed factor derived from the documented ADC range. No per-subject tuning.
- Raw signals with no extra filtering, because the hardware has none. If the recording is already filtered, say so.
- Rest windows are included as one class; if rest exceeds twice the median class size it is randomly subsampled (seed 0) to the median.
- Windows: non-overlapping; the number of samples is the power of two closest to 160 ms.
- Split: earlier repetitions for training and later repetitions for testing (at least two repetitions on each side). Direction reversed and averaged.

### Dataset-specific choices (fixed from the documentation only, before download)
- NinaPro DB5 (Pizzolato et al. 2017), Zenodo record 1000116, 10 intact subjects, documented rate 200 Hz, 6 repetitions, CC BY-ND 4.0.
- Primary: exercise A (basic finger movements) plus rest; EMG columns 1-8 (first armband); labels from restimulus and rerepetition.
- Window: 32 samples (160 ms). Train repetitions 1-3, test 4-6, and the reverse, averaged per subject.
- Scaling: if samples are integers within -128..127, multiply by 256. If not, the documented range is used; if none is documented, the maximum absolute value over all subjects maps to 32767 (one factor for all).
- A window is used only if its 32 samples share one label and one repetition.
- Secondary (exploratory): exercise B; all 16 channels; N = 16 for the hardware check.
- Verilog check: every N = 16 window of exercise A is run through the RTL and compared with the integer model.
- With 10 subjects the intervals will be wide; "not supported" may mean "not enough data", and will be described that way.

## Analysis
- Feature arithmetic: the integer model used in the paper. Classifiers and settings unchanged (LDA shrinkage 1e-3, softmax 400 iterations, lr 0.5, L2 1e-3, template nearest mean).
- Unit of analysis: subject. Effect: mean paired difference in accuracy. 95% CI: percentile bootstrap over subjects (10,000 resamples, seed 0).
- Multiplicity: the three hypotheses are tested once each with Holm correction on sign-flip p values where a test is used; CIs are reported uncorrected.
- Secondary: all 15 feature subsets, reported in full, labelled exploratory.
