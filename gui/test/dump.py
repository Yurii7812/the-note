"""試験用: Python 版で読んだ結果を JSON で出す（TS 版とくらべる）。使い方: python3 test/dump.py フォルダ"""
import json, os, sys
root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(root, 'bin'))
import importlib.machinery, importlib.util
import thenote as tn
loader = importlib.machinery.SourceFileLoader('browse', os.path.join(root, 'bin', 'the-note-browse'))
spec = importlib.util.spec_from_loader('browse', loader)
br = importlib.util.module_from_spec(spec)
sys.argv = ['the-note-browse']
loader.exec_module(br)
out = {}
for i, n in tn.load(sys.argv_dir if False else os.environ['DUMP_DIR']).items():
    bs = br.blocks_of(n)
    out[i] = {'title': n.title, 'yaml': n.yaml, 'parents': n.parents, 'head': list(n.head), 'body': n.body,
              'isGroup': n.is_group, 'tail': tn.tail_start(n.lines), 'down': tn.down_lines(n.lines),
              'back': tn.back_lines(n.lines),
              'blocks': [{'k': b['k'], 'name': b['name'], 'lines': [list(x) for x in b['lines']],
                          'lo': b['lo'], 'hi': b['hi'], 'key': br.block_key(b)} for b in bs]}
print(json.dumps(out, ensure_ascii=False))
