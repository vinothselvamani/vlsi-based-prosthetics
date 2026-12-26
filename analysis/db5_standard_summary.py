import sys, json, glob, os; sys.path.insert(0, sys.argv[1]); import numpy as np
P = sys.argv[2]; res = {}
for s in range(1, 11):
    r = json.load(open(os.path.join(P, "db5_std_parts", f"s{s}.json")))
    for k, v in r.items():
        res.setdefault(k, {"acc": [], "bal": []}); res[k]["acc"] += v["acc"]; res[k]["bal"] += v["bal"]
json.dump(res, open(os.path.join(P, "db5_standard_results.json"), "w"), indent=1)
rng = np.random.default_rng(0)
def ci(d): b = [rng.choice(d, len(d)).mean() for _ in range(10000)]; return f"{100*d.mean():+.1f} [{100*np.percentile(b,2.5):+.1f}, {100*np.percentile(b,97.5):+.1f}]", int((d > 0).sum())
SETS = ["MAV", "RMS", "MAV+RMS", "MAV+ZCdb", "TD (MAV+WL+ZC+SSC)", "TD with ZCdb", "TD+RMS", "TD+RMS with ZCdb"]
for cn in ("LDA", "Softmax", "MLP"):
    A = lambda n, m="acc": np.array(res[f"{cn}|{n}"][m]); print(f"== {cn} (n={len(A('MAV'))})")
    print("   accuracy:", {n: round(100 * A(n).mean(), 1) for n in SETS})
    print("   balanced:", {n: round(100 * A(n, 'bal').mean(), 1) for n in ("MAV", "RMS", "TD+RMS", "TD with ZCdb", "TD+RMS with ZCdb")})
    for a, b in (("MAV", "TD+RMS"), ("MAV", "TD (MAV+WL+ZC+SSC)"), ("RMS", "MAV"), ("TD with ZCdb", "TD (MAV+WL+ZC+SSC)"), ("TD+RMS with ZCdb", "MAV")):
        x, nb = ci(A(a) - A(b)); y, _ = ci(A(a, 'bal') - A(b, 'bal')); print(f"   {a} - {b}: acc {x} (better in {nb}/10) | balanced {y}")
