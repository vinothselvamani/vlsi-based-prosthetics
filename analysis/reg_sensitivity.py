"""Does regularization change MAV vs all four? (UCI, grid 160 ms and distinct 153 ms.) argv: pylib analysis root"""
import sys, os, glob
sys.path[:0] = [sys.argv[1], sys.argv[2]]
import numpy as np
from clf_lib import Std, flat
ROOT = sys.argv[3]; a0 = sys.argv[:]
def soft(F, y, Ft, l2, ep, lr=.5):
    z = Std().fit(F); Z = z(F); n, d = Z.shape; W = np.zeros((d, 6)); b = np.zeros(6); Y = np.eye(6)[y]
    for _ in range(ep):
        P = Z @ W + b; P = np.exp(P - P.max(1, keepdims=True)); P /= P.sum(1, keepdims=True); G = (P - Y) / n; W -= lr * (Z.T @ G + l2 * W); b -= lr * G.sum(0)
    return (z(Ft) @ W + b).argmax(1)
def lda(F, y, Ft, sh):
    z = Std().fit(F); Z = z(F); mu = np.stack([Z[y == k].mean(0) for k in range(6)])
    S = sum(np.cov(Z[y == k].T, bias=True) * (y == k).sum() for k in range(6)) / len(Z); S = (1 - sh) * S + sh * np.trace(S) / len(S) * np.eye(len(S)); Si = np.linalg.inv(S); W = mu @ Si
    return (z(Ft) @ W.T - .5 * np.einsum("ij,ij->i", W, mu)).argmax(1)
M = {f"softmax L2={l} ep={e}": (lambda F, y, Ft, l=l, e=e: soft(F, y, Ft, l, e)) for l, e in ((1e-4, 400), (1e-3, 400), (1e-2, 400), (1e-1, 400), (1e-3, 2000), (1e-3, 100))}
M.update({f"LDA shrink={s}": (lambda F, y, Ft, s=s: lda(F, y, Ft, s)) for s in (.001, .05, .2, .5)})
rng = np.random.default_rng(0)
for mode, N in (("grid", 32), ("dedup", 16)):
    sys.argv = ["x", a0[1], a0[2], ROOT, os.devnull, mode]; ns = {"__name__": "u"}
    exec(open(os.path.join(a0[2], "uci_study.py"), encoding="utf-8").read().split("subs = sorted")[0].replace("if bad: print", "if False: print"), ns)
    R = {m: {"MAV": [], "RMS": [], "ALL": [], "MAV+WL": []} for m in M}; SET = {"MAV": (0,), "RMS": (1,), "ALL": (0, 1, 2, 3), "MAV+WL": (0, 2)}
    for sj in sorted(os.listdir(ROOT)):
        fs = sorted(glob.glob(os.path.join(ROOT, sj, "*raw_data*.txt")))
        if len(fs) < 2: continue
        W = [ns["windows"](*ns["load_session"](f)[:2], N) for f in fs[:2]]
        for m in M:
            for k, f in SET.items(): R[m][k].append(np.mean([(M[m](flat(W[a][0], f), W[a][1], flat(W[b][0], f)) == W[b][1]).mean() for a, b in ((0, 1), (1, 0))]))
    print("==", mode, N)
    for m in M:
        d = np.array(R[m]["ALL"]) - np.array(R[m]["MAV"]); bs = [rng.choice(d, len(d)).mean() for _ in range(3000)]
        print(f"  {m:24s}", {k: round(100*np.mean(v), 1) for k, v in R[m].items()}, f"ALL-MAV {100*d.mean():+.2f} [{100*np.percentile(bs,2.5):+.2f},{100*np.percentile(bs,97.5):+.2f}]", flush=True)
