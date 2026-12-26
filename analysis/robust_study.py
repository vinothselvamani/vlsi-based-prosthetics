"""Classifier and robustness study for the FPGA EMG paper.

Part A uses the Verilog feature dataset (six_gesture_fpga_features.csv).
Part B uses a parametric band-limited sEMG model with the same six-gesture
channel-activation pattern; features are computed with the integer arithmetic
that matched the Verilog modules bit for bit (verify_fpga.py).
Writes JSON results to argv[4].
"""
import sys, json, time
sys.path[:0] = [sys.argv[1], sys.argv[2]]
import numpy as np
from clf_lib import *

FS = 1000
OUT = {}

# ---------------- Part A: Verilog feature dataset ----------------
X, y = load(sys.argv[3]); F = flat(X)
rng = np.random.default_rng(1)
A = {}
for C in CLFS:
    accs = []
    for rep in range(10):
        for f in folds(y, 10, rng):
            tr = np.setdiff1d(np.arange(len(y)), f)
            accs.append((C().fit(F[tr], y[tr]).predict(F[f]) == y[f]).mean())
    A[C.name] = [float(np.mean(accs)), float(np.std(accs))]
OUT["A_cv"] = A
# Fisher score per feature type (between-class / within-class variance), averaged over channels
fis = {}
for j, nm in enumerate(FEATS):
    v = X[:, :, j]
    mu = np.stack([v[y == k].mean(0) for k in range(6)])
    wv = np.stack([v[y == k].var(0) for k in range(6)]).mean(0)
    fis[nm] = float(np.mean(mu.var(0) / np.maximum(wv, 1e-9)))
OUT["A_fisher"] = fis
print("A", A, fis)

# ---------------- Part B: parametric sEMG model ----------------
def semg_shape(n):
    f = np.fft.rfftfreq(n, 1 / FS)
    fl, fh = 60.0, 120.0                     # Shwedyk-type sEMG spectrum, peak near 80-100 Hz
    P = (fh ** 4 * f ** 2) / ((f ** 2 + fl ** 2) * (f ** 2 + fh ** 2) ** 2)
    return np.sqrt(P)

def colored(n, rng, chans=8):
    W = np.fft.rfft(rng.standard_normal((chans, n)), axis=1) * semg_shape(n)
    x = np.fft.irfft(W, n, axis=1); return x / x.std(1, keepdims=True)

LEVEL = {"main": 1.0, "second": 0.88, "inactive": 0.168, "rest": 0.115}  # ratios from the Verilog dataset RMS
FULL = 0.2                                                               # active-channel RMS = 0.2 of full scale

def activation(k):
    a = np.full(8, LEVEL["rest"] if k == 0 else LEVEL["inactive"])
    if k > 0: a[k - 1] = LEVEL["main"]; a[k] = LEVEL["second"]
    return a

def mix(a, alpha):  # electrode shift / crosstalk between neighbouring channels
    if alpha == 0: return a
    M = np.eye(8) * (1 - alpha)
    for c in range(8):
        nb = [d for d in (c - 1, c + 1) if 0 <= d < 8]
        for d in nb: M[c, d] = alpha / len(nb)
    return M

def session(rng, N=16, per=120, snr=30, gain=(1, 1), alpha=0.0, dead=None):
    """Return integer features (windows x 8 x 4) and labels for one recording session."""
    Xs, ys = [], []
    for k in range(6):
        n = N * per
        s = colored(n, rng)                                            # unit-variance sEMG per channel
        env = np.exp(rng.normal(0, 0.1, (8, per))).repeat(N, 1)          # natural window-to-window variation
        g = rng.uniform(*gain, per).repeat(N)                          # contraction-intensity variation
        a = activation(k)
        x = (a[:, None] * env * g[None]) * s
        if alpha: x = mix(None, alpha) @ x
        noise_rms = FULL * 10 ** (-snr / 20)                           # SNR defined against the nominal active channel
        x = x * FULL + rng.normal(0, noise_rms, x.shape)
        if dead is not None: x[dead] = rng.normal(0, noise_rms, n)     # electrode lift-off: noise only
        q = np.clip(np.round(32767 * x), -32768, 32767).astype(np.int64).T.reshape(per, N, 8)
        Xs.append(features(q)); ys.append(np.full(per, k))
    return np.concatenate(Xs), np.concatenate(ys)

