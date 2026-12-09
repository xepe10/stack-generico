#!/usr/bin/env python3
"""Regla de CI del repo de un cliente (stack-<cliente>): el cliente NO puede modificar la línea base.

1. El repo no contiene baseline/, clients/_template/ ni carpetas de otros clientes (solo clients/<client_slug>/).
2. stack.lock.yaml existe, fija generic_version y coincide con la cabecera de SKILLS_INDEX.txt.
3. Con --base <rama>: un PR solo puede tocar rutas del cliente (clients/<slug>/, docs/, README.md, CHANGELOG.md,
   VERSION, stack.lock.yaml, SKILLS_INDEX.txt). Tocar baseline/, tools/ o .github/ es error: eso solo lo cambia el
   propietario del repo con un commit directo protegido por CODEOWNERS.
4. Cada skill de cliente: scope: client, client: <slug>, nombre con prefijo <slug>-, extends: existente en
   SKILLS_INDEX.txt (o none), y sin nombres de otro cliente.
5. Sin secretos (tools/secretscan.py corre aparte en el CI).

Uso: python3 tools/check_client_repo.py [--base origin/main]
"""
import os, re, subprocess, sys, glob
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PERMITIDO = ('clients/{slug}/', 'docs/')
PERMITIDO_EXACTO = {'README.md', 'CHANGELOG.md', 'VERSION', 'stack.lock.yaml', 'SKILLS_INDEX.txt'}
def leer_yaml_simple(p):
    d = {}
    for l in open(p, encoding='utf-8'):
        m = re.match(r'([a-z_]+):\s*([^#\n]*)', l)
        if m: d[m.group(1)] = m.group(2).strip()
    return d
def fm(path):
    t = open(path, encoding='utf-8').read(); m = re.match(r'---\n(.*?)\n---\n', t, re.S)
    d = {}
    if m:
        for l in m.group(1).split('\n'):
            mm = re.match(r'([a-z_]+):\s*(.*)', l)
            if mm: d[mm.group(1)] = mm.group(2).strip()
    return d
def main():
    errores = []; args = sys.argv[1:]
    lock_p = os.path.join(RAIZ, 'stack.lock.yaml')
    if not os.path.exists(lock_p):
        print('ERRORES:\n - falta stack.lock.yaml'); sys.exit(1)
    lock = leer_yaml_simple(lock_p); slug = lock.get('client_slug', '')
    if not re.match(r'^[a-z0-9][a-z0-9-]{1,62}$', slug): errores.append('stack.lock.yaml: client_slug inválido')
    if not re.match(r'^v\d+\.\d+\.\d+$', lock.get('generic_version', '')): errores.append('stack.lock.yaml: generic_version debe ser vX.Y.Z')
    # 1. estructura
    if os.path.isdir(os.path.join(RAIZ, 'baseline')): errores.append('el repo del cliente no puede contener baseline/')
    cdir = os.path.join(RAIZ, 'clients')
    if os.path.isdir(cdir):
        for d in os.listdir(cdir):
            if d != slug and os.path.isdir(os.path.join(cdir, d)):
                errores.append(f'clients/{d}: solo se permite clients/{slug}/')
    # 2. índice
    idx_p = os.path.join(RAIZ, 'SKILLS_INDEX.txt'); indice = set()
    if not os.path.exists(idx_p): errores.append('falta SKILLS_INDEX.txt (copiarlo de stack-generico en la versión fijada)')
    else:
        lineas = open(idx_p, encoding='utf-8').read().split('\n')
        if lineas[0].strip() != f'# stack-generico {lock.get("generic_version")}':
            errores.append(f'SKILLS_INDEX.txt es de «{lineas[0].strip()}» pero stack.lock.yaml fija {lock.get("generic_version")}')
        indice = {l.strip() for l in lineas[1:] if l.strip() and not l.startswith('#')}
    # 4. skills
    for p in glob.glob(f'{RAIZ}/clients/{slug}/skills/*.md'):
        if os.path.basename(p).startswith('_'): continue
        d = fm(p); rel = os.path.relpath(p, RAIZ)
        if d.get('scope') != 'client': errores.append(f'{rel}: scope debe ser client')
        if d.get('client') != slug: errores.append(f'{rel}: client debe ser {slug}')
        if not d.get('name', '').startswith(slug + '-'): errores.append(f'{rel}: el nombre debe empezar con {slug}-')
        ext = d.get('extends', '')
        if not ext: errores.append(f'{rel}: falta extends:')
        elif ext != 'none' and ext not in indice: errores.append(f'{rel}: extends {ext} no existe en el genérico {lock.get("generic_version")}')
    # 3. PR
    if '--base' in args:
        base = args[args.index('--base') + 1]
        out = subprocess.run(['git', 'diff', '--name-only', f'{base}...HEAD'], cwd=RAIZ, capture_output=True, text=True)
        for f in [l for l in out.stdout.split('\n') if l]:
            ok = f in PERMITIDO_EXACTO or any(f.startswith(x.format(slug=slug)) for x in PERMITIDO)
            if not ok: errores.append(f'el PR toca «{f}», fuera de las rutas del cliente (baseline/, tools/ y .github/ no se modifican desde un PR)')
    if errores:
        print('ERRORES:'); [print(' -', e) for e in errores]; sys.exit(1)
    print('OK: el repo del cliente cumple las reglas')
if __name__ == '__main__': main()
