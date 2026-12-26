"""Protocol's listed secondary (exploratory) analyses on DB5: exercise B (8 channels) and exercise A with all 16 channels.
Same pipeline as confirm_db5.py (32-sample windows, reps 1-3 vs 4-6 both directions, tuned classifiers).
argv: pylib analysis_dir db5_raw out_json"""
import sys, os, glob, json
sys.path[:0] = [sys.argv[1], sys.argv[2]]
import numpy as np
src = open(os.path.join(sys.argv[2], "confirm_db5.py"), encoding="utf-8").read()
exec(src[:src.index("res = {}")].replace("RAW, OUT, HEX = sys.argv[3:6]; ", ""))   # function definitions only
RAW, OUT = sys.argv[3], sys.argv[4]
def evaluate_k(Fw, y, rep, kind, fset, K):
    nch = Fw.shape[1]; flat_ = lambda X, f: X[:, :, list(f)].reshape(len(X), -1)
    accs = []
    for tr_r, te_r in (((1, 2, 3), (4, 5, 6)), ((4, 5, 6), (1, 2, 3))):
        rng = np.random.default_rng(0); tr = balance(np.flatnonzero(np.isin(rep, tr_r)), y, rng); te = balance(np.flatnonzero(np.isin(rep, te_r)), y, rng)
        sc = []
        for p in GRID[kind]:
            sc.append(np.mean([np.mean(fit_predict(kind, flat_(Fw[tr][rep[tr] != h], fset), y[tr][rep[tr] != h], flat_(Fw[tr][rep[tr] == h], fset), p, K) == y[tr][rep[tr] == h]) for h in tr_r]))
        prm = GRID[kind][int(np.argmax(sc))]
        accs.append(np.mean(fit_predict(kind, flat_(Fw[tr], fset), y[tr], flat_(Fw[te], fset), prm, K) == y[te]))
    return float(np.mean(accs))
SEL = {k: SETS[k] for k in ("MAV", "RMS", "MAV+RMS", "MAV+ZCdb", "MAV+RMS+WL+ZC", "MAV+RMS+WL+ZCdb")}
res = {}
ONLY = sys.argv[5].split(",") if len(sys.argv) > 5 else None
for label, ex, cols in [x for x in (("exB_8ch", "E2", list(range(8))), ("exA_16ch", "E1", list(range(16)))) if ONLY is None or x[0] in ONLY]:
    for s in range(1, 11):
        m = loadmat(glob.glob(os.path.join(RAW, f"s{s}", "*", f"S{s}_{ex}_A1.mat"))[0])
        r = m["restimulus"].ravel().astype(int); labels = np.unique(r); remap = {v: i for i, v in enumerate(labels)}
        Q, y, rep = windows(m["emg"], np.vectorize(remap.get)(r), m["rerepetition"].ravel().astype(int), 32, cols); Fw = feats(Q); K = len(labels)
        for kind in ("soft", "lda"):
            for n, fs in SEL.items(): res.setdefault(f"{label}|{kind}|{n}", []).append(evaluate_k(Fw, y, rep, kind, fs, K))
        print(label, "subject", s, "classes", K, "soft MAV/ALL", round(100 * res[f"{label}|soft|MAV"][-1], 1), round(100 * res[f"{label}|soft|MAV+RMS+WL+ZC"][-1], 1), flush=True)
json.dump(res, open(OUT, "w"), indent=1)
rng = np.random.default_rng(0)
def ci(d): b = [rng.choice(d, len(d)).mean() for _ in range(10000)]; return f"{100*d.mean():+.1f} [{100*np.percentile(b,2.5):+.1f}, {100*np.percentile(b,97.5):+.1f}]"
for label in sorted({k.split("|")[0] for k in res}):
    for kind in ("soft", "lda"):
        A = lambda n: np.array(res[f"{label}|{kind}|{n}"])
        print(f"== {label} {kind}: means", {n: round(100 * A(n).mean(), 1) for n in SEL})
        print(f"   MAV - ALL {ci(A('MAV') - A('MAV+RMS+WL+ZC'))} | RMS - MAV {ci(A('RMS') - A('MAV'))} | ALLdb - ALL {ci(A('MAV+RMS+WL+ZCdb') - A('MAV+RMS+WL+ZC'))}")
