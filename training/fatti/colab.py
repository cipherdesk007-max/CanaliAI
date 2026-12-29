"""Quello che fa il quaderno Colab, una parola per cella:  python colab.py prepara | genera | addestra | passo1 | zip
Salva ogni tre minuti nella cartella scelta (Google Drive se l'utente ha detto si', se no solo nello zip). Riparte sempre da dove era. Non chiede password e non tiene sveglia la sessione."""
import hashlib, json, os, re, shutil, subprocess as sp, sys, threading, time, urllib.request, zipfile
from pathlib import Path
QUI = Path(__file__).resolve().parent; os.chdir(QUI); L = Path(os.environ.get('LAVORO', '/content/lavoro')); S = Path(os.environ.get('SALVA', '/content/salvataggi')); CART = L / 'dati'
GGUF = 'https://huggingface.co/unsloth/Qwen3.6-35B-A3B-GGUF/resolve/a483e9e6/Qwen3.6-35B-A3B-UD-IQ3_S.gguf'; GSHA = '66a3ca888ce13482b40c333db2432c0ebde3a7b13754fc29f0c6f5e89703ec66'
LLAMA = '5090ef2882aa8c665218b633b840ef48afd186c0'; WIKI = 'https://huggingface.co/datasets/wikimedia/wikipedia/resolve/main/20231101.it/train-0000{}-of-00010.parquet'; BASE = 'Qwen/Qwen3.5-4B'
amb = dict(os.environ, CART=str(CART), WIKI_IT=str(L / 'wiki_it'), PYTHONUNBUFFERED='1', COLAB='1')
def dice(*x): print(time.strftime('[%H:%M]'), *x, flush=True)
def fai(c, **k): dice(c if isinstance(c, str) else ' '.join(map(str, c))); sp.run(c, shell=isinstance(c, str), check=True, **k)
def scarica(u, f, minimo=1):
    f = Path(f)
    if f.exists() and f.stat().st_size >= minimo: return
    f.parent.mkdir(parents=True, exist_ok=True); fai(['curl', '-L', '--fail', '-sS', '--retry', '8', '-C', '-', '-o', f'{f}.parte', u]); os.replace(f'{f}.parte', f)
def sha(f):
    h = hashlib.sha256()
    with open(f, 'rb') as x:
        while b := x.read(1 << 24): h.update(b)
    return h.hexdigest()
def copia(a, b):
    """Solo i file cambiati, prima con un altro nome: se la sessione muore a meta' resta buono quello di prima."""
    a, b = Path(a), Path(b)
    for f in a.rglob('*') if a.exists() else []:
        if not f.is_file() or f.name.endswith(('.t', '.parte', '.copia')): continue
        g = b / f.relative_to(a); s = f.stat()
        if g.exists() and g.stat().st_size == s.st_size and g.stat().st_mtime >= s.st_mtime - 2: continue
        g.parent.mkdir(parents=True, exist_ok=True); shutil.copy2(f, f'{g}.copia'); os.replace(f'{g}.copia', g)
def riprendi():
    copia(S / 'dati', CART); copia(S / 'addestramento', L / 'addestramento')
    if not (CART / 'domande.json').exists(): copia(QUI / 'dati/v2/grezzi', CART)   # la prima volta: quello che c'e' gia' nel progetto
def salva(): copia(CART, S / 'dati'); copia(L / 'addestramento', S / 'addestramento')
def ogni(stop):
    while not stop.wait(180):
        try: salva()
        except Exception as e: dice('salvataggio non riuscito, riprovo fra poco:', e)
def con_salvataggi(c):
    stop = threading.Event(); t = threading.Thread(target=ogni, args=(stop,), daemon=True); t.start()
    try: return sp.run(c, env=amb).returncode
    finally: stop.set(); t.join(); salva()
def con_percentuale(c, registro):
    """Costruisce e ogni due minuti dice a che punto e': senza scritte sembrava bloccato."""
    t0 = time.time(); ultimo = t0
    with open(registro, 'w') as f:
        p = sp.Popen(c, stdout=f, stderr=sp.STDOUT)
        while p.poll() is None:
            time.sleep(1)
            if time.time() - ultimo >= 120:
                ultimo = time.time(); v = re.findall(r'^\[\s*(\d+)%\]', Path(registro).read_text(errors='replace'), re.M); g = L / 'maestro.gguf.parte'; m = round((ultimo - t0) / 60)
                dice(f'costruzione al {v[-1] if v else 0}%, {m} minuti (in tutto circa 90)' + (f'; maestro scaricato: {g.stat().st_size / 1e9:.1f} GB su 13,7' if g.exists() else ''))
    if p.returncode: print(Path(registro).read_text(errors='replace')[-3000:]); sys.exit('La costruzione non e\' riuscita: mandami una foto di questa scritta.')
