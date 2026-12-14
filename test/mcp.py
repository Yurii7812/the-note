"""MCP structure operations against temporary notes; no personal vault access."""
import importlib.machinery
import importlib.util
import json
import re
import os
from pathlib import Path
import tempfile

ROOT = Path(__file__).resolve().parents[1]
loader = importlib.machinery.SourceFileLoader('mcp_server', str(ROOT / 'bin/the-note-mcp'))
spec = importlib.util.spec_from_loader(loader.name, loader)
m = importlib.util.module_from_spec(spec)
loader.exec_module(m)


def run():
    with tempfile.TemporaryDirectory() as temp:
        os.environ['THE_NOTE_VAULT'] = temp
        os.environ['THE_NOTE_MCP_APPENDS'] = os.path.join(temp, '.appends.json')   # 本物の状態に触らない
        p = Path(temp)
        day, middle, group, child = ('20000101000001', '20000101000002',
                                     '20000101000003', '20000101000004')
        def write(i, text):
            (p / (i + '.md')).write_text(text, encoding='utf-8')
        def read(i):
            return (p / (i + '.md')).read_text(encoding='utf-8')
        write('index', '# index\n')
        write(day, '# 2000-01-01\n\n### 旧名\n\n本文\n')
        write(middle, '---\ntype: group\n---\n# 中間\nup:\n[index](index.md)\n\n')
        write(group, f'---\ntype: group\n---\n# 分類\nup:\n[中間]({middle}.md)\n\n')
        write(child, f'# 参照\n\n[旧名]({day}.md#旧名)\n')
        m.tn.rebuild(temp)
        m.t_set_mark_groups({'id': day, 'mark': '旧名', 'groups': [group]})
        assert f'({day}.md#旧名)' in read(group)
        assert f'[中間/分類]({group}.md)' in read(day)
        os.makedirs(p / '.the-note', exist_ok=True)
        (p / '.the-note' / 'auto-names.json').write_text(json.dumps({f'{day}#旧名': '旧名'}), encoding='utf-8')
        assert '自動の名前' in m.t_read_note({'id': day}) and '旧名' in m.t_read_note({'id': day}).split('自動の名前')[1]
        m.t_rename_mark({'id': day, 'mark': '旧名', 'title': '新名'})
        assert '自動の名前' not in m.t_read_note({'id': day}), '付け直したら自動の名前から外す'
        assert f'({day}.md#新名)' in read(group)
        assert f'({day}.md#新名)' in read(child)
        assert '### 新名' in read(day)
        m.t_set_parents({'id': child, 'parents': [day], 'parent_marks': {day: '新名'}})
        assert f'[{"新名"}]({day}.md#新名)' in read(child)
        assert f'({child}.md)' in read(day)
        m.t_rename_note({'id': group, 'title': '分類改名'})
        assert f'[中間/分類改名]({group}.md)' in read(day)
        try:
            m.t_set_parents({'id': middle, 'parents': [group]})
        except ValueError:
            pass
        else:
            raise AssertionError('親子循環が拒否されなかった')
        # 利用者のノートの下に AI のノートを作るときは、印にして結ぶ（本文リンクと down: の重複を作らない）
        try:
            m.t_create_note({'title': '会話', 'body': '要点', 'parents': [day], 'ai_kind': 'まとめ'})
        except ValueError:
            pass
        else:
            raise AssertionError('mark_before なしで利用者のノートの下に作れてしまった')
        m.t_create_note({'title': '会話', 'body': '要点', 'parents': [day], 'ai_kind': 'まとめ', 'mark_before': '本文'})
        made = [x for x in m.tn.load(temp).values() if x.title == '会話 AI'][0]
        assert f'### [会話 AI]({made.id}.md)' in read(day), read(day)
        assert read(day).count(f'({made.id}.md)') == 1, read(day)
        assert f'({day}.md#会話-ai)' in read(made.id), read(made.id)
        m.t_dissolve_group({'id': middle})
        assert not (p / (middle + '.md')).exists()
        assert '[index](index.md)' in read(group)
        assert f'({group}.md)' in read('index')
        assert f'[分類改名]({group}.md)' in read(day)
        assert f'({day}.md#新名)' in read(group)
        assert list((p / '.the-note-backups').glob('*/' + middle + '.md'))
        m.t_set_mark_groups({'id': day, 'mark': '新名', 'groups': []})
        assert f'({day}.md#新名)' not in read(group)
        assert f'({group}.md)' not in read(day)
        assert f'({day}.md#新名)' in read(child)
        m.t_replace_text({'id': day, 'old_text': '本文', 'new_text': '変更', 'explicit_user_request': True})
        assert '変更' in read(day)
        m.t_append_text({'id': day, 'text': '追記', 'explicit_user_request': True})
        assert '追記' in read(day)
        # Linked marks retain the visible anchor; duplicate child and body links are removed.
        target = '20000101000005'
        write(target, f'# まとめ\nfrom:\n[まとめ印]({day}.md#まとめ印)\n\n要点\n')
        m.t_append_text({'id': day, 'text': '追加本文', 'explicit_user_request': True})
        m.t_add_mark({'id': day, 'before': '追加本文', 'text': 'まとめ印'})
        m.t_replace_text({'id': day, 'old_text': '追加本文', 'new_text': f'[まとめ]({target}.md)\n\n追加本文', 'explicit_user_request': True})
        m.t_set_parents({'id': target, 'parents': [day], 'parent_marks': {day: 'まとめ印'}})
        m.t_set_mark_groups({'id': day, 'mark': 'まとめ印', 'groups': [group]})
        m.t_rename_mark({'id': day, 'mark': 'まとめ印', 'title': f'[まとめ]({target}.md)', 'deduplicate': True})
        assert f'### [まとめ]({target}.md)' in read(day)
        assert read(day).count(f'({target}.md)') == 1, read(day)
        assert f'({day}.md#まとめ)' in read(group)
        assert not m.tn.load(temp)[target].parents
        m.t_rename_note({'id': target, 'title': 'まとめ改名'})
        assert f'### [まとめ]({target}.md)' in read(day)
        m.t_rename_mark({'id': day, 'mark': 'まとめ', 'title': '要約'})
        assert f'### [要約]({target}.md)' in read(day)
        assert f'({day}.md#要約)' in read(group)
        # 印を消す: 見出しと関係行・グループからの参照が消え、本文は残る
        m.t_set_mark_groups({'id': day, 'mark': '要約', 'groups': [group]})
        m.t_remove_mark({'id': day, 'mark': '要約', 'explicit_user_request': True})
        assert '要約' not in read(day) and '要約' not in read(group), read(day)
        assert '本文' in read(day) or '変更' in read(day)
        # リンクの # は記号なし・小文字・空白 -（古い形も同じ印を指す）
        assert m.tn.anchor('なぜ？（その、理由）') == 'なぜその理由', m.tn.anchor('なぜ？（その、理由）')
        assert m.tn.anchor('Foo Bar!') == 'foo-bar'
        assert m.tn.anchor_key('なぜ？') == m.tn.anchor_key('なぜ') and m.tn.anchor_key('Foo%20Bar') == m.tn.anchor_key('foo-bar')
        # 添付: 画像を attachments/ に保存し、本文末尾にリンクを足す
        import base64
        r = m.t_attach_file({'id': day, 'filename': '../写真 1.png', 'data': base64.b64encode(b'\x89PNG-test').decode()})
        files = list((p / 'attachments').glob('*'))
        assert len(files) == 1 and files[0].read_bytes() == b'\x89PNG-test' and '..' not in files[0].name, files
        assert files[0].name == '写真_1.png' and '<img src="attachments/%E5%86%99%E7%9C%9F_1.png" width="50%">' in read(day), read(day)
        # 画像を入れるページ: AI は URL を作るだけ。利用者がそのページで画像を送ると、指定の行の下に入る
        import threading, urllib.request
        from http.server import ThreadingHTTPServer
        srv = ThreadingHTTPServer(('127.0.0.1', 0), m.H)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        m.state['local'] = f'http://127.0.0.1:{srv.server_address[1]}/mcp/x'
        r = m.t_image_upload_link({'id': day, 'after': '追記', 'caption': '分身'})
        url = r.split(': ', 1)[1].split()[0]
        assert url.startswith('http://127.0.0.1:') and '/up/' in url, r
        assert '入れる所' in urllib.request.urlopen(url).read().decode()
        req = urllib.request.Request(url, data=b'\x89PNG-up', method='POST', headers={'x-filename': 'a.png'})
        assert urllib.request.urlopen(req).status == 200
        body = read(day).split('\n')
        k = body.index('追記')
        assert body[k + 1].startswith('<img src="attachments/') and body[k + 2] == '分身', body
        try:
            urllib.request.urlopen(url)
            raise AssertionError('2 回目も開けた')
        except urllib.error.HTTPError as e:
            assert e.code == 404
        srv.shutdown()
        # 全文書き換え
        m.t_write_note({'id': child, 'content': '# 参照\n\n書き換え\n'})
        assert '書き換え' in read(child) and list((p / '.the-note-backups').glob('*/' + child + '.md'))
        assert not m.tn.load(temp)[day].lines[0].startswith('###')
        m.t_archive_note({'id': group, 'explicit_user_request': True})
        assert not (p / (group + '.md')).exists()
        assert '変更' in read(day)
        # マニュアルを読んでいない・更新されたら、他の道具は断られる
        # 今日のジャーナル: 無ければ AI 属性の無い通常ノートを日記グループの下に作る。2回目は同じノート
        import datetime
        today = datetime.date.today().strftime('%Y-%m-%d')
        m.t_journal({'text': 'メモ1'})
        m.t_journal({'text': 'メモ2'})
        dayfiles = [f for f in p.glob('*.md') if re.sub(r'(?m)^created: .*\n', '', f.read_text(encoding='utf-8')).startswith('---\ndiary: ' + today + '\n---\n# ' + today + '\n')]
        assert len(dayfiles) == 1, dayfiles
        body = dayfiles[0].read_text(encoding='utf-8')
        # 題を変えても同じ日記に書く
        dayfiles[0].write_text(body.replace('# ' + today + '\n', '# 題を変えた日\n'), encoding='utf-8')
        m.t_journal({'text': 'メモ3'})
        assert 'メモ3' in dayfiles[0].read_text(encoding='utf-8'), dayfiles[0].read_text(encoding='utf-8')
        assert len([f for f in p.glob('*.md') if 'diary: ' + today in f.read_text(encoding='utf-8')]) == 1
        assert 'ai:' not in body and 'メモ1\n---\nメモ2' in body.replace('\n\n', '\n'), body
        # 前に書き足した文章が（古い内容での上書きで）消えていたら、追記を止めて知らせる
        cur = dayfiles[0].read_text(encoding='utf-8')
        # 少し直しただけなら止めない
        m.t_journal({'text': '長い追記の一行目\n二行目'})
        dayfiles[0].write_text(dayfiles[0].read_text(encoding='utf-8').replace('二行目', '二行目（直した）'), encoding='utf-8')
        m.t_journal({'text': 'メモ3'})
        cur = dayfiles[0].read_text(encoding='utf-8')
        dayfiles[0].write_text(cur.replace('メモ3', '').replace('長い追記の一行目', ''), encoding='utf-8')
        try:
            m.t_journal({'text': 'メモ4'})
            raise AssertionError('消えたのに追記した')
        except ValueError as e:
            assert '消えて' in str(e) and 'メモ3' in str(e), e
        assert 'メモ4' not in dayfiles[0].read_text(encoding='utf-8')
        m.t_journal({'text': 'メモ3\nメモ4', 'force': True})
        assert 'メモ4' in dayfiles[0].read_text(encoding='utf-8')
        # 控えは 2 週間で消える
        old = p / '.the-note-backups' / 'mcp-20000101-000000-000000'
        old.mkdir(parents=True)
        os.utime(old, (0, 0))
        m.t_journal({'text': 'メモ5'})
        assert not old.exists() and list((p / '.the-note-backups').glob('mcp-*'))
        assert 'up:' in body and '日記' in body, body
        def call(name, client):
            r = m.rpc({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/call', 'params': {'name': name, 'arguments': {}}}, client)
            return r['result'].get('isError', False)
        assert call('status', 'A'), '未読なのに通った'
        assert not call('read_manual', 'A')
        assert not call('status', 'A'), '読んだのに断られた'
        assert call('status', 'B'), '別の接続は読んでいない'
        write('20000101000077', '# AI向けマニュアル\n\nルール1\n')
        assert call('status', 'A'), 'マニュアルが変わったのに通った'
        assert not call('read_manual', 'A') and not call('status', 'A')
        # AI に許すこと（gh のホーム。はじめは「書くまで」: 分類・印は断る）
        def call2(name, args):
            r = m.rpc({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/call', 'params': {'name': name, 'arguments': args}}, 'A')
            return r['result']
        r = call2('add_parents', {'id': child, 'parents': [middle]})
        assert r.get('isError') and '許されていません' in r['content'][0]['text'], r
        assert not call2('append_text', {'id': day, 'text': 'ok', 'explicit_user_request': True}).get('isError')
        (p / '.the-note').mkdir(exist_ok=True)
        (p / '.the-note' / 'settings.json').write_text('{"ai": "read"}', encoding='utf-8')
        assert call2('append_text', {'id': day, 'text': 'ng', 'explicit_user_request': True}).get('isError')
        assert not call2('status', {}).get('isError')
        # マニュアルを選ぶ
        write('20000101000078', '# 別の決まり\n\nルール2\n')
        (p / '.the-note' / 'settings.json').write_text('{"ai": "all", "manual": "20000101000078"}', encoding='utf-8')
        t = call2('read_manual', {})['content'][0]['text']
        assert 'ルール2' in t and 'ルール1' not in t and 'すべて' in t, t
        r = call2('add_parents', {'id': child, 'parents': [middle]}); assert '許されていません' not in r['content'][0]['text'], r
    print('mcp: ok')


if __name__ == '__main__':
    run()
