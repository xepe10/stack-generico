#!/usr/bin/env python3
"""Reglas de CI del repo stack-generico.

1. clients/ solo puede contener _template/ (cada cliente vive en su propia cuenta de Grok Bot).
2. Los skills de baseline/ tienen scope: baseline y no nombran sistemas ni datos de un cliente
   (variable de entorno NOMBRES_CLIENTE, separada por comas) fuera de su sección «Fuentes».
3. La lista NOMBRES_CLIENTE también se busca en todo el repo (fuga de datos de un cliente), salvo identificadores
   heredados del esquema que estén en tools/permitidos-heredados.txt (archivo:fragmento).
4. SKILLS_INDEX.txt está al día con baseline/ y VERSION.
5. Sin secretos (tools/secretscan.py).

Uso: NOMBRES_CLIENTE="A,B" python3 tools/check_generico.py
"""
import os, re, sys, glob, subprocess
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def fm(path):
    t = open(path, encoding='utf-8').read(); m = re.match(r'---\n(.*?)\n---\n', t, re.S)
    d = {}
    if m:
        for l in m.group(1).split('\n'):
            mm = re.match(r'([a-z_]+):\s*(.*)', l)
            if mm: d[mm.group(1)] = mm.group(2).strip()
    return d, t
def permitidos():
    p = os.path.join(RAIZ, 'tools', 'permitidos-heredados.txt'); out = []
    if os.path.exists(p):
        for l in open(p, encoding='utf-8'):
            l = l.strip()
            if l and not l.startswith('#') and ':' in l: out.append(tuple(l.split(':', 1)))
    return out
def main():
    errores = []
    nombres = [n.strip() for n in os.environ.get('NOMBRES_CLIENTE', '').split(',') if n.strip()]
    for d in os.listdir(os.path.join(RAIZ, 'clients')):
        if d != '_template' and os.path.isdir(os.path.join(RAIZ, 'clients', d)):
            errores.append(f'clients/{d}: los clientes viven en su propia cuenta de Grok Bot; aquí solo va _template')
    for p in glob.glob(f'{RAIZ}/baseline/**/skills/*.md', recursive=True):
        d, t = fm(p); rel = os.path.relpath(p, RAIZ)
        if d.get('scope') != 'baseline': errores.append(f'{rel}: scope debe ser baseline')
        cuerpo = re.sub(r'^---\n.*?\n---\n', '', t, flags=re.S).split('\n## Fuentes')[0]
        for n in nombres:
            if re.search(r'(?<![A-Za-z])' + re.escape(n) + r'(?![A-Za-z])', cuerpo, re.I):
                errores.append(f'{rel}: nombra «{n}», que es de un cliente; usar un parámetro {{...}}')
    ok = permitidos()
    if nombres:
        rx = re.compile('|'.join(re.escape(n) for n in nombres), re.I)
        for d, ds, fs in os.walk(RAIZ):
            ds[:] = [x for x in ds if x not in ('.git', '__pycache__')]
            for f in fs:
                p = os.path.join(d, f); rel = os.path.relpath(p, RAIZ)
                if f.endswith('.png'): continue
                try: txt = open(p, encoding='utf-8').read()
                except Exception: continue
                for i, l in enumerate(txt.split('\n'), 1):
                    if rx.search(l) and not any(rel == a and frag in l for a, frag in ok):
                        errores.append(f'{rel}:{i}: dato de cliente en el repo genérico')
    idx = subprocess.run([sys.executable, os.path.join(RAIZ, 'tools', 'gen_index.py')], capture_output=True, text=True).stdout
    ip = os.path.join(RAIZ, 'SKILLS_INDEX.txt')
    if not os.path.exists(ip) or open(ip, encoding='utf-8').read() != idx:
        errores.append('SKILLS_INDEX.txt desactualizado: python3 tools/gen_index.py > SKILLS_INDEX.txt')
    r = subprocess.run([sys.executable, os.path.join(RAIZ, 'tools', 'secretscan.py'), RAIZ], capture_output=True, text=True)
    if r.returncode: errores.append(r.stdout.strip())
    if errores:
        print('ERRORES:'); [print(' -', e) for e in errores]; sys.exit(1)
    print('OK: stack-generico cumple las reglas')
if __name__ == '__main__': main()
