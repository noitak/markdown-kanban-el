;;; markdown-kanban.el --- Keyboard Kanban boards backed by Markdown -*- lexical-binding: t; -*-

;; Copyright (C) 2026

;; Author: Taku Tsunoi
;; Version: 0.1.0
;; Package-Requires: ((emacs "27.1"))
;; Keywords: outlines, convenience, markdown
;; URL: https://github.com/taku-tsunoi/markdown-kanban-el

;; This file is not part of GNU Emacs.

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the MIT License.

;;; Commentary:

;; markdown-kanban.el provides a keyboard-first Kanban view for a single
;; Markdown page.  The Markdown buffer remains the source of truth.

;;; Code:

(require 'cl-lib)
(require 'subr-x)

(defgroup markdown-kanban nil
  "Keyboard Kanban boards backed by Markdown."
  :group 'convenience
  :prefix "markdown-kanban-")

(defcustom markdown-kanban-column-width 24
  "Minimum width used for each Kanban column in the board buffer."
  :type 'integer
  :group 'markdown-kanban)

(defcustom markdown-kanban-fit-window-width t
  "Whether Kanban columns expand to fill the current window width.
When non-nil, `markdown-kanban-column-width' is treated as the
minimum column width.  Columns expand evenly when the current
window is wide enough."
  :type 'boolean
  :group 'markdown-kanban)

(defcustom markdown-kanban-default-template
  "# Kanban\n\n## Todo\n\n## Doing\n\n## Done\n"
  "Template inserted into empty buffers when requested."
  :type 'string
  :group 'markdown-kanban)

(defcustom markdown-kanban-auto-save nil
  "Non-nil means automatically save the backing Markdown file after board edits.
This saves the visited file itself after Emacs has been idle for
`markdown-kanban-auto-save-idle-delay' seconds.  It is separate from
Emacs' built-in auto-save files."
  :type 'boolean
  :group 'markdown-kanban)

(defcustom markdown-kanban-auto-save-idle-delay 1.0
  "Seconds of idle time before automatically saving the backing Markdown file."
  :type 'number
  :group 'markdown-kanban)

(defface markdown-kanban-column-face
  '((t :inherit font-lock-keyword-face :weight bold))
  "Face used for column titles."
  :group 'markdown-kanban)

(defface markdown-kanban-selected-card-face
  '((t :inherit highlight))
  "Face used for the selected card."
  :group 'markdown-kanban)

(cl-defstruct (markdown-kanban-board
               (:constructor markdown-kanban--make-board))
  preamble
  columns)

(cl-defstruct (markdown-kanban-column
               (:constructor markdown-kanban--make-column))
  name
  notes
  cards)

(cl-defstruct (markdown-kanban-card
               (:constructor markdown-kanban--make-card))
  title
  checked
  details)

(defvar-local markdown-kanban--source-buffer nil
  "Markdown buffer backing the current Kanban buffer.")

(defvar-local markdown-kanban--board nil
  "Parsed Kanban board for the current Kanban buffer.")

(defvar-local markdown-kanban--source-modified-tick nil
  "Modification tick of the source buffer when `markdown-kanban--board' was read.")

(defvar-local markdown-kanban--selected-column 0
  "Selected column index in the current Kanban buffer.")

(defvar-local markdown-kanban--selected-card 0
  "Selected card index in the current Kanban buffer.")

(defvar-local markdown-kanban--auto-save-timer nil
  "Per-buffer timer used for auto-saving the backing Markdown buffer.")

(defvar markdown-kanban-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "C-n") #'markdown-kanban-next-card)
    (define-key map (kbd "C-p") #'markdown-kanban-previous-card)
    (define-key map (kbd "h") #'markdown-kanban-move-card-left)
    (define-key map (kbd "l") #'markdown-kanban-move-card-right)
    (define-key map (kbd "j") #'markdown-kanban-move-card-down)
    (define-key map (kbd "k") #'markdown-kanban-move-card-up)
    (define-key map (kbd "TAB") #'markdown-kanban-select-next-column)
    (define-key map (kbd "<backtab>") #'markdown-kanban-select-previous-column)
    (define-key map (kbd "S-TAB") #'markdown-kanban-select-previous-column)
    (define-key map (kbd "a") #'markdown-kanban-add-card)
    (define-key map (kbd "c") #'markdown-kanban-complete-card)
    (define-key map (kbd "C") #'markdown-kanban-complete-card-and-move-to-done)
    (define-key map (kbd "e") #'markdown-kanban-edit-card)
    (define-key map (kbd "d") #'markdown-kanban-delete-card)
    (define-key map (kbd "g") #'markdown-kanban-reload)
    (define-key map (kbd "s") #'markdown-kanban-save)
    (define-key map (kbd "RET") #'markdown-kanban-jump-to-card)
    (define-key map (kbd "?") #'markdown-kanban-help)
    map)
  "Keymap for `markdown-kanban-mode'.")

;;;###autoload
(define-derived-mode markdown-kanban-mode special-mode "Markdown-Kanban"
  "Major mode for a Markdown-backed Kanban board."
  (setq truncate-lines t)
  (setq buffer-read-only t)
  (add-hook 'kill-buffer-hook #'markdown-kanban--cleanup-board-buffer nil t)
  (add-hook 'post-command-hook #'markdown-kanban--refresh-after-source-change
            nil t)
  (add-hook 'post-command-hook #'markdown-kanban--sync-selection-to-point
            nil t))

;;;###autoload
(defun markdown-kanban-open (&optional file)
  "Open a Kanban buffer backed by FILE or the current Markdown buffer."
  (interactive)
  (let ((source (markdown-kanban--source-buffer-for-open file)))
    (with-current-buffer source
      (when (and (= (point-min) (point-max))
                 (y-or-n-p "Initialize empty buffer as Kanban board? "))
        (insert markdown-kanban-default-template)))
    (let ((buffer (get-buffer-create
                   (format "*markdown-kanban: %s*"
                           (or (buffer-file-name source)
                               (buffer-name source))))))
      (with-current-buffer buffer
        (markdown-kanban-mode)
        (setq markdown-kanban--source-buffer source
              markdown-kanban--selected-column 0
              markdown-kanban--selected-card 0)
        (markdown-kanban--reload-from-source)
        (markdown-kanban--render))
      (pop-to-buffer buffer)
      (delete-other-windows))))

(defun markdown-kanban-next-card ()
  "Move selection to the next card."
  (interactive)
  (markdown-kanban--ensure-board-buffer)
  (let ((loc (markdown-kanban--next-card-location 1)))
    (when loc
      (setq markdown-kanban--selected-column (car loc)
            markdown-kanban--selected-card (cdr loc))
      (markdown-kanban--render))))

(defun markdown-kanban-previous-card ()
  "Move selection to the previous card."
  (interactive)
  (markdown-kanban--ensure-board-buffer)
  (let ((loc (markdown-kanban--next-card-location -1)))
    (when loc
      (setq markdown-kanban--selected-column (car loc)
            markdown-kanban--selected-card (cdr loc))
      (markdown-kanban--render))))

(defun markdown-kanban-move-card-left ()
  "Move the selected card to the previous column."
  (interactive)
  (markdown-kanban--move-selected-card-to-column -1))

(defun markdown-kanban-move-card-right ()
  "Move the selected card to the next column."
  (interactive)
  (markdown-kanban--move-selected-card-to-column 1))

(defun markdown-kanban-move-card-down ()
  "Move the selected card down in its column."
  (interactive)
  (markdown-kanban--move-selected-card-within-column 1))

(defun markdown-kanban-move-card-up ()
  "Move the selected card up in its column."
  (interactive)
  (markdown-kanban--move-selected-card-within-column -1))

(defun markdown-kanban-select-next-column ()
  "Move selection to the next column without moving the card."
  (interactive)
  (markdown-kanban--select-column 1))

(defun markdown-kanban-select-previous-column ()
  "Move selection to the previous column without moving the card."
  (interactive)
  (markdown-kanban--select-column -1))

(defun markdown-kanban-help ()
  "Show key bindings for `markdown-kanban-mode'."
  (interactive)
  (with-help-window "*Markdown Kanban Help*"
    (princ (markdown-kanban--help-text))))

(defun markdown-kanban--help-text ()
  "Return help text for `markdown-kanban-mode'."
  (string-join
     '("Markdown Kanban"
     ""
     "Selection"
     "  C-n / C-p    Select next or previous card"
     "  TAB / S-TAB  Select next or previous column"
     "  RET          Jump to card in Markdown buffer"
     ""
     "Editing"
     "  h / l        Move card left or right"
     "  j / k        Move card down or up"
     "  a            Add card"
     "  c            Complete card"
     "  C            Complete card and move it to Done"
     "  e            Edit card title"
     "  d            Delete card after confirmation"
     ""
     "Persistence"
     "  g            Reload from Markdown buffer"
     "  s            Save Markdown buffer"
     "  ?            Show this help"
     "")
   "\n"))

(defun markdown-kanban-add-card (title)
  "Add a new card named TITLE near the current selection."
  (interactive "sCard title: ")
  (markdown-kanban--ensure-board-buffer)
  (setq title (string-trim title))
  (unless (string-empty-p title)
    (let* ((column (markdown-kanban--selected-column-object))
           (cards (markdown-kanban-column-cards column))
           (index (if (markdown-kanban--selected-card-object)
                      (1+ markdown-kanban--selected-card)
                    (length cards)))
           (card (markdown-kanban--make-card
                  :title title
                  :checked nil
                  :details nil)))
      (setf (markdown-kanban-column-cards column)
            (markdown-kanban--insert-at cards index card))
      (setq markdown-kanban--selected-card index)
      (markdown-kanban--commit-and-refresh))))

(defun markdown-kanban-complete-card ()
  "Mark the selected card completed without moving it to another column."
  (interactive)
  (markdown-kanban--ensure-board-buffer)
  (let ((card (markdown-kanban--selected-card-object)))
    (unless card
      (user-error "No card selected"))
    (markdown-kanban--complete-card card)
    (markdown-kanban--commit-and-refresh)))

(defun markdown-kanban-complete-card-and-move-to-done ()
  "Mark the selected card completed and move it to the Done column."
  (interactive)
  (markdown-kanban--ensure-board-buffer)
  (let* ((columns (markdown-kanban-board-columns markdown-kanban--board))
         (done-index (markdown-kanban--done-column-index))
         (card (markdown-kanban--selected-card-object)))
    (unless card
      (user-error "No card selected"))
    (unless done-index
      (user-error "Done column not found"))
    (markdown-kanban--complete-card card)
    (unless (= markdown-kanban--selected-column done-index)
      (let* ((source-column (nth markdown-kanban--selected-column columns))
             (done-column (nth done-index columns))
             (done-cards (markdown-kanban-column-cards done-column)))
        (setf (markdown-kanban-column-cards source-column)
              (markdown-kanban--remove-at
               (markdown-kanban-column-cards source-column)
               markdown-kanban--selected-card))
        (setf (markdown-kanban-column-cards done-column)
              (append done-cards (list card)))
        (setq markdown-kanban--selected-column done-index
              markdown-kanban--selected-card (length done-cards))))
    (markdown-kanban--commit-and-refresh)))

(defun markdown-kanban-edit-card (title)
  "Edit the selected card title to TITLE."
  (interactive
   (let ((card (markdown-kanban--selected-card-object)))
     (unless card
       (user-error "No card selected"))
     (list (read-string "Card title: " (markdown-kanban-card-title card)))))
  (markdown-kanban--ensure-board-buffer)
  (let ((card (markdown-kanban--selected-card-object))
        (trimmed (string-trim title)))
    (unless card
      (user-error "No card selected"))
    (unless (string-empty-p trimmed)
      (setf (markdown-kanban-card-title card) trimmed)
      (markdown-kanban--commit-and-refresh))))

(defun markdown-kanban-delete-card ()
  "Delete the selected card after confirmation."
  (interactive)
  (markdown-kanban--ensure-board-buffer)
  (let ((card (markdown-kanban--selected-card-object)))
    (unless card
      (user-error "No card selected"))
    (when (y-or-n-p (format "Delete card \"%s\"? "
                            (markdown-kanban-card-title card)))
      (let* ((column (markdown-kanban--selected-column-object))
             (cards (markdown-kanban-column-cards column)))
        (setf (markdown-kanban-column-cards column)
              (markdown-kanban--remove-at cards markdown-kanban--selected-card))
        (setq markdown-kanban--selected-card
              (max 0 (min markdown-kanban--selected-card
                          (1- (length (markdown-kanban-column-cards column))))))
        (markdown-kanban--commit-and-refresh)))))

(defun markdown-kanban-reload ()
  "Reload this Kanban buffer from its backing Markdown buffer."
  (interactive)
  (markdown-kanban--ensure-board-buffer)
  (markdown-kanban--reload-from-source)
  (markdown-kanban--clamp-selection)
  (markdown-kanban--render))

(defun markdown-kanban-save ()
  "Save the backing Markdown buffer."
  (interactive)
  (markdown-kanban--ensure-board-buffer)
  (with-current-buffer markdown-kanban--source-buffer
    (save-buffer)))

(defun markdown-kanban-jump-to-card ()
  "Jump to the selected card in the backing Markdown buffer."
  (interactive)
  (markdown-kanban--ensure-board-buffer)
  (let ((card (markdown-kanban--selected-card-object)))
    (unless card
      (user-error "No card selected"))
    (let ((source markdown-kanban--source-buffer)
          (column-name (markdown-kanban-column-name
                        (markdown-kanban--selected-column-object)))
          (card-index markdown-kanban--selected-card))
      (let ((position (markdown-kanban--find-card-position column-name card-index)))
        (pop-to-buffer source)
        (goto-char position)))))

(defun markdown-kanban-parse-string (text)
  "Parse TEXT into a `markdown-kanban-board'."
  (with-temp-buffer
    (insert text)
    (markdown-kanban-parse-buffer)))

(defun markdown-kanban-parse-buffer ()
  "Parse the current buffer into a `markdown-kanban-board'."
  (save-excursion
    (goto-char (point-min))
    (let ((preamble nil)
          (columns nil)
          (current-column nil)
          (current-card nil)
          (pending-detail-blank-lines nil))
      (while (not (eobp))
        (let ((line (buffer-substring-no-properties
                     (line-beginning-position)
                     (line-end-position))))
          (cond
           ((string-match-p "\\`##\\(?:[ \t]+\\|\\'\\)" line)
            (setq current-card nil
                  pending-detail-blank-lines nil)
            (setq current-column
                  (markdown-kanban--make-column
                   :name (string-trim (replace-regexp-in-string
                                       "\\`##[ \t]*" "" line))
                   :notes nil
                   :cards nil))
            (push current-column columns))
           ((and current-column
                 (string-match "\\`- \\[\\([ xX]\\)\\] \\(.*\\)\\'" line))
            (setq pending-detail-blank-lines nil)
            (setq current-card
                  (markdown-kanban--make-card
                   :title (match-string 2 line)
                   :checked (not (string= (match-string 1 line) " "))
                   :details nil))
            (setf (markdown-kanban-column-cards current-column)
                  (append (markdown-kanban-column-cards current-column)
                          (list current-card))))
           ((and current-card
                 (string-match-p "\\`[ \t]+" line))
            (setf (markdown-kanban-card-details current-card)
                  (append (markdown-kanban-card-details current-card)
                          pending-detail-blank-lines
                          (list line)))
            (setq pending-detail-blank-lines nil))
           ((and current-card
                 (string-empty-p line))
            (setq pending-detail-blank-lines
                  (append pending-detail-blank-lines (list line))))
           ((not current-column)
            (push line preamble))
           ((not (string-empty-p line))
            (setq pending-detail-blank-lines nil)
            (setf (markdown-kanban-column-notes current-column)
                  (append (markdown-kanban-column-notes current-column)
                          (list line)))
            (setq current-card nil))
           (t
            (setq current-card nil
                  pending-detail-blank-lines nil))))
        (forward-line 1))
      (markdown-kanban--make-board
       :preamble (nreverse preamble)
       :columns (nreverse columns)))))

(defun markdown-kanban-board-to-string (board)
  "Serialize BOARD to Markdown."
  (let ((lines (copy-sequence (markdown-kanban-board-preamble board))))
    (setq lines (markdown-kanban--trim-trailing-empty lines))
    (dolist (column (markdown-kanban-board-columns board))
      (when lines
        (setq lines (append lines (list ""))))
      (setq lines (append lines (list (format "## %s"
                                              (markdown-kanban-column-name column)))))
      (when (markdown-kanban-column-notes column)
        (setq lines (append lines
                            (markdown-kanban-column-notes column))))
      (let ((first-card t))
        (dolist (card (markdown-kanban-column-cards column))
          (when (and first-card
                     (or (null (car (last lines)))
                         (not (string-empty-p (car (last lines))))))
            (setq lines (append lines (list ""))))
          (setq lines
                (append lines
                        (list (format "- [%s] %s"
                                      (if (markdown-kanban-card-checked card)
                                          "x"
                                        " ")
                                      (markdown-kanban-card-title card)))))
          (setq lines (append lines (markdown-kanban-card-details card)))
          (setq first-card nil))))
    (concat (string-join (markdown-kanban--trim-trailing-empty lines) "\n") "\n")))

(defun markdown-kanban--source-buffer-for-open (file)
  "Return the source buffer for FILE or the current context."
  (cond
   (file
    (find-file-noselect file))
   ((or buffer-file-name (> (buffer-size) 0))
    (current-buffer))
   (t
    (find-file-noselect (read-file-name "Kanban Markdown file: ")))))

(defun markdown-kanban--reload-from-source ()
  "Reload `markdown-kanban--board' from `markdown-kanban--source-buffer'."
  (unless (buffer-live-p markdown-kanban--source-buffer)
    (user-error "Source buffer is not live"))
  (setq markdown-kanban--board
        (with-current-buffer markdown-kanban--source-buffer
          (markdown-kanban-parse-buffer)))
  (setq markdown-kanban--source-modified-tick
        (with-current-buffer markdown-kanban--source-buffer
          (buffer-chars-modified-tick))))

(defun markdown-kanban--source-changed-p ()
  "Return non-nil when the source buffer changed after the last reload."
  (and (buffer-live-p markdown-kanban--source-buffer)
       (not (equal markdown-kanban--source-modified-tick
                   (with-current-buffer markdown-kanban--source-buffer
                     (buffer-chars-modified-tick))))))

(defun markdown-kanban--reload-if-source-changed (&optional render)
  "Reload after a source-buffer change, optionally redrawing the board."
  (when (markdown-kanban--source-changed-p)
    (markdown-kanban--reload-from-source)
    (markdown-kanban--clamp-selection)
    (when render
      (markdown-kanban--render))))

(defun markdown-kanban--refresh-after-source-change ()
  "Refresh the Kanban display when returning to a changed source buffer."
  (when (and (derived-mode-p 'markdown-kanban-mode)
             markdown-kanban--board)
    (markdown-kanban--reload-if-source-changed t)))

(defun markdown-kanban--commit-board-to-source ()
  "Write the current board to the source buffer."
  (let ((source markdown-kanban--source-buffer)
        (text (markdown-kanban-board-to-string markdown-kanban--board)))
    (with-current-buffer source
      (erase-buffer)
      (insert text))))

(defun markdown-kanban--commit-and-refresh ()
  "Write the board to Markdown, reload it, and redraw the Kanban buffer."
  (markdown-kanban--commit-board-to-source)
  (markdown-kanban--reload-from-source)
  (markdown-kanban--clamp-selection)
  (markdown-kanban--render)
  (markdown-kanban--schedule-auto-save))

(defun markdown-kanban--render ()
  "Render the current board."
  (let ((inhibit-read-only t)
        (columns (markdown-kanban-board-columns markdown-kanban--board)))
    (erase-buffer)
    (if (null columns)
        (insert "No ## columns found. Edit the Markdown buffer and press g.\n")
      (let ((column-width (markdown-kanban--effective-column-width
                           (length columns))))
        (markdown-kanban--insert-row
         (mapcar #'markdown-kanban-column-name columns)
         'markdown-kanban-column-face
         column-width)
        (markdown-kanban--insert-row
         (mapcar (lambda (_column)
                   (make-string (max 1 (- column-width 2)) ?-))
                 columns)
         nil
         column-width)
        (let ((max-cards (apply #'max 0
                                (mapcar (lambda (column)
                                          (length (markdown-kanban-column-cards column)))
                                        columns))))
        (dotimes (row max-cards)
          (let ((cells nil)
                (column-index 0))
            (dolist (column columns)
              (let ((card (nth row (markdown-kanban-column-cards column))))
                (push (if card (markdown-kanban-card-title card) "") cells)
                (when card
                  (put-text-property 0 (length (car cells))
                                     'markdown-kanban-card
                                     (cons column-index row)
                                     (car cells)))
                (setq column-index (1+ column-index))))
            (markdown-kanban--insert-row (nreverse cells) nil column-width))))))
    (goto-char (point-min))
    (markdown-kanban--goto-selected-card)
    (setq buffer-read-only t)))

(defun markdown-kanban--effective-column-width (column-count)
  "Return the display width to use for COLUMN-COUNT columns."
  (if (or (not markdown-kanban-fit-window-width)
          (<= column-count 0))
      markdown-kanban-column-width
    (max markdown-kanban-column-width
         (/ (max 1 (window-width)) column-count))))

(defun markdown-kanban--insert-row (cells face column-width)
  "Insert CELLS as one fixed-width row.
Use FACE when non-nil.  COLUMN-WIDTH is the display width for each
column."
  (let ((column-index 0))
    (dolist (cell cells)
      (let* ((text (markdown-kanban--truncate-to-width
                    (or cell "")
                    (- column-width 2)))
             (padded (markdown-kanban--pad-to-width
                      text
                      (- column-width 2)))
             (start (point)))
        (insert " " padded " ")
        (when face
          (add-text-properties start (point) `(face ,face)))
        (when (get-text-property 0 'markdown-kanban-card cell)
          (add-text-properties
           start (point)
           `(markdown-kanban-card
             ,(get-text-property 0 'markdown-kanban-card cell)))
          (when (equal (get-text-property 0 'markdown-kanban-card cell)
                       (cons markdown-kanban--selected-column
                             markdown-kanban--selected-card))
            (add-text-properties
             start (point)
             '(face markdown-kanban-selected-card-face))))
        (setq column-index (1+ column-index))))
    (insert "\n")))

(defun markdown-kanban--truncate-to-width (text width)
  "Return TEXT truncated to display WIDTH."
  (if (<= (string-width text) width)
      text
    (truncate-string-to-width text (max 0 (- width 3)) nil nil "...")))

(defun markdown-kanban--pad-to-width (text width)
  "Pad TEXT to display WIDTH."
  (concat text (make-string (max 0 (- width (string-width text))) ? )))

(defun markdown-kanban--goto-selected-card ()
  "Move point to the selected card if visible."
  (let ((target (cons markdown-kanban--selected-column
                      markdown-kanban--selected-card))
        found)
    (goto-char (point-min))
    (while (and (not found)
                (not (eobp)))
      (when (equal (get-text-property (point) 'markdown-kanban-card) target)
        (setq found t))
      (unless found
        (forward-char 1)))
    found))

(defun markdown-kanban--sync-selection-to-point ()
  "Update the selected card to match point when point is on a card."
  (when (derived-mode-p 'markdown-kanban-mode)
    (let ((card (get-text-property (point) 'markdown-kanban-card)))
      (when (and (consp card)
                 (not (equal card
                             (cons markdown-kanban--selected-column
                                   markdown-kanban--selected-card))))
        (setq markdown-kanban--selected-column (car card)
              markdown-kanban--selected-card (cdr card))
        (markdown-kanban--render)))))

(defun markdown-kanban--ensure-board-buffer ()
  "Signal unless the current buffer is a Kanban board buffer."
  (unless (derived-mode-p 'markdown-kanban-mode)
    (user-error "Not a markdown-kanban buffer"))
  (unless (and markdown-kanban--board
               (buffer-live-p markdown-kanban--source-buffer))
    (user-error "Kanban buffer is not connected to a live Markdown buffer"))
  (markdown-kanban--reload-if-source-changed))

(defun markdown-kanban--selected-column-object ()
  "Return the selected column object."
  (nth markdown-kanban--selected-column
       (markdown-kanban-board-columns markdown-kanban--board)))

(defun markdown-kanban--selected-card-object ()
  "Return the selected card object, or nil."
  (let ((column (markdown-kanban--selected-column-object)))
    (when column
      (nth markdown-kanban--selected-card
           (markdown-kanban-column-cards column)))))

(defun markdown-kanban--next-card-location (step)
  "Return the next selectable card location after moving STEP."
  (let* ((locations (markdown-kanban--card-locations))
         (current (cons markdown-kanban--selected-column
                        markdown-kanban--selected-card))
         (pos (cl-position current locations :test #'equal)))
    (cond
     ((null locations) nil)
     ((null pos) (car locations))
     (t (nth (mod (+ pos step) (length locations)) locations)))))

(defun markdown-kanban--card-locations ()
  "Return all card locations as cons cells."
  (let ((locations nil)
        (column-index 0))
    (dolist (column (markdown-kanban-board-columns markdown-kanban--board))
      (dotimes (card-index (length (markdown-kanban-column-cards column)))
        (push (cons column-index card-index) locations))
      (setq column-index (1+ column-index)))
    (nreverse locations)))

(defun markdown-kanban--move-selected-card-to-column (delta)
  "Move the selected card DELTA columns left or right."
  (markdown-kanban--ensure-board-buffer)
  (let* ((columns (markdown-kanban-board-columns markdown-kanban--board))
         (target-index (+ markdown-kanban--selected-column delta))
         (card (markdown-kanban--selected-card-object)))
    (unless card
      (user-error "No card selected"))
    (unless (and (>= target-index 0) (< target-index (length columns)))
      (user-error "No column in that direction"))
    (let* ((source-column (nth markdown-kanban--selected-column columns))
           (target-column (nth target-index columns))
           (target-cards (markdown-kanban-column-cards target-column))
           (insert-index (min markdown-kanban--selected-card
                              (length target-cards))))
      (setf (markdown-kanban-column-cards source-column)
            (markdown-kanban--remove-at
             (markdown-kanban-column-cards source-column)
             markdown-kanban--selected-card))
      (setf (markdown-kanban-column-cards target-column)
            (markdown-kanban--insert-at target-cards insert-index card))
      (setq markdown-kanban--selected-column target-index
            markdown-kanban--selected-card insert-index)
      (markdown-kanban--commit-and-refresh))))

(defun markdown-kanban--move-selected-card-within-column (delta)
  "Move the selected card DELTA positions within its column."
  (markdown-kanban--ensure-board-buffer)
  (let* ((column (markdown-kanban--selected-column-object))
         (cards (markdown-kanban-column-cards column))
         (card (markdown-kanban--selected-card-object))
         (target-index (+ markdown-kanban--selected-card delta)))
    (unless card
      (user-error "No card selected"))
    (unless (and (>= target-index 0) (< target-index (length cards)))
      (user-error "No card in that direction"))
    (setf (markdown-kanban-column-cards column)
          (markdown-kanban--insert-at
           (markdown-kanban--remove-at cards markdown-kanban--selected-card)
           target-index
           card))
    (setq markdown-kanban--selected-card target-index)
    (markdown-kanban--commit-and-refresh)))

(defun markdown-kanban--select-column (delta)
  "Move selection DELTA columns without changing Markdown."
  (markdown-kanban--ensure-board-buffer)
  (let* ((columns (markdown-kanban-board-columns markdown-kanban--board))
         (target-index (+ markdown-kanban--selected-column delta)))
    (unless (and (>= target-index 0) (< target-index (length columns)))
      (user-error "No column in that direction"))
    (setq markdown-kanban--selected-column target-index)
    (markdown-kanban--clamp-selection)
    (markdown-kanban--render)))

(defun markdown-kanban--complete-card (card)
  "Mark CARD completed and add a completion date if needed."
  (setf (markdown-kanban-card-checked card) t)
  (unless (markdown-kanban--card-has-completed-p card)
    (setf (markdown-kanban-card-details card)
          (append (markdown-kanban-card-details card)
                  (list (format "  - completed: %s"
                                (markdown-kanban--today-string)))))))

(defun markdown-kanban--done-column-index ()
  "Return the index of the first Done column, or nil."
  (cl-position "Done"
               (markdown-kanban-board-columns markdown-kanban--board)
               :key #'markdown-kanban-column-name
               :test #'string=))

(defun markdown-kanban--card-has-completed-p (card)
  "Return non-nil if CARD already has a completed detail."
  (cl-some (lambda (detail)
             (string-match-p "\\`[ \t]*- completed:" detail))
           (markdown-kanban-card-details card)))

(defun markdown-kanban--today-string ()
  "Return today's local date as YYYY-MM-DD."
  (format-time-string "%Y-%m-%d"))

(defun markdown-kanban--clamp-selection ()
  "Clamp selected indexes to the current board."
  (let* ((columns (markdown-kanban-board-columns markdown-kanban--board))
         (column-count (length columns)))
    (setq markdown-kanban--selected-column
          (if (zerop column-count)
              0
            (max 0 (min markdown-kanban--selected-column
                        (1- column-count)))))
    (let* ((column (nth markdown-kanban--selected-column columns))
           (card-count (length (and column
                                    (markdown-kanban-column-cards column)))))
      (setq markdown-kanban--selected-card
            (if (zerop card-count)
                0
              (max 0 (min markdown-kanban--selected-card
                          (1- card-count))))))))

(defun markdown-kanban--find-card-position (column-name card-index)
  "Return source position for CARD-INDEX in COLUMN-NAME."
  (with-current-buffer markdown-kanban--source-buffer
    (save-excursion
      (goto-char (point-min))
      (unless (re-search-forward
               (format "^##[ \t]+%s[ \t]*$" (regexp-quote column-name))
               nil t)
        (user-error "Column not found in source buffer"))
      (let ((seen 0))
        (while (and (not (eobp))
                    (not (looking-at-p "^##\\(?:[ \t]+\\|$\\)"))
                    (not (and (looking-at "^- \\[[ xX]\\] ")
                              (= seen card-index))))
          (when (looking-at "^- \\[[ xX]\\] ")
            (setq seen (1+ seen)))
          (forward-line 1))
        (unless (looking-at "^- \\[[ xX]\\] ")
          (user-error "Card not found in source buffer"))
        (point)))))

(defun markdown-kanban--insert-at (list index value)
  "Insert VALUE into LIST at INDEX."
  (let ((index (max 0 (min index (length list)))))
    (append (cl-subseq list 0 index)
            (list value)
            (cl-subseq list index))))

(defun markdown-kanban--remove-at (list index)
  "Return LIST without item at INDEX."
  (append (cl-subseq list 0 index)
          (cl-subseq list (1+ index))))

(defun markdown-kanban--trim-trailing-empty (lines)
  "Remove trailing empty strings from LINES."
  (while (and lines (string-empty-p (car (last lines))))
    (setq lines (butlast lines)))
  lines)

(defun markdown-kanban--cleanup-board-buffer ()
  "Clean up board-buffer state before the current Kanban buffer is killed."
  (when-let* ((source markdown-kanban--source-buffer))
    (unless (markdown-kanban--other-live-board-buffers-p source)
      (with-current-buffer source
        (markdown-kanban--cancel-auto-save)))))

(defun markdown-kanban--other-live-board-buffers-p (source)
  "Return non-nil if another live Kanban board buffer is showing SOURCE."
  (cl-some (lambda (buffer)
             (and (not (eq buffer (current-buffer)))
                  (buffer-live-p buffer)
                  (with-current-buffer buffer
                    (and (derived-mode-p 'markdown-kanban-mode)
                         (eq markdown-kanban--source-buffer source)))))
           (buffer-list)))

(defun markdown-kanban--cancel-auto-save ()
  "Cancel the pending auto-save timer for the current source buffer."
  (when markdown-kanban--auto-save-timer
    (cancel-timer markdown-kanban--auto-save-timer)
    (setq markdown-kanban--auto-save-timer nil)))

(defun markdown-kanban--auto-save-silently ()
  "Save the current source buffer without echo-area noise."
  (setq markdown-kanban--auto-save-timer nil)
  (when (and markdown-kanban-auto-save
             (buffer-modified-p)
             buffer-file-name)
    (let ((inhibit-message t))
      (save-buffer))))

(defun markdown-kanban--schedule-auto-save ()
  "Schedule an auto-save for the current Kanban board's source buffer."
  (when (and markdown-kanban-auto-save
             (buffer-live-p markdown-kanban--source-buffer))
    (with-current-buffer markdown-kanban--source-buffer
      (markdown-kanban--cancel-auto-save)
      (let ((buffer (current-buffer)))
        (setq markdown-kanban--auto-save-timer
              (run-with-idle-timer
               markdown-kanban-auto-save-idle-delay nil
               (lambda ()
                 (when (buffer-live-p buffer)
                   (with-current-buffer buffer
                     (markdown-kanban--auto-save-silently))))))))))

(provide 'markdown-kanban)

;;; markdown-kanban.el ends here