def motore():
    b = L / 'llama-server'; c = S / f'llama-server-{LLAMA[:8]}.zip'
    if b.exists(): return b
    if c.exists():
        zipfile.ZipFile(c).extractall(L); os.chmod(b, 0o755)
        if sp.run([str(b), '--version'], capture_output=True).returncode == 0: return b
        b.unlink(); dice('il motore salvato non parte qui, lo rifaccio')
    r = L / 'llama.cpp'; dice('costruisco il motore: SOLO la prima volta, ci vuole circa un\'ora e mezza. La percentuale esce ogni due minuti e a volte sta ferma: e\' normale')
    if not r.exists(): fai(f'git init -q {r} && cd {r} && git fetch -q --depth 1 https://github.com/ggml-org/llama.cpp {LLAMA} && git checkout -q FETCH_HEAD')
    fai(f'cmake -S {r} -B {r}/b -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DGGML_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=75 -DGGML_NATIVE=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_UI=OFF -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_CURL=OFF -DLLAMA_OPENSSL=OFF > {L}/cmake.log')
    con_percentuale(['cmake', '--build', f'{r}/b', '--target', 'llama-server', '-j', str(os.cpu_count())], f'{L}/build.log')
    shutil.copy(r / 'b/bin/llama-server', b); S.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(f'{c}.t', 'w', zipfile.ZIP_DEFLATED) as z: z.write(b, 'llama-server')
    os.replace(f'{c}.t', c); return b
def prepara():
    L.mkdir(parents=True, exist_ok=True); riprendi(); g = L / 'maestro.gguf'
    fs = [threading.Thread(target=scarica, args=(GGUF, g))] + [threading.Thread(target=scarica, args=(WIKI.format(i), L / f'wiki_it/{i}.parquet')) for i in range(10)]; [t.start() for t in fs]; motore(); [t.join() for t in fs]
    if not (L / 'maestro.ok').exists():
        if sha(g) != GSHA: g.unlink(); sys.exit('Il file del maestro non e\' quello giusto: riesegui questa cella.')
        (L / 'maestro.ok').touch()
    sp.run([sys.executable, '-c', 'import wiki; print(len(wiki.index()), "titoli")'], env=amb, check=True); dice('pronto')
def acceso():
    try: return b'"ok"' in urllib.request.build_opener(urllib.request.ProxyHandler({})).open('http://127.0.0.1:8101/health', timeout=5).read()
    except Exception: return False
def accendi():
    if acceso(): return None, int((L / 'posti').read_text())
    for n in (4, 3, 2):   # richieste insieme: quante ne regge la scheda. --fit sposta da solo in RAM quello che non entra
        p = sp.Popen([str(L / 'llama-server'), '-m', str(L / 'maestro.gguf'), '--host', '127.0.0.1', '--port', '8101', '-np', str(n), '-c', str(n * 6656), '--jinja', '--cache-ram', '0', '--ctx-checkpoints', '3', '--fit', 'on'], stdout=open(L / 'server.log', 'w'), stderr=sp.STDOUT)
        for _ in range(200):
            if acceso(): (L / 'posti').write_text(str(n)); dice('maestro acceso,', n, 'richieste insieme'); dice('memoria della scheda:', sp.run('nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader', shell=True, capture_output=True, text=True).stdout.strip() or '?', '|', *[l.strip()[-90:] for l in (L / 'server.log').read_text(errors='replace').split('\n') if 'offloaded' in l][:1]); return p, n
            if p.poll() is not None: break
            time.sleep(3)
        p.kill(); p.wait(); dice('non entra con', n)
    sys.exit('Il maestro non parte: mandami il file server.log che sta nello zip.')
