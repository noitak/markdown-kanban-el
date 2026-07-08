# Kanban

Emacs で `M-x markdown-kanban-open` を試すためのサンプルボードです。

## Backlog

- [ ] README にスクリーンショットを追加する
  - owner: taku
  - tags: docs, polish
  - notes:
    - MVP の操作感が伝わる画像を用意する
- [ ] `markdown-kanban-column-width` の説明を詳しくする
  - owner: taku
  - tags: customize

## Todo

- [ ] パーサのエラー表示を改善する
  - owner: taku
  - due: 2026-07-20
  - notes:
    - `##` がない場合のメッセージを親切にする
- [ ] カード追加時の空タイトルを扱う
  - owner: taku
  - tags: ux

## Doing

- [ ] Kanban バッファの手動確認をする
  - owner: taku
  - notes:
    - `h` / `l` で列移動
    - `j` / `k` で上下移動
    - `RET` で元 Markdown 位置へジャンプ

## Review

- [ ] ERT テストケースを見直す
  - owner: taku
  - tags: test

## Done

- [x] MVP 仕様を `docs/spec.md` に保存する
  - owner: taku
  - completed: 2026-07-08
- [x] Markdown の基本フォーマットを決める
  - owner: taku
  - completed: 2026-07-08
