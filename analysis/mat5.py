"""Minimal MATLAB 5 MAT-file reader: numeric and char arrays, plain or zlib-compressed. No structs/cells."""
import zlib, struct
import numpy as np

DT = {1: "i1", 2: "u1", 3: "i2", 4: "u2", 5: "i4", 6: "u4", 7: "f4", 9: "f8", 12: "i8", 13: "u8", 16: "u1", 17: "u2", 18: "u4"}


def _tag(b, o, e):
    t, n = struct.unpack_from(e + "II", b, o)
    if t >> 16:  # small data element
        return t & 0xFFFF, t >> 16, o + 4, o + 8
    return t, n, o + 8, o + 8 + ((n + 7) // 8) * 8


def _matrix(b, e):
    o = 0; out = []
    while o < len(b):
        t, n, d, o = _tag(b, o, e); out.append((t, b[d:d + n]))
    flags = struct.unpack(e + "I", out[0][1][:4])[0]; cls = flags & 0xFF; cplx = flags & 0x800
    dims = np.frombuffer(out[1][1], dtype=e + "i4")
    name = out[2][1].decode("latin-1")
    if cls in (1, 2, 3, 5, 14, 16):  # cell, struct, object, sparse, function, opaque
        return name, None
    t, raw = out[3]
    a = np.frombuffer(raw, dtype=e + DT[t])
    if cls == 4:
        return name, "".join(map(chr, a)).strip()
    a = a.reshape(tuple(dims[::-1])).T
    if cplx: a = a + 1j * np.frombuffer(out[4][1], dtype=e + DT[out[4][0]]).reshape(tuple(dims[::-1])).T
    return name, a


def loadmat(path):
    b = open(path, "rb").read()
    e = "<" if b[126:128] == b"IM" else ">"
    o = 128; res = {}
    while o < len(b):
        t, n, d, nxt = _tag(b, o, e)
        if t == 15:
            m = zlib.decompress(b[d:d + n]); t2, n2, d2, _ = _tag(m, 0, e); blk = m[d2:d2 + n2]
        else:
            t2, blk = t, b[d:d + n]
        if t2 == 14:
            k, v = _matrix(blk, e)
            if v is not None: res[k] = v
        o = d + n if t == 15 else nxt
    return res