def features(q):  # q: windows x N x channels, integer arithmetic identical to the HDL reference
    N = q.shape[1]; sh = int(np.log2(N))
    mav = np.abs(q).sum(1) >> sh
    rms = np.floor(np.sqrt((q * q).sum(1) >> sh))
    wl = np.abs(np.diff(q, axis=1)).sum(1)
    zc = ((q[:, :-1] < 0) != (q[:, 1:] < 0)).sum(1)
    return np.stack([mav, rms, wl, zc], -1).astype(float)

def evaluate(train_kw, test_kw, seeds=10, clfs=CLFS, feats=(0, 1, 2, 3), N=16):
    res = {C.name: [] for C in clfs}; cms = {C.name: np.zeros((6, 6)) for C in clfs}
    for sd in range(seeds):
        r = np.random.default_rng(1000 + sd)
        Xtr, ytr = session(r, N=N, **train_kw); Xte, yte = session(r, N=N, **test_kw)
        Ftr, Fte = flat(Xtr, feats), flat(Xte, feats)
        for C in clfs:
            p = C().fit(Ftr, ytr).predict(Fte); res[C.name].append((p == yte).mean())
            np.add.at(cms[C.name], (yte, p), 1)
    return {k: [float(np.mean(v)), float(np.std(v))] for k, v in res.items()}, {k: v.tolist() for k, v in cms.items()}

t0 = time.time()
# B1: SNR sweep (train and test sessions at the same SNR, independent recordings)
OUT["B_snr"] = {}
for snr in [30, 20, 15, 10, 5, 0, -5]:
    r, cm = evaluate(dict(snr=snr), dict(snr=snr))
    OUT["B_snr"][snr] = r
    if snr == 0: OUT["B_cm_0dB"] = cm
    print("snr", snr, {k: round(v[0], 3) for k, v in r.items()}, round(time.time() - t0))

# B2: feature-set ablation at 0 dB with template and LDA
sets = {"MAV": (0,), "RMS": (1,), "WL": (2,), "ZC": (3,), "MAV+WL": (0, 2), "MAV+RMS+WL": (0, 1, 2), "All four": (0, 1, 2, 3)}
OUT["B_ablation"] = {nm: evaluate(dict(snr=0), dict(snr=0), clfs=[Template, LDA], feats=fs)[0] for nm, fs in sets.items()}
print("ablation", OUT["B_ablation"])

# B3: window length (latency trade-off) at 0 dB and -5 dB
OUT["B_window"] = {}
for N in [16, 32, 64]:
    OUT["B_window"][N] = {snr: evaluate(dict(snr=snr), dict(snr=snr), clfs=[Template, LDA], N=N)[0] for snr in (0, -5)}
print("window", OUT["B_window"])

# B4: train at nominal intensity, test with intensity variation
OUT["B_gain"] = {}
for gv in [0.0, 0.1, 0.2, 0.3, 0.4, 0.5]:
    OUT["B_gain"][gv] = evaluate(dict(snr=20), dict(snr=20, gain=(1 - gv, 1 + gv)))[0]
print("gain", OUT["B_gain"])

# B5: train without crosstalk, test with electrode-shift crosstalk
OUT["B_shift"] = {}
for al in [0.0, 0.1, 0.2, 0.3, 0.4, 0.5]:
    OUT["B_shift"][al] = evaluate(dict(snr=20), dict(snr=20, alpha=al))[0]
print("shift", OUT["B_shift"])

# B6: single-channel electrode lift-off at test time
OUT["B_dead"] = {}
for ch in range(8):
    OUT["B_dead"][ch + 1] = evaluate(dict(snr=20), dict(snr=20, dead=ch), clfs=[Template, LDA])[0]
print("dead", OUT["B_dead"])

json.dump(OUT, open(sys.argv[4], "w"), indent=1)
print("done", round(time.time() - t0), "s")
