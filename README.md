# markdown-kanban.el

`markdown-kanban.el` is a keyboard-first Kanban board for Emacs backed by a single Markdown page.

The Markdown buffer is the source of truth. The Kanban buffer is a focused board view for moving, adding, editing, deleting, saving, and reloading cards.

## MVP Format

```markdown
# Kanban

## Todo

- [ ] Write parser
  - owner: taku
  - due: 2026-07-20

## Doing

- [ ] Build board buffer

## Done

- [x] Decide storage format
```

In the MVP:

- `##` headings are columns.
- Direct child checklist items are cards.
- Indented child lines are preserved as card details.
- The `Done` column writes cards as `[x]`.
- Other columns write cards as `[ ]`.

## Usage

Load the file, open a Markdown board, then run:

```elisp
M-x markdown-kanban-open
```

Key bindings in the board buffer:

| Key | Action |
| --- | --- |
| `n` / `p` | Select next or previous card |
| `TAB` / `S-TAB` | Select next or previous column |
| `h` / `l` | Move card left or right |
| `j` / `k` | Move card down or up |
| `a` | Add card |
| `e` | Edit card title |
| `d` | Delete card after confirmation |
| `g` | Reload from Markdown buffer |
| `s` | Save Markdown buffer |
| `RET` | Jump to card in Markdown buffer |
| `?` | Show help |

## Development

Run tests with:

```sh
emacs -Q --batch -L . -l test/markdown-kanban-test.el -f ert-run-tests-batch-and-exit
```

See [docs/spec.md](docs/spec.md) for the MVP specification.
