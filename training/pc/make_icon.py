"""Icona dell'app CanaliAI PC (senza librerie): quadrato arrotondato azzurro-rosa con un triangolo "play"
e un anello, scritta come PNG dentro un file .icns (formato Apple: blocchi ic09/ic10 = PNG 512/1024)."""
import math, struct, sys, zlib
from pathlib import Path


def png(n):
    a, b = (45, 226, 255), (255, 79, 163)
    rows = []
    r = n * 0.225  # raggio degli angoli (come le icone di macOS)
    m = n * 0.08   # margine
    for y in range(n):
        row = bytearray([0])
        for x in range(n):
            # distanza dal quadrato arrotondato
            dx = max(m + r - x, 0, x - (n - m - r)); dy = max(m + r - y, 0, y - (n - m - r))
            inside = math.hypot(dx, dy) <= r
            if not inside:
                row += b"\0\0\0\0"
                continue
            t = (x + y) / (2 * n)
            col = [int(a[i] * (1 - t) + b[i] * t) for i in range(3)]
            cx, cy = x - n / 2, y - n / 2
            d = math.hypot(cx, cy)
            # anello bianco
            if abs(d - n * 0.30) < n * 0.022:
                col = [255, 255, 255]
            # triangolo play
            px, py = cx + n * 0.04, cy
            if -n * 0.11 <= px <= n * 0.15 and abs(py) <= (n * 0.15 - px) * 0.62:
                col = [255, 255, 255]
            row += bytes(col) + b"\xff"
        rows.append(bytes(row))
    raw = zlib.compress(b"".join(rows), 9)

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", n, n, 8, 6, 0, 0, 0)) + chunk(b"IDAT", raw) + chunk(b"IEND", b"")


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    out.mkdir(parents=True, exist_ok=True)
    blocks = b""
    for tag, n in ((b"ic09", 512), (b"ic10", 1024)):
        d = png(n)
        blocks += tag + struct.pack(">I", len(d) + 8) + d
    (out / "icona.icns").write_bytes(b"icns" + struct.pack(">I", len(blocks) + 8) + blocks)
    print(out / "icona.icns")


if __name__ == "__main__":
    main()
