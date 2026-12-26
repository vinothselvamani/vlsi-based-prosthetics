"""All 15 subsets of {MAV, RMS, WL, ZC} + ZC with dead band, three classifiers, paired over 36 subjects (UCI, exploratory).
argv: pylib analysis root out.json"""
import sys, os, glob, json, itertools
sys.path[:0] = [sys.argv[1], sys.argv[2]]
import numpy as np
from clf_lib import Template, LDA, Softmax, flat
ROOT, OUT = sys.argv[3], sys.argv[4]; a0 = sys.argv[:]; DB = 2048
NM = ["MAV", "RMS", "WL", "ZC", "ZCdb"]
SUB = [s for r in range(1, 5) for s in itertools.combinations(range(4), r)]
SUB += [tuple(4 if i == 3 else i for i in s) for s in SUB if 3 in s]
def name(s): return "+".join(NM[i] for i in s)
res = {}
for mode, N in (("grid", 16), ("grid", 32), ("dedup", 16)):
    sys.argv = ["x", a0[1], a0[2], ROOT, os.devnull, mode]; ns = {"__name__": "u"}
    exec(open(os.path.join(a0[2], "uci_study.py"), encoding="utf-8").read().split("subs = sorted")[0].replace("if bad: print", "if False: print"), ns)
    f0 = ns["features"]
    def feats(q):
        z = (((q[:, :-1] < 0) != (q[:, 1:] < 0)) & (np.abs(q[:, 1:] - q[:, :-1]) >= DB)).sum(1)
        return np.concatenate([f0(q), z[:, :, None].astype(float)], -1)
    ns["features"] = feats
    A = {C.name: {name(s): [] for s in SUB} for C in (Template, LDA, Softmax)}
    for sj in sorted(os.listdir(ROOT)):
        fs = sorted(glob.glob(os.path.join(ROOT, sj, "*raw_data*.txt")))
        if len(fs) < 2: continue
        W = [ns["windows"](*ns["load_session"](f)[:2], N) for f in fs[:2]]
        for C in (Template, LDA, Softmax):
            for s in SUB:
                A[C.name][name(s)].append(float(np.mean([(C().fit(flat(W[a][0], s), W[a][1]).predict(flat(W[b][0], s)) == W[b][1]).mean() for a, b in ((0, 1), (1, 0))])))
    res[f"{mode}_{N}"] = A
    print("==", mode, N)
    for c in A:
        r = sorted(((np.mean(v) * 100, k) for k, v in A[c].items()), reverse=True)
        print("  ", c, "best:", [(k, round(m, 1)) for m, k in r[:4]], "| MAV", round(np.mean(A[c]["MAV"])*100, 1), "ALL", round(np.mean(A[c]["MAV+RMS+WL+ZC"])*100, 1), "ALLdb", round(np.mean(A[c]["MAV+RMS+WL+ZCdb"])*100, 1), "MAV+ZCdb", round(np.mean(A[c]["MAV+ZCdb"])*100, 1), "MAV+WL+ZCdb", round(np.mean(A[c]["MAV+WL+ZCdb"])*100, 1), flush=True)
    json.dump(res, open(OUT, "w"))
print("done")
