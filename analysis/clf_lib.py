import numpy as np

CLASSES = ["REST", "THUMB", "INDEX", "MIDDLE", "RING", "LITTLE"]
FEATS = ["MAV", "RMS", "WL", "ZC"]


def load(path):
    a = np.genfromtxt(path, delimiter=",", skip_header=1, dtype=np.int64)
    nw = a[:, 0].max()
    X = np.zeros((nw, 8, 4))
    for w, c, mav, rms, wl, zc in a:
        X[w - 1, c - 1] = (mav, rms, wl, zc)
    y = np.repeat(np.arange(6), nw // 6)  # windows are stored in class blocks of 120
    return X, y  # X: windows x channels x features


def flat(X, feats=(0, 1, 2, 3), chans=range(8)):
    return X[:, list(chans)][:, :, list(feats)].reshape(len(X), -1)


class Std:
    def fit(self, X):
        self.m = X.mean(0); self.s = X.std(0); self.s[self.s == 0] = 1.0; return self
    def __call__(self, X): return (X - self.m) / self.s


class Template:  # the paper's classifier: z-score + nearest class template (squared Euclidean)
    name = "Template (proposed)"
    def fit(self, X, y):
        self.z = Std().fit(X); Z = self.z(X)
        self.T = np.stack([Z[y == k].mean(0) for k in range(6)]); return self
    def predict(self, X):
        Z = self.z(X); return ((Z[:, None, :] - self.T[None]) ** 2).sum(-1).argmin(1)


class LDA:
    name = "LDA"
    def fit(self, X, y):
        self.z = Std().fit(X); Z = self.z(X)
        mu = np.stack([Z[y == k].mean(0) for k in range(6)])
        S = sum(np.cov(Z[y == k].T, bias=True) * (y == k).sum() for k in range(6)) / len(Z)
        S += 1e-3 * np.trace(S) / len(S) * np.eye(len(S))
        Si = np.linalg.inv(S)
        self.W = mu @ Si; self.b = -0.5 * np.einsum("ij,ij->i", self.W, mu); return self
    def predict(self, X): return (self.z(X) @ self.W.T + self.b).argmax(1)


class KNN:
    name = "k-NN (k = 5)"
    def fit(self, X, y): self.z = Std().fit(X); self.Z = self.z(X); self.y = y; return self
    def predict(self, X):
        D = ((self.z(X)[:, None, :] - self.Z[None]) ** 2).sum(-1)
        nn = self.y[np.argsort(D, 1)[:, :5]]
        return np.array([np.bincount(r, minlength=6).argmax() for r in nn])


class Softmax:
    name = "Softmax regression"
    def fit(self, X, y, epochs=400, lr=0.5, l2=1e-3):
        self.z = Std().fit(X); Z = self.z(X); n, d = Z.shape
        W = np.zeros((d, 6)); b = np.zeros(6); Y = np.eye(6)[y]
        for _ in range(epochs):
            P = Z @ W + b; P = np.exp(P - P.max(1, keepdims=True)); P /= P.sum(1, keepdims=True)
            G = (P - Y) / n; W -= lr * (Z.T @ G + l2 * W); b -= lr * G.sum(0)
        self.W, self.b = W, b; return self
    def predict(self, X): return (self.z(X) @ self.W + self.b).argmax(1)


CLFS = [Template, LDA, KNN, Softmax]


def folds(y, k, rng):
    idx = [rng.permutation(np.where(y == c)[0]) for c in range(6)]
    return [np.concatenate([ix[f::k] for ix in idx]) for f in range(k)]
