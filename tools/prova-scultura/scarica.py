"""I pesi che scolpiscono, nella cartella dove li cerca l'app. Nomi, revisioni, misure e SHA-256 si leggono da ScultoreModello.swift: qui non si riscrive niente."""
import hashlib, os, re, subprocess, time
t = open("Sources/scultura/ScultoreModello.swift").read(); p = open("Sources/scultura/PittoreModello.swift").read()
repo = {n: (r, v) for n, r, v in re.findall(r'\b(idol|turbo|tripo) = \("([^"]+)", "(\w{40})"\)', t)}; assert len(repo) == 3, repo
pezzi = [(*repo[q], n, int(b.replace("_", "")), s) for q, n, b, s in re.findall(r'pezzo\((idol|turbo|tripo), "([^"]+)", ([\d_]+), "(\w{64})"\)', t)]; assert len(pezzi) == 7, len(pezzi)
m = re.search(r'lente = Pezzo\(nome: "([^"]+)".*?byte: ([\d_]+), sha: "(\w{64})"', t)
r, v = (re.search(rf'static let {k} = "([^"]+)"', p).group(1) for k in ("repo", "revisione")); pezzi.append((r, v, m[1], int(m[2].replace("_", "")), m[3]))
C = os.path.expanduser("~/Library/Application Support/ModelloBase/" + re.search(r'nomeCartella = "([^"]+)"', t).group(1) + "/")
presi, t0 = {}, time.time()
pezzi = [x for x in pezzi if x[0] not in (repo["idol"][0], repo["turbo"][0])]   # solo la rete scelta di serie
for repo_, rev, nome, byte, sha in sorted(pezzi, key=lambda x: x[3]):
    dove = C + nome; os.makedirs(os.path.dirname(dove), exist_ok=True)
    if sha in presi: os.link(presi[sha], dove); print("UGUALE", nome); continue
    subprocess.run(["curl", "-sSL", "--fail", "--retry", "5", "--retry-all-errors", "-o", dove, f"https://huggingface.co/{repo_}/resolve/{rev}/{nome}"], check=True)
    h = hashlib.sha256()
    with open(dove, "rb") as f:
        while b := f.read(1 << 22): h.update(b)
    assert os.path.getsize(dove) == byte and h.hexdigest() == sha, ("impronta", nome); presi[sha] = dove; print("PRESO", nome, byte, flush=True)
print("PESI in", C, round(time.time() - t0), "s")
