;;; markdown-kanban-test.el --- Tests for markdown-kanban -*- lexical-binding: t; -*-

(require 'ert)
(require 'markdown-kanban)

(ert-deftest markdown-kanban-parse-columns-and-cards ()
  (let* ((board (markdown-kanban-parse-string
                 "# Board\n\n## Todo\n\n- [ ] Write parser\n\n## Done\n\n- [x] Ship it\n"))
         (columns (markdown-kanban-board-columns board)))
    (should (equal '("Todo" "Done")
                   (mapcar #'markdown-kanban-column-name columns)))
    (should (equal "Write parser"
                   (markdown-kanban-card-title
                    (car (markdown-kanban-column-cards (car columns))))))
    (should (markdown-kanban-card-checked
             (car (markdown-kanban-column-cards (cadr columns)))))))

(ert-deftest markdown-kanban-parse-card-details ()
  (let* ((board (markdown-kanban-parse-string
                 "## Todo\n\n- [ ] Card\n  - owner: taku\n  - notes:\n    - nested\n"))
         (card (car (markdown-kanban-column-cards
                     (car (markdown-kanban-board-columns board))))))
    (should (equal '("  - owner: taku" "  - notes:" "    - nested")
                   (markdown-kanban-card-details card)))))

(ert-deftest markdown-kanban-parse-card-details-after-blank-line ()
  (let* ((board (markdown-kanban-parse-string
                 "## Todo\n\n- [ ] Card\n  - notes:\n\n    - nested\n"))
         (card (car (markdown-kanban-column-cards
                     (car (markdown-kanban-board-columns board))))))
    (should (equal '("  - notes:" "" "    - nested")
                   (markdown-kanban-card-details card)))))

(ert-deftest markdown-kanban-write-preserves-card-checked-state ()
  (let ((board (markdown-kanban-parse-string
                "# Board\n\n## Todo\n\n- [x] Not done\n\n## Done\n\n- [ ] Done now\n")))
    (should
     (equal "# Board\n\n## Todo\n\n- [x] Not done\n\n## Done\n\n- [ ] Done now\n"
            (markdown-kanban-board-to-string board)))))

(ert-deftest markdown-kanban-write-preserves-order-and-details ()
  (let* ((board (markdown-kanban-parse-string
                 "# Board\n\n## Todo\n\n- [ ] A\n  - detail A\n- [ ] B\n\n## Done\n\n- [x] C\n"))
         (todo (car (markdown-kanban-board-columns board)))
         (cards (markdown-kanban-column-cards todo)))
    (setf (markdown-kanban-column-cards todo) (list (cadr cards) (car cards)))
    (should
     (equal "# Board\n\n## Todo\n\n- [ ] B\n- [ ] A\n  - detail A\n\n## Done\n\n- [x] C\n"
            (markdown-kanban-board-to-string board)))))

(ert-deftest markdown-kanban-preserves-column-notes ()
  (let ((board (markdown-kanban-parse-string
                "# Board\n\n## Todo\n\n### Notes\nKeep this prose.\n\n- [ ] A\n")))
    (should
     (equal "# Board\n\n## Todo\n### Notes\nKeep this prose.\n\n- [ ] A\n"
            (markdown-kanban-board-to-string board)))))

(ert-deftest markdown-kanban-moving-card-keeps-details ()
  (let* ((board (markdown-kanban-parse-string
                 "# Board\n\n## Todo\n\n- [ ] A\n  - detail A\n\n## Done\n\n"))
         (columns (markdown-kanban-board-columns board))
         (todo (car columns))
         (done (cadr columns))
         (card (car (markdown-kanban-column-cards todo))))
    (setf (markdown-kanban-column-cards todo) nil)
    (setf (markdown-kanban-column-cards done) (list card))
    (should
     (equal "# Board\n\n## Todo\n\n## Done\n\n- [ ] A\n  - detail A\n"
            (markdown-kanban-board-to-string board)))))

(ert-deftest markdown-kanban-move-right-redraws-board-buffer ()
  (let ((markdown-kanban-column-width 10)
        (markdown-kanban-fit-window-width nil))
    (with-temp-buffer
      (insert "# Board\n\n## Todo\n\n- [ ] A\n\n## Done\n\n- [x] B\n")
      (let ((source (current-buffer)))
        (with-temp-buffer
          (markdown-kanban-mode)
          (setq markdown-kanban--source-buffer source
                markdown-kanban--selected-column 0
                markdown-kanban--selected-card 0)
          (markdown-kanban--reload-from-source)
          (markdown-kanban--render)
          (markdown-kanban-move-card-right)
          (should
           (equal " Todo      Done     \n --------  -------- \n           A        \n           B        \n"
                  (buffer-substring-no-properties (point-min) (point-max))))
          (with-current-buffer source
            (should
             (equal "# Board\n\n## Todo\n\n## Done\n\n- [ ] A\n- [x] B\n"
                    (buffer-string)))))))))

(ert-deftest markdown-kanban-move-right-reloads-changed-source-first ()
  (with-temp-buffer
    (insert "# Board\n\n## Todo\n\n- [ ] A\n\n## Done\n\n")
    (let ((source (current-buffer)))
      (with-temp-buffer
        (markdown-kanban-mode)
        (setq markdown-kanban--source-buffer source
              markdown-kanban--selected-column 0
              markdown-kanban--selected-card 0)
        (markdown-kanban--reload-from-source)
        (markdown-kanban--render)
        (with-current-buffer source
          (goto-char (point-max))
          (insert "- [ ] B\n"))
        (markdown-kanban-move-card-right)
        (with-current-buffer source
          (should
           (equal "# Board\n\n## Todo\n\n## Done\n\n- [ ] A\n- [ ] B\n"
                  (buffer-string))))))))

(ert-deftest markdown-kanban-refreshes-when-source-changes ()
  (let ((markdown-kanban-column-width 10)
        (markdown-kanban-fit-window-width nil))
    (with-temp-buffer
      (insert "# Board\n\n## Todo\n\n- [ ] A\n")
      (let ((source (current-buffer)))
        (with-temp-buffer
          (markdown-kanban-mode)
          (setq markdown-kanban--source-buffer source
                markdown-kanban--selected-column 0
                markdown-kanban--selected-card 0)
          (markdown-kanban--reload-from-source)
          (markdown-kanban--render)
          (with-current-buffer source
            (goto-char (point-max))
            (insert "- [ ] B\n"))
          (markdown-kanban--refresh-after-source-change)
          (should
           (equal " Todo     \n -------- \n A        \n B        \n"
                  (buffer-substring-no-properties (point-min) (point-max)))))))))

(ert-deftest markdown-kanban-move-right-keeps-details-after-blank-line ()
  (let ((markdown-kanban-column-width 10)
        (markdown-kanban-fit-window-width nil))
    (with-temp-buffer
      (insert "# Board\n\n## Todo\n\n- [ ] A\n  - notes:\n\n    - nested\n\n## Done\n\n")
      (let ((source (current-buffer)))
        (with-temp-buffer
          (markdown-kanban-mode)
          (setq markdown-kanban--source-buffer source
                markdown-kanban--selected-column 0
                markdown-kanban--selected-card 0)
          (markdown-kanban--reload-from-source)
          (markdown-kanban--render)
          (markdown-kanban-move-card-right)
          (with-current-buffer source
            (should
             (equal "# Board\n\n## Todo\n\n## Done\n\n- [ ] A\n  - notes:\n\n    - nested\n"
                    (buffer-string)))))))))

(ert-deftest markdown-kanban-complete-card-adds-completed-date ()
  (with-temp-buffer
    (insert "# Board\n\n## Todo\n\n- [ ] A\n  - owner: taku\n\n## Done\n\n")
    (let ((source (current-buffer)))
      (with-temp-buffer
        (markdown-kanban-mode)
        (setq markdown-kanban--source-buffer source
              markdown-kanban--selected-column 0
              markdown-kanban--selected-card 0)
        (markdown-kanban--reload-from-source)
        (markdown-kanban--render)
        (cl-letf (((symbol-function 'markdown-kanban--today-string)
                   (lambda () "2026-07-08")))
          (markdown-kanban-complete-card))
        (with-current-buffer source
          (should
           (equal "# Board\n\n## Todo\n\n- [x] A\n  - owner: taku\n  - completed: 2026-07-08\n\n## Done\n"
                  (buffer-string))))))))

(ert-deftest markdown-kanban-complete-card-keeps-existing-completed-date ()
  (with-temp-buffer
    (insert "# Board\n\n## Todo\n\n- [ ] A\n  - completed: 2026-07-01\n")
    (let ((source (current-buffer)))
      (with-temp-buffer
        (markdown-kanban-mode)
        (setq markdown-kanban--source-buffer source
              markdown-kanban--selected-column 0
              markdown-kanban--selected-card 0)
        (markdown-kanban--reload-from-source)
        (markdown-kanban--render)
        (cl-letf (((symbol-function 'markdown-kanban--today-string)
                   (lambda () "2026-07-08")))
          (markdown-kanban-complete-card))
        (with-current-buffer source
          (should
           (equal "# Board\n\n## Todo\n\n- [x] A\n  - completed: 2026-07-01\n"
                  (buffer-string))))))))

(ert-deftest markdown-kanban-open-maximizes-kanban-window ()
  (with-temp-buffer
    (insert "# Board\n\n## Todo\n\n- [ ] A\n")
    (let ((source (current-buffer))
          shown-buffer
          maximized)
      (cl-letf (((symbol-function 'pop-to-buffer)
                 (lambda (buffer-or-name &rest _args)
                   (setq shown-buffer (get-buffer buffer-or-name))
                   shown-buffer))
                ((symbol-function 'delete-other-windows)
                 (lambda (&optional window)
                   (setq maximized (not window)))))
        (markdown-kanban-open))
      (should (buffer-live-p shown-buffer))
      (should maximized)
      (with-current-buffer shown-buffer
        (should (eq major-mode 'markdown-kanban-mode))
        (should (eq markdown-kanban--source-buffer source))))))

(ert-deftest markdown-kanban-complete-card-and-move-to-done ()
  (with-temp-buffer
    (insert "# Board\n\n## Todo\n\n- [ ] A\n  - owner: taku\n\n## Done\n\n- [x] B\n")
    (let ((source (current-buffer)))
      (with-temp-buffer
        (markdown-kanban-mode)
        (setq markdown-kanban--source-buffer source
              markdown-kanban--selected-column 0
              markdown-kanban--selected-card 0)
        (markdown-kanban--reload-from-source)
        (markdown-kanban--render)
        (cl-letf (((symbol-function 'markdown-kanban--today-string)
                   (lambda () "2026-07-08")))
          (markdown-kanban-complete-card-and-move-to-done))
        (should (= 1 markdown-kanban--selected-column))
        (should (= 1 markdown-kanban--selected-card))
        (with-current-buffer source
          (should
           (equal "# Board\n\n## Todo\n\n## Done\n\n- [x] B\n- [x] A\n  - owner: taku\n  - completed: 2026-07-08\n"
                  (buffer-string))))))))

(ert-deftest markdown-kanban-complete-card-and-move-errors-without-done ()
  (with-temp-buffer
    (insert "# Board\n\n## Todo\n\n- [ ] A\n")
    (let ((source (current-buffer))
          (original (buffer-string)))
      (with-temp-buffer
        (markdown-kanban-mode)
        (setq markdown-kanban--source-buffer source
              markdown-kanban--selected-column 0
              markdown-kanban--selected-card 0)
        (markdown-kanban--reload-from-source)
        (markdown-kanban--render)
        (should-error (markdown-kanban-complete-card-and-move-to-done)
                      :type 'user-error)
        (with-current-buffer source
          (should (equal original (buffer-string))))))))

(ert-deftest markdown-kanban-move-down-redraws-board-buffer ()
  (let ((markdown-kanban-column-width 10)
        (markdown-kanban-fit-window-width nil))
    (with-temp-buffer
      (insert "# Board\n\n## Todo\n\n- [ ] A\n- [ ] B\n")
      (let ((source (current-buffer)))
        (with-temp-buffer
          (markdown-kanban-mode)
          (setq markdown-kanban--source-buffer source
                markdown-kanban--selected-column 0
                markdown-kanban--selected-card 0)
          (markdown-kanban--reload-from-source)
          (markdown-kanban--render)
          (markdown-kanban-move-card-down)
          (should
           (equal " Todo     \n -------- \n B        \n A        \n"
                  (buffer-substring-no-properties (point-min) (point-max))))
          (with-current-buffer source
            (should
             (equal "# Board\n\n## Todo\n\n- [ ] B\n- [ ] A\n"
                    (buffer-string)))))))))

(ert-deftest markdown-kanban-tab-selects-column-without-moving-card ()
  (let ((markdown-kanban-column-width 10)
        (markdown-kanban-fit-window-width nil))
    (with-temp-buffer
      (insert "# Board\n\n## Todo\n\n- [ ] A\n- [ ] B\n\n## Done\n\n- [x] C\n")
      (let ((source (current-buffer))
            (original (buffer-string)))
        (with-temp-buffer
          (markdown-kanban-mode)
          (setq markdown-kanban--source-buffer source
                markdown-kanban--selected-column 0
                markdown-kanban--selected-card 1)
          (markdown-kanban--reload-from-source)
          (markdown-kanban--render)
          (markdown-kanban-select-next-column)
          (should (= 1 markdown-kanban--selected-column))
          (should (= 0 markdown-kanban--selected-card))
          (with-current-buffer source
            (should (equal original (buffer-string))))
          (should (equal '(1 . 0)
                         (get-text-property (point) 'markdown-kanban-card))))))))

(ert-deftest markdown-kanban-backtab-selects-previous-column ()
  (let ((markdown-kanban-fit-window-width nil))
    (with-temp-buffer
    (insert "# Board\n\n## Todo\n\n- [ ] A\n\n## Doing\n\n- [ ] B\n")
    (let ((source (current-buffer))
          (original (buffer-string)))
      (with-temp-buffer
        (markdown-kanban-mode)
        (setq markdown-kanban--source-buffer source
              markdown-kanban--selected-column 1
              markdown-kanban--selected-card 0)
        (markdown-kanban--reload-from-source)
        (markdown-kanban--render)
        (markdown-kanban-select-previous-column)
        (should (= 0 markdown-kanban--selected-column))
        (should (= 0 markdown-kanban--selected-card))
        (with-current-buffer source
          (should (equal original (buffer-string)))))))))

(ert-deftest markdown-kanban-render-expands-columns-to-window-width ()
  (let ((markdown-kanban-column-width 10)
        (markdown-kanban-fit-window-width t))
    (with-temp-buffer
      (insert "# Board\n\n## Todo\n\n- [ ] A\n\n## Done\n\n- [x] B\n")
      (let ((source (current-buffer)))
        (with-temp-buffer
          (markdown-kanban-mode)
          (setq markdown-kanban--source-buffer source
                markdown-kanban--selected-column 0
                markdown-kanban--selected-card 0)
          (markdown-kanban--reload-from-source)
          (cl-letf (((symbol-function 'window-width) (lambda (&optional _window) 60)))
            (markdown-kanban--render))
          (save-excursion
            (goto-char (point-min))
            (should (string-prefix-p " Todo                          Done"
                                     (buffer-substring-no-properties
                                      (line-beginning-position)
                                      (line-end-position))))))))))

(ert-deftest markdown-kanban-jump-to-card-moves-source-point ()
  (with-temp-buffer
    (insert "# Board\n\n## Todo\n\n- [ ] A\n\n## Done\n\n- [x] B\n")
    (let ((source (current-buffer)))
      (with-temp-buffer
        (markdown-kanban-mode)
        (setq markdown-kanban--source-buffer source
              markdown-kanban--selected-column 1
              markdown-kanban--selected-card 0)
        (markdown-kanban--reload-from-source)
        (markdown-kanban--render)
        (cl-letf (((symbol-function 'pop-to-buffer)
                   (lambda (buffer-or-name &rest _args)
                     (set-buffer buffer-or-name))))
          (markdown-kanban-jump-to-card))
        (with-current-buffer source
          (should (looking-at-p "- \\[x\\] B")))))))

(ert-deftest markdown-kanban-help-is-bound-and-renders ()
  (should (eq (lookup-key markdown-kanban-mode-map (kbd "?"))
              #'markdown-kanban-help))
  (should (eq (lookup-key markdown-kanban-mode-map (kbd "C-n"))
              #'markdown-kanban-next-card))
  (should (eq (lookup-key markdown-kanban-mode-map (kbd "C-p"))
              #'markdown-kanban-previous-card))
  (should (eq (lookup-key markdown-kanban-mode-map (kbd "c"))
              #'markdown-kanban-complete-card))
  (should (eq (lookup-key markdown-kanban-mode-map (kbd "C"))
              #'markdown-kanban-complete-card-and-move-to-done))
  (let ((help (markdown-kanban--help-text)))
    (should (string-match-p "TAB / S-TAB" help))
    (should (string-match-p "C-n / C-p" help))
    (should (string-match-p "Complete card" help))
    (should (string-match-p "move it to Done" help))
    (should (string-match-p "RET" help))
    (should (string-match-p "\\?" help))))

(ert-deftest markdown-kanban-point-movement-syncs-selection ()
  (let ((markdown-kanban-column-width 10)
        (markdown-kanban-fit-window-width nil))
    (with-temp-buffer
      (insert "# Board\n\n## Todo\n\n- [ ] A\n- [ ] B\n\n## Done\n\n- [x] C\n")
      (let ((source (current-buffer)))
        (with-temp-buffer
          (markdown-kanban-mode)
          (setq markdown-kanban--source-buffer source
                markdown-kanban--selected-column 0
                markdown-kanban--selected-card 0)
          (markdown-kanban--reload-from-source)
          (markdown-kanban--render)
          (goto-char (point-min))
          (search-forward "C")
          (backward-char 1)
          (markdown-kanban--sync-selection-to-point)
          (should (= 1 markdown-kanban--selected-column))
          (should (= 0 markdown-kanban--selected-card))
          (should (equal '(1 . 0)
                         (get-text-property (point) 'markdown-kanban-card))))))))

(ert-deftest markdown-kanban-commit-schedules-auto-save-when-enabled ()
  (with-temp-buffer
    (insert "# Board\n\n## Todo\n\n- [ ] A\n")
    (let ((source (current-buffer))
          scheduled-delay
          saved)
      (setq buffer-file-name "/tmp/kanban.md")
      (cl-letf (((symbol-function 'run-with-idle-timer)
                 (lambda (secs _repeat function)
                   (setq scheduled-delay secs)
                   function))
                ((symbol-function 'cancel-timer)
                 (lambda (_timer)))
                ((symbol-function 'save-buffer)
                 (lambda (&rest _args)
                   (setq saved t))))
        (with-temp-buffer
          (markdown-kanban-mode)
          (setq markdown-kanban--source-buffer source
                markdown-kanban--selected-column 0
                markdown-kanban--selected-card 0
                markdown-kanban-auto-save t
                markdown-kanban-auto-save-idle-delay 2.5)
          (markdown-kanban--reload-from-source)
          (markdown-kanban--render)
          (markdown-kanban-complete-card)
          (should (= scheduled-delay 2.5))
          (with-current-buffer source
            (should markdown-kanban--auto-save-timer)
            (funcall markdown-kanban--auto-save-timer)
            (should saved)))))))

(ert-deftest markdown-kanban-commit-does-not-schedule-auto-save-when-disabled ()
  (with-temp-buffer
    (insert "# Board\n\n## Todo\n\n- [ ] A\n")
    (let ((source (current-buffer))
          scheduled)
      (cl-letf (((symbol-function 'run-with-idle-timer)
                 (lambda (&rest _args)
                   (setq scheduled t))))
        (with-temp-buffer
          (markdown-kanban-mode)
          (setq markdown-kanban--source-buffer source
                markdown-kanban--selected-column 0
                markdown-kanban--selected-card 0
                markdown-kanban-auto-save nil)
          (markdown-kanban--reload-from-source)
          (markdown-kanban--render)
          (markdown-kanban-complete-card)
          (should-not scheduled))))))

(provide 'markdown-kanban-test)

;;; markdown-kanban-test.el ends here
