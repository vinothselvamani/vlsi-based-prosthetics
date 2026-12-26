"""make: write emg.hex + expected.npy.   compare: compare rtl_features.csv with expected.npy.
argv: pylib analysis_dir mode outdir [dataset root] [feature csv]"""
import sys, os, glob
sys.path[:0] = [sys.argv[1], sys.argv[2]]
import numpy as np
mode, out = sys.argv[3], sys.argv[4]
if mode == "make":
    root, fcsv = sys.argv[5], sys.argv[6]
    out_abs = os.path.abspath(out)
    argv = sys.argv
    sys.argv = ["x", argv[1], argv[2], root, os.devnull, "grid"]
    ns = {"__name__": "uci"}
    exec(open(os.path.join(argv[2], "uci_study.py"), encoding="utf-8").read().split("subs = sorted")[0], ns)
    Q, kind = [], []
    for s in sorted(os.listdir(root)):
        fs = sorted(glob.glob(os.path.join(root, s, "*raw_data*.txt")))
        if len(fs) < 2: continue
        for f in fs[:2]:
            q, c, _ = ns["load_session"](f)
            e = np.flatnonzero(np.r_[True, c[1:] != c[:-1], True])
            for a, b in zip(e[:-1], e[1:]):
                n = (b - a) // 16
                if c[a] in range(1, 7) and n: Q.append(q[a:a+n*16].reshape(n, 16, 8))
    real = np.concatenate(Q)
    sys.argv = ["x", argv[1], argv[2], fcsv, os.devnull]
    src = open(os.path.join(argv[2], "robust_study.py"), encoding="utf-8").read()
    ms = {"__name__": "m"}
    exec("import numpy as np\nfrom clf_lib import *\nFS=1000\n" + src[src.index("def semg_shape"):src.index("t0 = time.time()")], ms)
    cap = []; orig = ms["features"]
    def spy(q): cap.append(q.copy()); return orig(q)
    ms["features"] = spy
    for snr in (30, 0, -5): ms["session"](np.random.default_rng(1000), snr=snr)
    model = np.concatenate(cap)
    allq = np.concatenate([real, model])
    np.save(os.path.join(out_abs, "expected.npy"), np.concatenate([ns["features"](real), orig(model)]).astype(np.int64))
    np.save(os.path.join(out_abs, "nreal.npy"), len(real))
    u = (allq.reshape(-1, 8) & 0xFFFF)
    with open(os.path.join(out_abs, "emg.hex"), "w", newline="\n") as f:
        for r in u: f.write("".join("%04x" % v for v in r[::-1]) + "\n")
    print("windows real", len(real), "model", len(model), "min/max", allq.min(), allq.max())
else:
    E = np.load(os.path.join(out, "expected.npy")); n = int(np.load(os.path.join(out, "nreal.npy")))
    G = np.loadtxt(os.path.join(out, "rtl_features.csv"), delimiter=",", dtype=np.int64).reshape(-1, 8, 4)
    print("expected", E.shape, "rtl", G.shape)
    for nm, a, b in (("real EMG", 0, n), ("signal model", n, len(E))):
        d = E[a:b] != G[a:b]
        print(nm, "windows", b - a, "comparisons", d.size, "mismatches", int(d.sum()), "by feature MAV/RMS/WL/ZC", d.sum((0, 1)).tolist())
