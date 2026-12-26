import sys; sys.path.insert(0, sys.argv[1]); import numpy as np
d = sys.argv[2]; E = np.load(f"{d}/db5_expected.npy")
A = np.loadtxt(f"{d}/db5_rtl_D.csv", delimiter=",", dtype=np.int64).reshape(-1, 8, 4); Z = np.loadtxt(f"{d}/db5_rtl_ZCdb.csv", delimiter=",", dtype=np.int64).reshape(-1, 8, 4)
print("windows expected", len(E), "design D", len(A), "dead-band", len(Z))
m1 = int((A != E[:, :, :4]).sum()); m2 = int((Z[:, :, 3] != E[:, :, 4]).sum()); m3 = int((Z[:, :, :3] != E[:, :, :3]).sum())
print(f"design D: {A.size} values, {m1} mismatches | dead-band ZC: {Z[:, :, 3].size} values, {m2} mismatches | MAV/RMS/WL in second run: {m3} mismatches")
print("saturated samples present:", bool((E[:, :, 0] >= 32000).any()))
