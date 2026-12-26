"""Exploratory sensitivity analysis on NinaPro DB5 with a standard pipeline (reviewer request; NOT pre-specified).
Windows 200 ms (40 samples) with 100 ms step; train repetitions 1,3,4,6, test 2,5 (as in Pizzolato et al. 2017);
features in floating point: MAV, RMS, WL, ZC, ZC(db), SSC (Hudgins); classifiers LDA (tuned shrinkage), softmax, MLP.
argv: pylib analysis_dir db5_raw out_json"""
import sys, os, glob, json
sys.path[:0] = [sys.argv[1], sys.argv[2]]
import numpy as np
from mat5 import loadmat
from clf_lib import Std
RAW, OUT = sys.argv[3], sys.argv[4]; DB = 2048.0; W, STEP = 40, 20
TR, TE = (1, 3, 4, 6), (2, 5)

def features(q):  # q: windows x W x 8 (16-bit scale, float)
    d = np.diff(q, axis=1)
    mav = np.abs(q).mean(1); rms = np.sqrt((q * q).mean(1)); wl = np.abs(d).sum(1)
    sc = (q[:, :-1] < 0) != (q[:, 1:] < 0); zc = sc.sum(1); zcdb = (sc & (np.abs(d) >= DB)).sum(1)
    a, b = d[:, :-1], d[:, 1:]  # slope sign change at n: (x[n]-x[n-1]) and (x[n+1]-x[n]) of opposite sign, both >= DB
    ssc = (((a > 0) & (b < 0)) | ((a < 0) & (b > 0))) & (np.abs(a) >= DB) & (np.abs(b) >= DB)
    return np.stack([mav, rms, wl, zc, zcdb, ssc.sum(1)], -1).astype(float)

def windows(emg, r, p):
    q = np.round(emg[:, :8]).astype(float) * 256
    e = np.flatnonzero(np.r_[True, (r[1:] != r[:-1]) | (p[1:] != p[:-1]), True]); X, y, rep = [], [], []
    for a, b in zip(e[:-1], e[1:]):
        if p[a] < 1 or b - a < W: continue
        st = np.arange(a, b - W + 1, STEP); X.append(np.stack([q[s:s + W] for s in st])); y += [r[a]] * len(st); rep += [p[a]] * len(st)
    return features(np.concatenate(X)), np.array(y), np.array(rep)

def balance(idx, y, rep, rng):  # rest subsampled to median movement-class size (same rule as the protocol)
    cnt = np.bincount(y[idx], minlength=13); med = int(np.median(cnt[1:][cnt[1:] > 0])); rest = idx[y[idx] == 0]
    if len(rest) > 2 * med: rest = rng.choice(rest, med, replace=False)
    return np.sort(np.concatenate([idx[y[idx] != 0], rest]))

def lda(Z, y, Zt, sh, K=13):
    mu = np.stack([Z[y == k].mean(0) for k in range(K)]); S = sum(np.cov(Z[y == k].T, bias=True) * (y == k).sum() for k in range(K)) / len(Z)
    S = np.atleast_2d(S); S = (1 - sh) * S + sh * np.trace(S) / len(S) * np.eye(len(S)); Wt = mu @ np.linalg.inv(S)
    return (Zt @ Wt.T - .5 * np.einsum("ij,ij->i", Wt, mu)).argmax(1)

def softmax(Z, y, Zt, K=13, ep=400, lr=.5, l2=1e-3):
    n, d = Z.shape; Wt = np.zeros((d, K)); b = np.zeros(K); Y = np.eye(K)[y]
    for _ in range(ep):
        P = Z @ Wt + b; P = np.exp(P - P.max(1, keepdims=True)); P /= P.sum(1, keepdims=True); G = (P - Y) / n; Wt -= lr * (Z.T @ G + l2 * Wt); b -= lr * G.sum(0)
    return (Zt @ Wt + b).argmax(1)

def mlp(Z, y, Zt, K=13, H=64, ep=600, lr=3e-3, l2=1e-4, seed=0):  # one hidden layer, ReLU, Adam, full batch, fixed settings
    rng = np.random.default_rng(seed); n, d = Z.shape; Y = np.eye(K)[y]
    P = {"W1": rng.normal(0, np.sqrt(2 / d), (d, H)), "b1": np.zeros(H), "W2": rng.normal(0, np.sqrt(1 / H), (H, K)), "b2": np.zeros(K)}
    M = {k: np.zeros_like(v) for k, v in P.items()}; V = {k: np.zeros_like(v) for k, v in P.items()}
    for t in range(1, ep + 1):
        A = Z @ P["W1"] + P["b1"]; Hh = np.maximum(A, 0); O = Hh @ P["W2"] + P["b2"]; O = np.exp(O - O.max(1, keepdims=True)); O /= O.sum(1, keepdims=True)
        G2 = (O - Y) / n; g = {"W2": Hh.T @ G2 + l2 * P["W2"], "b2": G2.sum(0)}; GH = (G2 @ P["W2"].T) * (A > 0); g["W1"] = Z.T @ GH + l2 * P["W1"]; g["b1"] = GH.sum(0)
        for k in P:
            M[k] = .9 * M[k] + .1 * g[k]; V[k] = .999 * V[k] + .001 * g[k] ** 2; P[k] -= lr * (M[k] / (1 - .9 ** t)) / (np.sqrt(V[k] / (1 - .999 ** t)) + 1e-8)
    return (np.maximum(Zt @ P["W1"] + P["b1"], 0) @ P["W2"] + P["b2"]).argmax(1)

