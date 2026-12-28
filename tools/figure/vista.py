"""Guarda un oggetto a macchie (.ply 3DGS) da sei lati, senza scheda grafica."""
import sys, numpy as np
from PIL import Image
b = open(sys.argv[1], "rb").read(); h, d = b.split(b"end_header\n", 1); N = int([r for r in h.decode().split("\n") if r.startswith("element vertex")][0].split()[-1]); nomi = [r.split()[-1] for r in h.decode().split("\n") if r.startswith("property")]
a = np.frombuffer(d, "<f4", N * len(nomi)).reshape(N, -1); g = {n: a[:, i] for i, n in enumerate(nomi)}
P = np.stack([g["x"], g["y"], g["z"]], 1); C = np.clip(0.5 + 0.28209479 * np.stack([g[f"f_dc_{i}"] for i in range(3)], 1), 0, 1); O = 1 / (1 + np.exp(-g["opacity"])); s = np.exp(np.stack([g[f"scale_{i}"] for i in range(3)], 1))
q = np.stack([g[f"rot_{i}"] for i in range(4)], 1); q /= np.linalg.norm(q, axis=1, keepdims=True); w, x, y, z = q.T
R = np.stack([1-2*(y*y+z*z), 2*(x*y-w*z), 2*(x*z+w*y), 2*(x*y+w*z), 1-2*(x*x+z*z), 2*(y*z-w*x), 2*(x*z-w*y), 2*(y*z+w*x), 1-2*(x*x+y*y)], 1).reshape(-1, 3, 3)
S = np.einsum("nij,nj,nkj->nik", R, s * s, R); c = (P.max(0) + P.min(0)) / 2; P = P - c; print("macchie", N, "misura", (P.max(0) - P.min(0)).round(2), "ordine", nomi[:3]); L = 384; k = L * 0.8 / np.abs(P).max() / 2
su = int(sys.argv[2]) if len(sys.argv) > 2 else -1
for v in range(6):
    t = v * np.pi / 3; fw = np.zeros(3); a1, a2 = [i for i in range(3) if i != abs(su)]; fw[a1], fw[a2] = np.cos(t), np.sin(t); up = np.zeros(3); up[abs(su)] = 1 if su > 0 else -1; de = np.cross(fw, up); E = np.stack([de, up])
    p2 = P @ E.T * k; z = P @ fw; M = np.einsum("ai,nij,bj->nab", E, S, E) * k * k + np.eye(2) * 0.15; I = np.linalg.inv(M); im = np.full((L, L, 3), (0.06, 0.18, 0.38)); ra = np.minimum(np.ceil(3 * np.sqrt(np.maximum(M[:, 0, 0], M[:, 1, 1]))), 24).astype(int)
    for i in np.argsort(-z):
        cx, cy = L / 2 + p2[i, 0], L / 2 - p2[i, 1]; r = ra[i]; x0, x1, y0, y1 = max(0, int(cx) - r), min(L, int(cx) + r + 1), max(0, int(cy) - r), min(L, int(cy) + r + 1)
        if x0 >= x1 or y0 >= y1: continue
        X, Y = np.meshgrid(np.arange(x0, x1) - cx, cy - np.arange(y0, y1)); e = O[i] * np.exp(-0.5 * (I[i, 0, 0] * X * X + 2 * I[i, 0, 1] * X * Y + I[i, 1, 1] * Y * Y))[..., None]; im[y0:y1, x0:x1] = im[y0:y1, x0:x1] * (1 - e) + C[i] * e
    Image.fromarray((im * 255).astype("uint8")).save(f"vista{v}.png")
