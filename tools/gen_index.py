#!/usr/bin/env python3
"""Genera SKILLS_INDEX.txt: lista de skills genéricos (nombre de archivo sin .md) con la versión del repo.
Sirve para validar los `extends:` de los skills de cada cliente contra la versión de la línea base.
Uso: python3 tools/gen_index.py > SKILLS_INDEX.txt
"""
import os, glob
raiz = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
version = open(os.path.join(raiz, 'VERSION')).read().strip()
print(f'# stack-generico v{version}')
for n in sorted({os.path.basename(p)[:-3] for p in glob.glob(f'{raiz}/baseline/**/skills/*.md', recursive=True)}):
    print(n)
