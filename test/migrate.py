"""Offline fixture for the journal migration (never uses the user's vault)."""
import importlib.machinery
import importlib.util
from pathlib import Path
import sys
import tempfile

BIN = Path(__file__).resolve().parents[1] / 'bin'
sys.path.insert(0, str(BIN))
import thenote as tn
loader = importlib.machinery.SourceFileLoader('migrate', str(BIN / 'the-note-migrate'))
spec = importlib.util.spec_from_loader(loader.name, loader)
mod = importlib.util.module_from_spec(spec)
loader.exec_module(mod)

with tempfile.TemporaryDirectory() as tmp:
    v = Path(tmp)
    data = {
        'index': '# index\n\n',
        '20261210000001': '---\ntype: group\n---\n# 日記\ngroup:\n[index](index.md)\n\n',
        '20261210000002': '# 2026-12-10\ngroup:\n[日記](20261210000001.md)\n\n既存の日付本文\n',
        '20261210000003': '# 2026-12-10-ジャーナリング\ncontext:\n[2026-12-10](20261210000002.md)\n\n### 元の印\n\nジャーナル本文\n\n[旧ノート](20261210000005.md)\n',
        '20261210000004': '---\ntype: group\n---\n# PKM\ngroup:\n[index](index.md)\n\ndown:\n[元の印](20261210000003.md#元の印)\n[旧ノート](20261210000005.md)\n',
        '20261210000005': '# 旧ノート\ngroup:\n[PKM](20261210000004.md)\n\n旧本文\n',
        '20261210000006': '# AI向けマニュアル\ngroup:\n[index](index.md)\n\nマニュアル本文\n',
        '20261210000007': '---\nai: まとめ\n---\n# PKMのまとめ AI\ngroup:\n[PKM](20261210000004.md)\n\nAIの原文\n',
    }
    for i, body in data.items():
        (v / (i + '.md')).write_text(body, encoding='utf-8')
    redirects = mod.migrate(v)
    notes = tn.load(str(v))
    day = notes['20261210000002']
    group = notes['20261210000004']
    assert redirects['20261210000003'] == (day.id, None)
    assert redirects['20261210000005'] == (day.id, '旧ノート')
    assert 'ジャーナル本文' in day.lines and '旧本文' in day.lines
    assert '既存の日付本文' in day.lines and '### 旧ノート' in day.lines
    assert f'[旧ノート]({day.id}.md#旧ノート)' in day.lines
    assert f'[元の印]({day.id}.md#元の印)' in group.lines
    assert f'[旧ノート]({day.id}.md#旧ノート)' in group.lines
    assert 'index' not in notes['20261210000006'].parents
    assert 'マニュアル本文' in notes['20261210000006'].lines
    assert 'AIの原文' in notes['20261210000007'].lines
    assert f'[PKMのまとめ AI](20261210000007.md)' in day.lines
    assert any(notes[p].title == 'トピックインデックス' for p in group.parents)
    assert not (v / '20261210000005.md').exists()
    assert mod.migrate(v) == {}
print('ok')
