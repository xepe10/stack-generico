#!/usr/bin/env python3
"""Escaneo simple de secretos (llaves, tokens, contraseñas) en archivos de texto del repo.
Uso: python3 tools/secretscan.py [ruta ...]   (sin rutas: todos los archivos versionables)
Sale con código 1 si encuentra algo sospechoso. Los marcadores de posición (PENDIENTE, <...>, {...}, vault_ref) se ignoran.
"""
import os, re, sys
PATRONES = [
    ('llave privada', re.compile(r'-----BEGIN [A-Z ]*PRIVATE KEY-----')),
    ('token de GitHub', re.compile(r'\b(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{30,}\b|\bgithub_pat_[A-Za-z0-9_]{30,}\b')),
    ('llave estilo sk-', re.compile(r'\bsk-[A-Za-z0-9_-]{20,}\b')),
    ('llave AWS', re.compile(r'\bAKIA[0-9A-Z]{16}\b')),
    ('token de Slack', re.compile(r'\bxox[baprs]-[A-Za-z0-9-]{10,}\b')),
    ('JWT', re.compile(r'\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b')),
    ('cadena de conexión con contraseña', re.compile(r'\b[a-z]+://[^\s:/@]+:[^\s:/@<{]{4,}@[^\s]+')),
    ('credencial asignada', re.compile(r'(?i)\b(api[_-]?key|apikey|secret|token|password|passwd|contrase[ñn]a|authorization)\b["\']?\s*[:=]\s*["\']?([A-Za-z0-9/+_=.\-]{12,})')),
]
IGNORAR_VALOR = re.compile(r'(?i)^(pendiente|vault|<|\{|none|null|true|false|\$|\*|x{4,}|\.{3})')
EXT_OK = {'.md', '.sql', '.yaml', '.yml', '.json', '.csv', '.txt', '.py', '.sh', '.mmd', '.template', '.toml', '.cfg', '.ini', ''}
def archivos(rutas):
    for r in rutas:
        if os.path.isfile(r): yield r; continue
        for d, ds, fs in os.walk(r):
            ds[:] = [x for x in ds if x not in ('.git', '__pycache__')]
            for f in fs: yield os.path.join(d, f)
def main():
    raiz = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    rutas = sys.argv[1:] or [raiz]
    hallazgos = []
    for p in archivos(rutas):
        if os.path.splitext(p)[1].lower() not in EXT_OK or p.endswith('.png'): continue
        if os.path.basename(p) in ('secretscan.py',): continue
        try: texto = open(p, encoding='utf-8').read()
        except Exception: continue
        for n, linea in enumerate(texto.split('\n'), 1):
            for nombre, rx in PATRONES:
                m = rx.search(linea)
                if not m: continue
                if nombre == 'credencial asignada' and IGNORAR_VALOR.match(m.group(2)): continue
                hallazgos.append(f'{os.path.relpath(p, raiz)}:{n}: {nombre}')
    if hallazgos:
        print('POSIBLES SECRETOS:'); [print(' -', h) for h in hallazgos]; sys.exit(1)
    print('OK: sin secretos evidentes')
if __name__ == '__main__': main()
