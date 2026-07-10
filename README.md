# markdown-kanban.el

`markdown-kanban.el` is a keyboard-first Kanban board for Emacs backed by a single Markdown page.

The Markdown buffer is the source of truth. The Kanban buffer is a focused board view for moving, adding, editing, deleting, saving, and reloading cards.

## Markdown Format

```markdown
# Kanban

## Todo

- [ ] Write parser
  - owner: Togusa
  - due: 2026-07-20

## Doing

- [ ] Build board buffer

## Done

- [x] Decide storage format
```

In this format:

- `##` headings are columns.
- Direct child checklist items are cards.
- Indented child lines are preserved as card details.
- Card checkbox state is preserved when writing Markdown.
- Completing a card writes `[x]` and adds a `completed: YYYY-MM-DD` detail.
- `c` completes a card in place; `C` completes it and moves it to `Done`.

## Installation

The package is not published to MELPA yet. Use it from a local checkout.

Clone or place this repository somewhere on your machine, then add it to
`load-path` from your Emacs configuration:

```elisp
(add-to-list 'load-path "/path/to/markdown-kanban-el")
(require 'markdown-kanban)
```

For a one-off trial with this checkout:

```sh
cd /path/to/markdown-kanban-el
emacs -Q -L .
```

Then evaluate this in Emacs:

```elisp
(require 'markdown-kanban)
```

## Try The Sample

Open the included sample board:

```text
C-x C-f /path/to/markdown-kanban-el/examples/sample.md RET
```

Then open the Kanban view:

```text
M-x markdown-kanban-open RET
```

The Kanban buffer opens as a separate board view backed by `examples/sample.md`.

## Usage

Open a Markdown file that follows this format, then run:

```text
M-x markdown-kanban-open RET
```

If the current buffer is empty, `markdown-kanban-open` asks whether to insert a
default `Todo / Doing / Done` board template.

If you want to always open the same Markdown file without changing package
behavior, define a small wrapper in your Emacs configuration:

```elisp
(defun my-markdown-kanban-open ()
  (interactive)
  (markdown-kanban-open
   (expand-file-name "~/.local/share/kanban.md")))
```

Bind that command wherever you like, for example:

```elisp
(global-set-key (kbd "C-c k") #'my-markdown-kanban-open)
```

Board operations update the backing Markdown buffer immediately. By default
they do not automatically write the file to disk; save with `s` in the Kanban
buffer or with normal Emacs save commands such as `C-x C-s`.

If you want idle-time saves after board edits, set
`markdown-kanban-auto-save` to non-`nil`. Customize
`markdown-kanban-auto-save-idle-delay` to change the idle delay.

Columns expand to fill the current Kanban window by default. Customize
`markdown-kanban-column-width` to change the minimum column width, or set
`markdown-kanban-fit-window-width` to `nil` to keep columns fixed-width.

Key bindings in the board buffer:

| Key | Action |
| --- | --- |
| `C-n` / `C-p` | Select next or previous card |
| `TAB` / `S-TAB` | Select next or previous column |
| `h` / `l` | Move card left or right |
| `j` / `k` | Move card down or up |
| `a` | Add card |
| `c` | Complete card |
| `C` | Complete card and move it to Done |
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

See [docs/spec.md](docs/spec.md) for the current format and behavior specification.
