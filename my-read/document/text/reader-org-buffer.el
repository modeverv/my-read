;;; reader-org-buffer.el --- Read the current Org buffer -*- lexical-binding: t; -*-

(require 'org)
(require 'english-reading-mode)
(require 'my-read-speech-settings)

(defvar-local reader-org-buffer--active nil
  "Non-nil when this Org buffer uses speech-friendly text rendering.")

(defvar-local reader-org-buffer--saved-key-predicate nil)
(defvar-local reader-org-buffer--key-predicate-was-local-p nil)
(defvar-local reader-org-buffer--owns-key-predicate nil)

(defun reader-org-buffer--mode-changed ()
  "Release Org-only behavior when `english-reading-mode' is disabled."
  (unless english-reading-mode
    (setq reader-org-buffer--active nil)
    (when reader-org-buffer--owns-key-predicate
      (if reader-org-buffer--key-predicate-was-local-p
          (setq-local english-reading-mode-key-active-predicate
                      reader-org-buffer--saved-key-predicate)
        (kill-local-variable 'english-reading-mode-key-active-predicate))
      (setq reader-org-buffer--owns-key-predicate nil))))

(add-hook 'english-reading-mode-hook #'reader-org-buffer--mode-changed)

(defun reader-org-buffer--skip-nonprose (&optional limit)
  "Move past whitespace, Org metadata and drawers before LIMIT."
  (let ((limit (or limit (point-max)))
        (case-fold-search t)
        skipping)
    (setq skipping t)
    (while (and skipping (< (point) limit))
      (skip-chars-forward " \t\n\r　 " limit)
      (setq skipping
            (and (< (point) limit)
                 (cond
                  ((looking-at ":[[:alnum:]_]+:[ \t]*$")
                   (if (re-search-forward "^[ \t]*:END:[ \t]*$" limit t)
                       (goto-char (min limit (1+ (line-end-position))))
                     (forward-line 1))
                   t)
                  ((or (and (looking-at "#")
                            (not (looking-at "#\\+\\(?:TITLE\\|SUBTITLE\\):")))
                       (looking-at "\\(?:SCHEDULED\\|DEADLINE\\|CLOSED\\):"))
                   (forward-line 1)
                   t)))))))

(defun reader-org-buffer--bounds ()
  "Return a prose unit, including Japanese lines without English punctuation."
  (save-excursion
    (reader-org-buffer--skip-nonprose)
    (when (< (point) (point-max))
      (let* ((beg (line-beginning-position))
             (end (line-end-position))
             (bounds (unless (or (org-at-heading-p) (looking-at "#\\+"))
                       (bounds-of-thing-at-point 'sentence))))
        (cons (max beg (or (car bounds) (point)))
              (min end (or (cdr bounds) end)))))))

(defun reader-org-buffer--speech-text (beg end)
  "Render Org text from BEG to END for speech without changing the buffer."
  (let (lines text (start 0))
    (save-excursion
      (goto-char beg)
      (while (< (point) end)
        (reader-org-buffer--skip-nonprose end)
        (when (< (point) end)
          (let ((finish (min end (line-end-position))))
            (push (if (org-at-heading-p)
                      (org-get-heading t t t t)
                    (buffer-substring-no-properties (point) finish))
                  lines)
            (goto-char finish)))))
    (setq text (string-join (nreverse lines) "\n"))
    (while (string-match org-link-bracket-re text start)
      (let ((label (or (match-string 2 text) (match-string 1 text))))
        (setq text (replace-match label t t text)
              start (+ (match-beginning 0) (length label)))))
    (setq text (replace-regexp-in-string "^#\\+\\(?:TITLE\\|SUBTITLE\\):[ \t]*" "" text t)
          text (replace-regexp-in-string "^[ \t]*[-+]\\(?:[ \t]+\\)" "" text)
          text (string-trim (replace-regexp-in-string "[ \t\n\r]+" " " text)))
    (when (string-empty-p text)
      (user-error "There is no readable Org text at point"))
    (when (> (length text) 12000)
      (user-error "Selection is too long (%d characters; maximum is 12000)"
                  (length text)))
    text))

(defun reader-org-buffer--around-speech-text (original beg end)
  "Render Org markup when active, otherwise call ORIGINAL for BEG to END."
  (if reader-org-buffer--active
      (reader-org-buffer--speech-text beg end)
    (funcall original beg end)))

(advice-remove 'kokoro-reader--text #'reader-org-buffer--around-speech-text)
(advice-add 'kokoro-reader--text :around #'reader-org-buffer--around-speech-text)

(reader-document-register
 'org-buffer (lambda () (and reader-org-buffer--active (derived-mode-p 'org-mode)))
 '(:bounds reader-org-buffer--bounds) 'text)

;;;###autoload
(defun my-read-org-buffer ()
  "Read the current Org buffer continuously, starting at its beginning.

Unsaved edits are read directly from this buffer.  Use
`english-reading-mode-stop' to stop playback.  Reading keeps the buffer's
original read-only state and does not take over Org's editing keys."
  (interactive)
  (unless (derived-mode-p 'org-mode)
    (user-error "Open an Org buffer first"))
  (save-excursion
    (goto-char (point-min))
    (reader-org-buffer--skip-nonprose)
    (when (= (point) (point-max))
      (user-error "This Org buffer is empty")))
  (unless english-reading-mode
    (english-reading-mode 1)
    (english-reading-mode--restore-read-only)
    (setq-local reader-org-buffer--saved-key-predicate
                english-reading-mode-key-active-predicate
                reader-org-buffer--key-predicate-was-local-p
                (local-variable-p 'english-reading-mode-key-active-predicate)
                reader-org-buffer--owns-key-predicate t)
    (setq-local english-reading-mode-key-active-predicate #'ignore))
  (setq-local reader-org-buffer--active t)
  (my/read--configure-speech-language)
  (goto-char (point-min))
  (reader-org-buffer--skip-nonprose)
  (when english-reading-mode--continuous-state
    (english-reading-mode-stop-continuous))
  (english-reading-mode-continuous-read))

;;;###autoload
(defun my-read-org-buffer-japanese ()
  "Read the current Org buffer using the configured Japanese voice and speed."
  (interactive)
  (unless (derived-mode-p 'org-mode)
    (user-error "Open an Org buffer first"))
  (my-read-set-speech-language 'ja)
  (my-read-org-buffer))

(provide 'reader-org-buffer)
;;; reader-org-buffer.el ends here