def genera():
    riprendi(); p, n = accendi(); amb['POSTI'] = str(n); amb['ORE'] = os.environ.get('ORE', '9')
    try: r = con_salvataggi([sys.executable, 'filone.py', '8101', 'tutto'])
    finally: p and p.terminate()
    copia(QUI / 'dati/v2', S / 'montati'); dice('fine generazione', r)
    if r: sys.exit('Generazione interrotta: riesegui la cella, riparte da dove era.')
def bastano():
    sys.argv = ['x', '0']; os.environ['CART'] = str(CART); import filone as F; c = F.conteggi()[0]; c['chat'] = F.META['chat']; m = {k: f'{v}/{F.META[k]}' for k, v in c.items() if v < F.META[k]}; dice('mancano ancora:', m or 'niente'); return not m
def addestra():
    """Spento finche' i dati non sono stati letti e approvati: serve AVVIA=si'."""
    riprendi()
    if os.environ.get('AVVIA') != 'si': return dice('Addestramento spento: prima si leggono i dati.')
    d = S / 'approvati'
    if not all((d / f'{n}.jsonl').exists() for n in ('train', 'dev')): return dice('Mancano i dati approvati nella cartella', d)
    sp.run([sys.executable, 'controlla_esami.py', str(d / 'train.jsonl'), str(d / 'dev.jsonl')], check=True)
    r = con_salvataggi([sys.executable, 'allena2.py', '--model', BASE, '--dati', str(d), '--out', str(L / 'addestramento'), '--minuti', os.environ.get('MINUTI', '200')]); dice({0: 'addestramento finito', 3: 'tempo finito: la prossima volta riparte da qui'}.get(r, f'errore {r}'))
def passo1():
    """Primo passo della 2.0: solo Riparatore e Controllore. I dati letti e approvati stanno nel progetto (dati/v2/passo1), qui non serve il maestro."""
    copia(S / 'passo1', L / 'passo1'); d = QUI / 'dati/v2/passo1'
    if os.environ.get('AVVIA') != 'si': return dice('Addestramento spento.')
    if not all((d / f'{n}.jsonl').exists() for n in ('train', 'dev')): return dice('I dati del primo passo non sono ancora stati letti e approvati: per ora non c\'e\' niente da fare.')
    sp.run([sys.executable, 'controlla_esami.py', str(d / 'train.jsonl'), str(d / 'dev.jsonl')], check=True); stop = threading.Event()
    def ogni1():
        while not stop.wait(180):
            try: copia(L / 'passo1', S / 'passo1')
            except Exception as e: dice('salvataggio non riuscito, riprovo fra poco:', e)
    t = threading.Thread(target=ogni1, daemon=True); t.start()
    try: r = sp.run([sys.executable, 'allena2.py', '--model', BASE, '--dati', str(d), '--out', str(L / 'passo1'), '--minuti', os.environ.get('MINUTI', '200')], env=amb).returncode
    finally: stop.set(); t.join(); copia(L / 'passo1', S / 'passo1')
    if r not in (0, 3): sys.exit(f'Errore {r}: mandami una foto di questa scritta.')
    f = S / 'passo1-da-mandare.zip'
    with zipfile.ZipFile(f'{f}.t', 'w', zipfile.ZIP_DEFLATED) as z:
        for x in sorted((S / 'passo1').rglob('*')):
            if x.is_file() and x.name != 'ripresa.pt' and not x.name.endswith('.copia'): z.write(x, x.relative_to(S))
    os.replace(f'{f}.t', f); dice('addestramento finito: scarica lo zip' if r == 0 else 'tempo finito: riapri e premi di nuovo Esegui tutto, riparte dallo stesso passo')
def zip_():
    salva(); f = S / 'da-mandare.zip'
    with zipfile.ZipFile(f'{f}.t', 'w', zipfile.ZIP_DEFLATED) as z:
        for a in (S / 'dati', S / 'montati', S / 'addestramento'):
            for x in sorted(a.rglob('*')) if a.exists() else []:
                if x.is_file() and x.name != 'ripresa.pt' and not x.name.endswith('.copia'): z.write(x, x.relative_to(S))
        for x in ('server.log', 'build.log', 'cmake.log'): (L / x).exists() and z.write(L / x, x)
    os.replace(f'{f}.t', f); dice('pronto', f, f'{f.stat().st_size / 1e6:.1f} MB')
if __name__ == '__main__': {'prepara': prepara, 'genera': genera, 'addestra': addestra, 'passo1': passo1, 'zip': zip_}[sys.argv[1]]()
