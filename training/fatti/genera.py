"""Fa rispondere un modello a prova.json (pesi simulati a 4 bit come su iPhone, temperatura 0.7 e massimo 1500 token come nell'app; qui tetto 600: un copione finito ne usa ~350).
  python genera.py --model Qwen/Qwen3.5-2B [--adapter cartella] --out risposte/nome.json [--tasks short,chat]"""
import argparse, json, os, sys, time
sys.path.insert(0, os.environ.get('GEN_DIR', '/home/user/work'))
from gen import load, generate
a = argparse.ArgumentParser(); a.add_argument('--model'); a.add_argument('--adapter'); a.add_argument('--out'); a.add_argument('--tasks', default=''); a.add_argument('--bs', type=int, default=16); a.add_argument('--noquant', action='store_true'); a.add_argument('--sopra', action='store_true', help='adattatore sopra i pesi a 4 bit, come nell app'); a.add_argument('--top-p', type=float, default=1.0); a.add_argument('--top-k', type=int, default=0); a.add_argument('--temp', type=float, default=0.7); a.add_argument('--solo', help='JSON [[lavoro, id]]: solo queste domande'); a.add_argument('--bits', type=int, default=4); a.add_argument('--seed', type=int, default=0)
a = a.parse_args(); it = json.load(open(os.environ.get('PROVA', 'prova.json')))
if a.tasks: it = [i for i in it if i['task'] in a.tasks.split(',')]
if a.solo: q = {tuple(x) for x in json.load(open(a.solo))}; it = [i for i in it if (i['task'], i['id']) in q]
m, tok = load(a.model, a.adapter, not a.noquant, a.bits, a.sopra); t = time.time(); out = []
for group in (['short_oggi', 'short', 'trappola', 'capitolo_oggi', 'capitolo', 'scaletta'], ['idee', 'regia', 'critica', 'chat']):
    g = [i for i in it if i['task'] in group]
    if not g: continue
    r = generate(m, tok, [(i['system'], i['prompt']) for i in g], bs=a.bs, max_new=600 if 'short' in group else 450, seed=a.seed, temperature=a.temp, top_p=a.top_p, top_k=a.top_k)
    out += [dict(task=i['task'], id=i['id'], out=o) for i, o in zip(g, r)]
    json.dump(out, open(a.out, 'w'), ensure_ascii=False, indent=0)
print('fatto in', round(time.time() - t), 's')
