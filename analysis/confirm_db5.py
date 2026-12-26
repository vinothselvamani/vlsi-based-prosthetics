"""Confirmatory analysis on NinaPro DB5, following PROTOCOL_second_dataset.md (with Amendment 1).
argv: pylib analysis_dir db5_raw out_json hexdir"""
import sys, os, glob, json, itertools
sys.path[:0] = [sys.argv[1], sys.argv[2]]
import numpy as np
from mat5 import loadmat
from clf_lib import Std, Template, flat
RAW, OUT, HEX = sys.argv[3:6]; DB = 2048

def feats(q):  # q: windows x N x ch, integer model + dead-band ZC as 5th feature
    sh = int(np.log2(q.shape[1])); a, b = q[:, :-1], q[:, 1:]
    zc = ((a < 0) != (b < 0)).sum(1); zdb = (((a < 0) != (b < 0)) & (np.abs(b - a) >= DB)).sum(1)
    return np.stack([np.abs(q).sum(1) >> sh, np.floor(np.sqrt((q * q).sum(1) >> sh)), np.abs(np.diff(q, axis=1)).sum(1), zc, zdb], -1).astype(float)

def windows(emg, r, p, N, cols):
    q = np.round(emg[:, cols]).astype(np.int64) * 256
    e = np.flatnonzero(np.r_[True, (r[1:] != r[:-1]) | (p[1:] != p[:-1]), True]); Q, y, rep = [], [], []
    for a, b in zip(e[:-1], e[1:]):
        if p[a] < 1: continue
        n = (b - a) // N
        if n: Q.append(q[a:a + n * N].reshape(n, N, len(cols))); y += [r[a]] * n; rep += [p[a]] * n
    return np.concatenate(Q), np.array(y), np.array(rep)

def balance(idx, y, rng):  # protocol: rest subsampled to the median movement-class size if > 2x median
    cnt = np.bincount(y[idx]); med = int(np.median(cnt[1:][cnt[1:] > 0]))
    rest = idx[y[idx] == 0]
    if len(rest) > 2 * med: rest = rng.choice(rest, med, replace=False)
    return np.sort(np.concatenate([idx[y[idx] != 0], rest]))

def softmax(Z, y, l2, K, ep=400, lr=.5):
    n, d = Z.shape; W = np.zeros((d, K)); b = np.zeros(K); Y = np.eye(K)[y]
    for _ in range(ep):
        P = Z @ W + b; P = np.exp(P - P.max(1, keepdims=True)); P /= P.sum(1, keepdims=True); G = (P - Y) / n; W -= lr * (Z.T @ G + l2 * W); b -= lr * G.sum(0)
    return W, b

def fit_predict(kind, F, y, Ft, prm, K):
    z = Std().fit(F); Z, Zt = z(F), z(Ft)
    if kind == "soft":
        W, b = softmax(Z, y, prm, K); return (Zt @ W + b).argmax(1)
    if kind == "lda":
        mu = np.stack([Z[y == k].mean(0) for k in range(K)]); S = sum(np.cov(Z[y == k].T, bias=True) * (y == k).sum() for k in range(K)) / len(Z)
        S = np.atleast_2d(S); S = (1 - prm) * S + prm * np.trace(S) / len(S) * np.eye(len(S)); W = mu @ np.linalg.inv(S)
        return (Zt @ W.T - .5 * np.einsum("ij,ij->i", W, mu)).argmax(1)
    T = np.stack([Z[y == k].mean(0) for k in range(K)]); return ((Zt[:, None] - T[None]) ** 2).sum(-1).argmin(1)

GRID = {"soft": [1e-4, 1e-3, 1e-2, 1e-1], "lda": [.001, .05, .2, .5]}; DEFAULT = {"soft": 1e-3, "lda": .001, "tmpl": None}
SETS = {n: s for r in range(1, 5) for s in itertools.combinations(range(4), r) for n in ["+".join(["MAV", "RMS", "WL", "ZC"][i] for i in s)]}
SETS.update({k.replace("ZC", "ZCdb"): tuple(4 if i == 3 else i for i in v) for k, v in list(SETS.items()) if 3 in v})

def evaluate(Fw, y, rep, kind, fset, tuned, rng):
    accs = []
    for tr_r, te_r in (((1, 2, 3), (4, 5, 6)), ((4, 5, 6), (1, 2, 3))):
        tr = balance(np.flatnonzero(np.isin(rep, tr_r)), y, rng); te = balance(np.flatnonzero(np.isin(rep, te_r)), y, rng)
        F, Ft = flat(Fw[tr], fset), flat(Fw[te], fset); prm = DEFAULT[kind]
        if tuned and kind in GRID:  # leave-one-repetition-out inside the training repetitions only
            sc = []
            for p in GRID[kind]:
                s = [np.mean(fit_predict(kind, flat(Fw[tr][rep[tr] != h], fset), y[tr][rep[tr] != h], flat(Fw[tr][rep[tr] == h], fset), p, 13) == y[tr][rep[tr] == h]) for h in tr_r]
                sc.append(np.mean(s))
            prm = GRID[kind][int(np.argmax(sc))]
        accs.append(np.mean(fit_predict(kind, F, y[tr], Ft, prm, 13) == y[te]))
    return float(np.mean(accs))

