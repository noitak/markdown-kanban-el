# markdown-kanban.el Specification

## Goal

Provide a keyboard-first Kanban board for Emacs whose source of truth is a single Markdown page.

The package should let users keep their data as readable Markdown while offering a dedicated board buffer for everyday Kanban operations.

## Markdown Format

The package currently supports a deliberately limited Markdown shape.

```markdown
# Kanban

## Todo

- [ ] Write parser
  - owner: taku
  - due: 2026-07-20
  - notes:
    - Keep the format intentionally small

## Doing

- [ ] Build board buffer

## Done

- [x] Decide storage format
```

Rules:

- A single Markdown page is the source of truth.
- `##` headings are Kanban columns.
- All `##` headings in the file are treated as columns.
- Cards are checklist items directly under a column: `- [ ] title` or `- [x] title`.
- Card details are the indented child lines below a card.
- Card detail lines are preserved as raw Markdown.
- Card titles may contain Markdown syntax, but the package treats titles as plain strings and does not parse inline Markdown.
- Card checkbox state is preserved when writing Markdown.
- Completing a card writes `[x]` and adds a `completed: YYYY-MM-DD` detail.
- A card can be completed in place or completed and moved to `Done`.
- Non-column prose may exist, but users should avoid `##` headings unless they intend them to become columns.

## Board UI

The main interaction surface is a dedicated Kanban buffer opened from a Markdown buffer.

The board buffer:

- Displays columns horizontally.
- Uses fixed-width columns.
- Allows horizontal scrolling when columns exceed the window width.
- Shows card titles as plain text.
- Uses keyboard operation as the primary interaction model.
- Does not support drag-and-drop.

The column width should be customizable, for example via `markdown-kanban-column-width`.

## Entry Point

The primary command is:

```elisp
M-x markdown-kanban-open
```

Expected behavior:

- If called from a Markdown Kanban buffer, open a dedicated Kanban buffer backed by that buffer.
- If called when no suitable file buffer is active, prompt for a file.
- If the source buffer is empty, ask before inserting a default board template:

```markdown
# Kanban

## Todo

## Doing

## Done
```

## Keyboard Operations

Board commands:

- `C-n` / `C-p`: move selection to next or previous card.
- `h` / `l`: move selected card to the previous or next column.
- `j` / `k`: move selected card down or up within the current column.
- `a`: add a card.
- `c`: complete the selected card without moving it to another column.
- `C`: complete the selected card and move it to the `Done` column.
- `e`: edit the selected card title.
- `d`: delete the selected card after confirmation.
- `g`: reload board state from the Markdown buffer.
- `s`: save the source Markdown buffer.
- `RET`: jump to the selected card's source location in the Markdown buffer.

Card insertion behavior:

- If a card is selected, insert the new card below it.
- If no card is selected, insert the card at the end of the current column.

Deletion behavior:

- `d` asks for confirmation.
- Deleting a card deletes its indented detail lines too.

Completion behavior:

- `c` marks the selected card as `[x]`.
- `c` appends `  - completed: YYYY-MM-DD` to the selected card details.
- The date uses the local date from the Emacs runtime.
- Existing `completed:` details are preserved and not overwritten.
- Completing a card does not move it to another column.
- `C` performs the same completion update and moves the card to the first `Done` column.
- `C` signals an error without changing the board if no `Done` column exists.

## Editing And Persistence

The Markdown buffer remains the source of truth.

Persistence rules:

- Board operations immediately update the backing Markdown buffer.
- Board operations do not automatically write to disk unless `markdown-kanban-auto-save` is enabled.
- Disk writes happen through normal Emacs save behavior, or via `s` in the Kanban buffer.
- Undo is handled by the backing Markdown buffer's normal undo history.
- The package does not maintain a separate Kanban operation undo stack.

Synchronization rules:

- Changes made in the Kanban buffer immediately update the Markdown buffer.
- Changes made directly in the Markdown buffer are reflected when returning to the Kanban buffer.
- Board operations reload the Markdown buffer first when it changed since the previous reload.
- Users can press `g` to reload from Markdown at any time.

## Parser And Writer Scope

The parser should prioritize predictable behavior over general Markdown completeness.

The current implementation should support:

- Reading `##` headings as columns.
- Reading direct child checklist items as cards.
- Associating indented lines below a card as raw card details.
- Preserving column order.
- Preserving card order.
- Preserving detail lines when cards move.
- Preserving each card's checklist state.
- Completing a card by setting `[x]` and appending a completion date.

The current implementation does not need to support:

- Full Markdown parsing.
- Rendering inline Markdown in card titles.
- Editing card details from the Kanban buffer.
- Treating some `##` headings as non-Kanban sections.
- Automatically tracking direct edits in the source Markdown buffer.

## Dependencies

The package should use only Emacs standard libraries.

Acceptable standard libraries include:

- `cl-lib`
- `subr-x`

The package should not require `markdown-mode`, though it should coexist naturally with Markdown buffers using it.

## Tests

Use ERT for data transformation tests.

Initial test coverage should focus on:

- Parsing `##` headings as columns.
- Parsing `- [ ]` and `- [x]` lines as cards.
- Attaching indented detail lines to the preceding card.
- Moving cards while preserving detail lines.
- Preserving card checkbox state.
- Completing cards without overwriting an existing `completed:` detail.
- Completing and moving cards to `Done`.
- Writing Markdown while preserving column order and card order.

Kanban buffer rendering and key behavior may be verified manually.

## Repository Shape

The initial repository should contain:

- `markdown-kanban.el`
- `test/markdown-kanban-test.el`
- `README.md`
- `LICENSE`
- `docs/spec.md`

The package should be structured so it can become publishable later, but MELPA recipe setup and CI are currently out of scope.

## Deferred Work

Potential future work:

- Dedicated card detail editor.
- Kanban-local undo command.
- Automatic refresh when the Markdown buffer changes.
- Configurable column detection instead of treating all `##` headings as columns.
- Rich rendering of inline Markdown in card titles.
- MELPA recipe and CI.
