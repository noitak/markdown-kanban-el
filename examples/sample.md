# Kanban

Sample board for trying `M-x markdown-kanban-open` in Emacs.

## Backlog

- [ ] Draft a field report screenshot for the README
  - owner: Togusa
  - tags: docs, polish
  - notes:
    - Show enough of the board to make the operator flow obvious
- [ ] Expand the `markdown-kanban-column-width` customization notes
  - owner: Ishikawa
  - tags: customize

## Todo

- [ ] Improve parser diagnostics for malformed mission logs
  - owner: Paz
  - due: 2026-07-20
  - notes:
    - Make the missing `##` column message clear under pressure
- [ ] Handle empty card titles during rapid task entry
  - owner: Batou
  - tags: ux

## Doing

- [ ] Run a manual board check from the operations room
  - owner: Saito
  - notes:
    - Use `h` / `l` to move cards across columns
    - Use `j` / `k` to reorder cards
    - Use `RET` to jump back to the source Markdown position

## Review

- [ ] Review ERT cases before the next cyberbrain dive
  - owner: Motoko Kusanagi
  - tags: test

## Done

- [x] Archive the board spec in `docs/spec.md`
  - owner: Borma
  - completed: 2026-07-08
- [x] Decide the basic Markdown board format
  - owner: Motoko Kusanagi
  - completed: 2026-07-08
