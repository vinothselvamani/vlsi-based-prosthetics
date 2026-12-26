import sys, json; sys.path.insert(0, sys.argv[1]); import numpy as np
res = json.load(open(sys.argv[2])); rng = np.random.default_rng(0)
def ci(d): b = [rng.choice(d, len(d)).mean() for _ in range(10000)]; return f"{100*d.mean():+.1f} [{100*np.percentile(b,2.5):+.1f}, {100*np.percentile(b,97.5):+.1f}]"
for cn in ("LDA", "Softmax", "MLP"):
    A = lambda n: np.array(res[f"{cn}|{n}"]["acc"])
    print(cn, "| MAV+ZCdb - TD+RMS:", ci(A("MAV+ZCdb") - A("TD+RMS")), "| MAV+ZCdb - TD+RMS with ZCdb:", ci(A("MAV+ZCdb") - A("TD+RMS with ZCdb")), "| MAV+ZCdb - MAV:", ci(A("MAV+ZCdb") - A("MAV")))