def bal_acc(y, p): return float(np.mean([np.mean(p[y == k] == k) for k in np.unique(y)]))
SETS = {"MAV": [0], "RMS": [1], "MAV+RMS": [0, 1], "MAV+ZCdb": [0, 4], "TD (MAV+WL+ZC+SSC)": [0, 2, 3, 5], "TD with ZCdb": [0, 2, 4, 5], "TD+RMS": [0, 1, 2, 3, 5], "TD+RMS with ZCdb": [0, 1, 2, 4, 5]}
res = {}
SUBJ = [int(x) for x in sys.argv[5].split(",")] if len(sys.argv) > 5 else range(1, 11)
for s in SUBJ:
    m = loadmat(glob.glob(os.path.join(RAW, f"s{s}", "*", f"S{s}_E1_A1.mat"))[0])
    F, y, rep = windows(m["emg"], m["restimulus"].ravel().astype(int), m["rerepetition"].ravel().astype(int))
    rng = np.random.default_rng(0); tr = balance(np.flatnonzero(np.isin(rep, TR)), y, rep, rng); te = balance(np.flatnonzero(np.isin(rep, TE)), y, rep, rng)
    for name, cols in SETS.items():
        cols8 = [c * 1 for c in cols]; Ftr = F[tr][:, :, cols].reshape(len(tr), -1); Fte = F[te][:, :, cols].reshape(len(te), -1)
        z = Std().fit(Ftr); Z, Zt = z(Ftr), z(Fte)
        # LDA shrinkage chosen by leave-one-repetition-out inside the training repetitions
        sc = []
        for sh in (.001, .05, .2, .5):
            sc.append(np.mean([np.mean(lda(z(F[tr][rep[tr] != h][:, :, cols].reshape(-1, Ftr.shape[1])), y[tr][rep[tr] != h], z(F[tr][rep[tr] == h][:, :, cols].reshape(-1, Ftr.shape[1])), sh) == y[tr][rep[tr] == h]) for h in TR]))
        sh = (.001, .05, .2, .5)[int(np.argmax(sc))]
        for cn, pred in (("LDA", lda(Z, y[tr], Zt, sh)), ("Softmax", softmax(Z, y[tr], Zt)), ("MLP", mlp(Z, y[tr], Zt))):
            k = f"{cn}|{name}"; res.setdefault(k, {"acc": [], "bal": []}); res[k]["acc"].append(float(np.mean(pred == y[te]))); res[k]["bal"].append(bal_acc(y[te], pred))
    print("subject", s, "train", len(tr), "test", len(te), "| MLP MAV / TD+RMS:", round(100 * res["MLP|MAV"]["acc"][-1], 1), round(100 * res["MLP|TD+RMS"]["acc"][-1], 1), flush=True)
json.dump(res, open(OUT, "w"), indent=1)
if len(sys.argv) > 5: sys.exit(0)
rng = np.random.default_rng(0)
def ci(d): b = [rng.choice(d, len(d)).mean() for _ in range(10000)]; return f"{100*d.mean():+.1f} [{100*np.percentile(b,2.5):+.1f}, {100*np.percentile(b,97.5):+.1f}]"
for cn in ("LDA", "Softmax", "MLP"):
    A = lambda n, m="acc": np.array(res[f"{cn}|{n}"][m])
    print(f"== {cn}: mean acc", {n: round(100 * A(n).mean(), 1) for n in SETS}, "| balanced", {n: round(100 * A(n, 'bal').mean(), 1) for n in ("MAV", "TD+RMS", "TD with ZCdb")})
    for a, b in (("MAV", "TD+RMS"), ("MAV", "TD (MAV+WL+ZC+SSC)"), ("RMS", "MAV"), ("TD with ZCdb", "TD (MAV+WL+ZC+SSC)"), ("TD+RMS with ZCdb", "MAV")):
        print(f"   {a} - {b}: acc {ci(A(a) - A(b))} | balanced {ci(A(a, 'bal') - A(b, 'bal'))}")
