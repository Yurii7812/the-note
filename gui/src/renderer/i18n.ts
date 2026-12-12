// 画面の文言（日本語と英語）。ファイルの中の from: up: などの語は訳さない（データの互換のため）
const ja = {
  back: '戻る', forward: '進む', diary: '今日の日記', index: 'Index', search: '探す',
  split: '区切る', name: '名前', link: 'リンク', classify: '分類', newNote: '新しいノート', attach: '添付',
  saved: '保存済み', saving: '保存中…', tidying: '整えています…', error: '保存できませんでした',
  noBack: 'これより前はありません', noForward: 'これより先はありません',
  gMenu: 'Ctrl+G のあとに押す文字', later: 'まだ GUI にありません（Vim では使えます）',
  askName: 'このブロックの名前（空のまま Enter で最初の文）', hasName: 'もう名前があります。名前の行をそのまま直せます',
  rel_from: '元のノート', rel_up: '入っているグループ', rel_backlinks: 'ここへのリンク', rel_group: '下のグループ',
  rel_note: '入っているノート', rel_down: '下の一覧', rel_context: '前後',
  cancel: 'Esc でやめる',
  askTitle: '新しいノートの題',
  fDecide: '決める（空なら最初の文）', fStop: 'やめる', fMove: '元のグループから抜く ⇔ 残す', fInto: '中へ', fUp: '上へ',
  fInner: '中身', fPick: '選ぶ', fScope: '範囲', fUnc: '未分類', fName: '名前', fMoving: '元から抜く', fPicked: '選択',
  fDone: 'グループに入れました',
}
const en: typeof ja = {
  back: 'Back', forward: 'Forward', diary: "Today's diary", index: 'Index', search: 'Search',
  split: 'Split', name: 'Name', link: 'Link', classify: 'Group', newNote: 'New note', attach: 'Attach',
  saved: 'Saved', saving: 'Saving…', tidying: 'Updating links…', error: 'Could not save',
  noBack: 'Nothing further back', noForward: 'Nothing further forward',
  gMenu: 'Keys after Ctrl+G', later: 'Not in the GUI yet (available in Vim)',
  askName: 'Name for this block (Enter with nothing = first sentence)', hasName: 'This block already has a name. Edit the name line directly',
  rel_from: 'Source note', rel_up: 'In groups', rel_backlinks: 'Links to here', rel_group: 'Subgroups',
  rel_note: 'Notes in this group', rel_down: 'Below', rel_context: 'Context',
  cancel: 'Esc to cancel',
  askTitle: 'Title of the new note',
  fDecide: 'Decide (empty = first sentence)', fStop: 'Cancel', fMove: 'Remove from other groups ⇔ keep', fInto: 'Into', fUp: 'Up',
  fInner: 'Contents', fPick: 'Pick', fScope: 'Scope', fUnc: 'Unsorted', fName: 'Name', fMoving: 'move', fPicked: 'Picked',
  fDone: 'Added to the group',
}
export type Strings = typeof ja
export let T: Strings = ja
export function setLang(locale: string) { T = /^ja/.test(locale) ? ja : en }