res = {}; hexrows = []; files = {}
for s in range(1, 11):
    f = glob.glob(os.path.join(RAW, f"s{s}", "*", f"S{s}_E1_A1.mat"))
    m = loadmat(f[0]); files[s] = os.path.basename(f[0]); assert int(np.ravel(m["frequency"])[0]) == 200
    emg, r, p = m["emg"], m["restimulus"].ravel().astype(int), m["rerepetition"].ravel().astype(int)
    assert emg[:, :8].min() >= -128 and emg[:, :8].max() <= 127 and np.all(emg == np.round(emg))
    Q, y, rep = windows(emg, r, p, 32, list(range(8))); Fw = feats(Q)
    Q16, _, _ = windows(emg, r, p, 16, list(range(8))); hexrows.append(Q16)
    rng = np.random.default_rng(0)
    for kind in ("soft", "lda", "tmpl"):
        for tuned in ((True, False) if kind != "tmpl" else (False,)):
            for n, fs in SETS.items():
                res.setdefault(f"{kind}|{'tuned' if tuned else 'default'}|{n}", []).append(evaluate(Fw, y, rep, kind, fs, tuned, np.random.default_rng(0)))
    print("subject", s, "windows", len(y), "per class", np.bincount(y).tolist(), "soft tuned MAV/ALL/RMS", [round(100 * res[f"soft|tuned|{k}"][-1], 1) for k in ("MAV", "MAV+RMS+WL+ZC", "RMS")], flush=True)
json.dump({"res": res, "files": files}, open(OUT, "w"))
Q16 = np.concatenate(hexrows); np.save(os.path.join(HEX, "db5_expected.npy"), feats(Q16).astype(np.int64))
with open(os.path.join(HEX, "db5.hex"), "w", newline="\n") as fh:
    for w in Q16.reshape(-1, 8): fh.write("".join("%04x" % (v & 0xFFFF) for v in w[::-1]) + "\n")
print("hardware windows", len(Q16))

# ---- pre-specified tests ----
rng = np.random.default_rng(0)
def boot(d): b = [rng.choice(d, len(d)).mean() for _ in range(10000)]; return 100 * d.mean(), 100 * np.percentile(b, 2.5), 100 * np.percentile(b, 97.5)
def flip_p(d):  # one-sided sign-flip test of mean(d) > 0, exact over 2^10 sign patterns
    signs = np.array(list(itertools.product([-1, 1], repeat=len(d)))); return float(np.mean((signs * d).mean(1) >= d.mean()))
A = lambda k: np.array(res[k])
for kind in ("soft", "lda"):
    MAV, ALL, RMS, ALLdb = (A(f"{kind}|tuned|{k}") for k in ("MAV", "MAV+RMS+WL+ZC", "RMS", "MAV+RMS+WL+ZCdb"))
    h1 = MAV - ALL; h2 = RMS - MAV; h3 = ALLdb - ALL
    p1 = flip_p(h1 + .01); p2 = max(flip_p(h2 + .01), flip_p(.01 - h2)); p3 = flip_p(h3)
    ps = sorted([(p1, "H1"), (p2, "H2"), (p3, "H3")]); holm = {}
    for i, (p, h) in enumerate(ps): holm[h] = min(1.0, max(p * (3 - i), max([holm[x] for x in holm] or [0])))
    print(f"== {kind} tuned (primary = soft)")
    for name, d, rule, h in (("H1 MAV - ALL (non-inferiority, -1)", h1, lambda lo, hi: lo > -1, "H1"), ("H2 RMS - MAV (equivalence, +/-1)", h2, lambda lo, hi: lo > -1 and hi < 1, "H2"), ("H3 ALLdb - ALL (> 0)", h3, lambda lo, hi: lo > 0, "H3")):
        m_, lo, hi = boot(d); print(f"  {name}: {m_:+.2f} [{lo:+.2f}, {hi:+.2f}] -> {'SUPPORTED' if rule(lo, hi) else 'NOT SUPPORTED'}; Holm p = {holm[h]:.4f}; subjects better: {int((d > 0).sum())}/10")
print("means (soft tuned):", {k.split('|')[2]: round(100 * np.mean(v), 1) for k, v in res.items() if k.startswith("soft|tuned|") and k.split('|')[2] in ("MAV", "RMS", "WL", "ZC", "ZCdb", "MAV+WL", "MAV+RMS", "MAV+RMS+WL+ZC", "MAV+RMS+WL+ZCdb", "MAV+ZCdb")})
print("means (soft default):", {k.split('|')[2]: round(100 * np.mean(v), 1) for k, v in res.items() if k.startswith("soft|default|") and k.split('|')[2] in ("MAV", "RMS", "MAV+RMS+WL+ZC", "MAV+RMS+WL+ZCdb")})
