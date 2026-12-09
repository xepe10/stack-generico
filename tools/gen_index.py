#!/usr/bin/env python3
"""Genera SKILLS_INDEX.txt: lista de skills genéricos (nombre de archivo sin .md) con la versión del repo.
Los repos de cliente copian este archivo junto con stack.lock.yaml para validar `extends:` sin acceso a este repo.
Uso: python3 tools/gen_index.py > SKILLS_INDEX.txt
"""
import os, glob
raiz = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
version = open(os.path.join(raiz, 'VERSION')).read().strip()
print(f'# stack-generico v{version}')
for n in sorted({os.path.basename(p)[:-3] for p in glob.glob(f'{raiz}/baseline/**/skills/*.md', recursive=True)}):
    print(n)
