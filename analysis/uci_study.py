"""Real-EMG evaluation on the UCI 'EMG Data for Gestures' dataset (Myo armband, 36 subjects).

Processing chain = the paper's hardware chain:
  int8 Myo samples -> exact 16-bit scaling (x 256) -> non-overlapping N-sample windows
  -> MAV/RMS/WL/ZC with the integer arithmetic that matched the Verilog modules bit for bit
  -> 32-element feature vector -> classifiers.
argv: pylib, scratch(dir with clf_lib), dataset root, out json
"""
import sys, os, glob, json, time
sys.path[:0] = [sys.argv[1], sys.argv[2]]
import numpy as np
from clf_lib import Template, LDA, KNN, Softmax, flat

ROOT, OUTP = sys.argv[3], sys.argv[4]
MODE = sys.argv[5] if len(sys.argv) > 5 else "dedup"
CLASSES = [1, 2, 3, 4, 5, 6]          # rest, fist, wrist flexion, wrist extension, radial dev., ulnar dev.
NAMES = ["Rest", "Fist", "Flexion", "Extension", "Radial dev.", "Ulnar dev."]
CLFS = [Template, LDA, KNN, Softmax]


def features(q):  # windows x N x 8 -> windows x 8 x 4 (identical to the HDL reference)
    sh = int(np.log2(q.shape[1]))
    mav = np.abs(q).sum(1) >> sh
    rms = np.floor(np.sqrt((q * q).sum(1) >> sh))
    wl = np.abs(np.diff(q, axis=1)).sum(1)
    zc = ((q[:, :-1] < 0) != (q[:, 1:] < 0)).sum(1)
    return np.stack([mav, rms, wl, zc], -1).astype(float)


def load_session(path):
    rows = [r.split() for r in open(path).read().splitlines()[1:]]
    bad = sum(len(r) != 10 for r in rows)
    if bad: print("skipped", bad, "malformed row(s) in", os.path.basename(path), flush=True)
    a = np.array([r for r in rows if len(r) == 10], dtype=float)
    t, x, c = a[:, 0], np.round(a[:, 1:9] / 1e-5).astype(np.int64), a[:, 9].astype(int)
    if MODE == "grid":   # 200 Hz time grid: last logged row at or before each 5 ms tick
        g = np.arange(t[0], t[-1], 5.0); keep = np.searchsorted(t, g, side="right") - 1
    else:                # drop sample-and-hold repeats
        keep = np.flatnonzero(np.r_[True, np.any(np.diff(x, axis=0) != 0, axis=1)])
    stats = {"rows": len(a), "kept": int(len(keep)), "duration_ms": float(t[-1] - t[0])}
    return x[keep] * 256, c[keep], stats                          # exact int8 -> int16 scaling


def windows(q, c, N):
    Xs, ys = [], []
    edges = np.flatnonzero(np.r_[True, c[1:] != c[:-1], True])
    for s, e in zip(edges[:-1], edges[1:]):
        k = c[s]
        if k not in CLASSES: continue
        nw = (e - s) // N
        if nw == 0: continue
        seg = q[s:s + nw * N].reshape(nw, N, 8)
        Xs.append(features(seg)); ys.append(np.full(nw, CLASSES.index(k)))
    return (np.concatenate(Xs), np.concatenate(ys)) if Xs else (np.zeros((0, 8, 4)), np.zeros(0, int))


subs = sorted(d for d in os.listdir(ROOT) if os.path.isdir(os.path.join(ROOT, d)))
data, rate = {}, []
for s in subs:
    fs = sorted(glob.glob(os.path.join(ROOT, s, "*raw_data*.txt")))
    if len(fs) < 2: continue
    data[s] = [load_session(f) for f in fs[:2]]
    for _, _, st in data[s]: rate.append(st["kept"] / st["duration_ms"] * 1000)
OUT = {"subjects": len(data), "effective_rate_hz": [float(np.mean(rate)), float(np.std(rate))]}
print("subjects", len(data), "effective rate", OUT["effective_rate_hz"], flush=True)

t0 = time.time()
OUT["within"] = {}; OUT["cm"] = {}; OUT["counts"] = {}
for N in (16, 32, 64):
    acc = {C.name: [] for C in CLFS}; cm = {C.name: np.zeros((6, 6)) for C in CLFS}; cnt = []
    for s, sess in data.items():
        W = [windows(q, c, N) for q, c, _ in sess]
        cnt.append(len(W[0][1]) + len(W[1][1]))
        for tr, te in ((0, 1), (1, 0)):            # train on one session, test on the other
            Xtr, ytr = W[tr]; Xte, yte = W[te]
            if len(np.unique(ytr)) < 6: continue
            for C in CLFS:
                p = C().fit(flat(Xtr), ytr).predict(flat(Xte))
                acc[C.name].append((p == yte).mean()); np.add.at(cm[C.name], (yte, p), 1)
    OUT["within"][N] = {k: [float(np.mean(v)), float(np.std(v)), len(v)] for k, v in acc.items()}
    OUT["cm"][N] = {k: v.tolist() for k, v in cm.items()}
    OUT["counts"][N] = [int(np.sum(cnt)), float(np.mean(cnt))]
    print("within N", N, {k: round(v[0], 3) for k, v in OUT["within"][N].items()}, round(time.time() - t0), flush=True)

# feature ablation, N = 32, within-subject inter-session
sets = {"MAV": (0,), "RMS": (1,), "WL": (2,), "ZC": (3,), "MAV+WL": (0, 2), "MAV+RMS+WL": (0, 1, 2), "All four": (0, 1, 2, 3)}
OUT["ablation"] = {}
for nm, fsel in sets.items():
    acc = {"Template (proposed)": [], "LDA": []}
    for s, sess in data.items():
        W = [windows(q, c, 32) for q, c, _ in sess]
        for tr, te in ((0, 1), (1, 0)):
            if len(np.unique(W[tr][1])) < 6: continue
            for C in (Template, LDA):
                p = C().fit(flat(W[tr][0], fsel), W[tr][1]).predict(flat(W[te][0], fsel))
                acc[C.name].append((p == W[te][1]).mean())
    OUT["ablation"][nm] = {k: [float(np.mean(v)), float(np.std(v))] for k, v in acc.items()}
print("ablation", {k: {kk: round(vv[0], 3) for kk, vv in v.items()} for k, v in OUT["ablation"].items()}, flush=True)

# cross-subject: leave one subject out, N = 32 (k-NN skipped: training set too large to be relevant for hardware)
acc = {C.name: [] for C in (Template, LDA, Softmax)}
Wall = {s: [windows(q, c, 32) for q, c, _ in sess] for s, sess in data.items()}
for s in data:
    Xtr = np.concatenate([w[0] for o, ws in Wall.items() if o != s for w in ws])
    ytr = np.concatenate([w[1] for o, ws in Wall.items() if o != s for w in ws])
    Xte = np.concatenate([w[0] for w in Wall[s]]); yte = np.concatenate([w[1] for w in Wall[s]])
    for C in (Template, LDA, Softmax):
        acc[C.name].append((C().fit(flat(Xtr), ytr).predict(flat(Xte)) == yte).mean())
OUT["loso"] = {k: [float(np.mean(v)), float(np.std(v))] for k, v in acc.items()}
print("loso", OUT["loso"], round(time.time() - t0), flush=True)

json.dump(OUT, open(OUTP, "w"), indent=1)
print("done")
