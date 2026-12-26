#!/usr/bin/env python3
"""Fotogramma per fotogramma: confronta.py A B [--da N] [--tagli 125,484] [--ma 601] [--mb 601]. Stesse misure di ProvaUguali.swift (media su 255, riquadri di 30 punti oltre 20).
--da: A comincia dal fotogramma N di B. --tagli: quanto cambia l'immagine ai punti di giunzione, in A e in B: un salto si vedrebbe come una differenza."""
import argparse, json, os, subprocess
import numpy as np

W, H, Q = 1080, 1920, 30
ap = argparse.ArgumentParser()
ap.add_argument("a"); ap.add_argument("b"); ap.add_argument("--da", type=int, default=0); ap.add_argument("--tagli", default=""); ap.add_argument("--ma", default="709"); ap.add_argument("--mb", default="709")
A = ap.parse_args()
FF = os.environ.get("CANALIAI_FFMPEG", "ffmpeg")


def fotogrammi(f, m, da=0):
    p = subprocess.Popen([FF, "-v", "error", "-threads", "1", "-i", f, "-vf", f"select=gte(n\\,{da}),scale=in_color_matrix=bt{m}:in_range=tv:flags=bicubic+accurate_rnd+full_chroma_int", "-fps_mode", "passthrough", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    while len(x := p.stdout.read(W * H * 3)) == W * H * 3:
        yield np.frombuffer(x, np.uint8).reshape(H, W, 3).astype(np.int16)


def conta(f):
    s = json.loads(subprocess.run(["ffprobe", "-v", "error", "-count_packets", "-show_streams", "-show_format", "-of", "json", f], capture_output=True, check=True).stdout)
    v = next(x for x in s["streams"] if x["codec_type"] == "video")
    a = next((x for x in s["streams"] if x["codec_type"] == "audio"), None)
    return f"{v['nb_read_packets']} fotogrammi, {v['width']}x{v['height']}, {v['r_frame_rate']}, {v['codec_name']} {v['profile']} {v['pix_fmt']} {v.get('color_space')}, video {float(v['duration']):.3f} s" + (f", audio {float(a['duration']):.3f} s" if a else "")


def diff(x, y):
    d = np.abs(x - y).mean(2)
    r = d.reshape(H // Q, Q, W // Q, Q).mean((1, 3))
    return d.mean(), (r > 20).mean(), r.max()


tagli = [int(x) for x in A.tagli.split(",") if x]
print("A", conta(A.a)); print("B", conta(A.b))
tutti, pa, pb = [], None, None
for k, (x, y) in enumerate(zip(fotogrammi(A.a, A.ma), fotogrammi(A.b, A.mb, A.da))):
    tutti.append(diff(x, y))
    if any(t - 3 <= k <= t + 2 for t in tagli) and pa is not None:
        print(f"  {k}{' <- giunzione' if k in tagli else ''}: A da B {tutti[-1][0]:.2f}; cambio dal precedente: in A {np.abs(x - pa).mean():.2f}, in B {np.abs(y - pb).mean():.2f}")
    pa, pb = x, y
t = np.array(tutti)
print(f"{len(t)} fotogrammi: differenza media {t[:, 0].mean():.2f} su 255, peggiore {t[:, 0].max():.2f} (n. {t[:, 0].argmax()}); riquadri diversi peggiore {t[:, 1].max() * 100:.2f}% (n. {t[:, 1].argmax()}); fotogrammi oltre il limite (media 2 o riquadri 1%): {((t[:, 0] >= 2) | (t[:, 1] > 0.01)).sum()}")
