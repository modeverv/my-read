;;; my-read-speech-settings.el --- Speech-settings for the reader -*- lexical-binding: t; -*-

(require 'my-read-core)

(defcustom my/read-japanese-speech-backend 'macos
  "Japanese speech backend: macos, kokoro, or irodori.
Use `my-read-set-japanese-speech-backend' to also update open buffers."
  :type '(choice (const macos) (const kokoro) (const irodori))
  :group 'my-read)

(defcustom my/read-japanese-kokoro-voice "jf_alpha"
  "Japanese Kokoro voice, independent of the English voice."
  :type 'string
  :group 'my-read)

(defcustom my/read-japanese-kokoro-speed 1.0
  "Japanese Kokoro speed multiplier, from 0.5 to 2.0.
Use `my-read-change-speed' to also update open buffers."
  :type 'number
  :group 'my-read)

(defcustom my/read-japanese-irodori-speed 1.0
  "Japanese Irodori speed multiplier, from 0.5 to 3.0.
The server synthesizes at 1x and time-stretches to this speed."
  :type 'number
  :group 'my-read)

(defcustom my/read-english-irodori-speed 1.0
  "English Irodori speed multiplier, from 0.5 to 3.0.
Used when the English backend, the default `kokoro-reader-backend', is
irodori.  The server synthesizes at 1x and time-stretches to this speed."
  :type 'number
  :group 'my-read)

(defcustom my/read-irodori-voice "default"
  "Irodori voice for both Japanese and English.
\"default\" clones a clip Irodori generated itself without a reference,
so the voice stays the same from sentence to sentence and no recording is
needed.  \"asuka\" clones companion-implementations/assets/asuka.wav."
  :type '(choice (const "default") (const "asuka") string)
  :group 'my-read)

(defcustom my/read-japanese-macos-voice "Kyoko"
  "macOS voice used when a center-pane EPUB or PDF contains Japanese text.

Used when `my/read-japanese-speech-backend' is macos."
  :type '(choice (const :tag "System default" nil) string)
  :group 'my-read)

(defcustom my/read-japanese-macos-rate 540
  "Japanese macOS reading rate in words per minute.
Use `my-read-change-speed' to also update open reading buffers."
  :type 'integer
  :group 'my-read)

(defcustom my/read-english-macos-rate 180
  "English macOS reading rate in words per minute.
Use `my-read-change-speed' to also update open reading buffers."
  :type 'integer
  :group 'my-read)

(defvar-local my/read-http-auto-language nil
  "Non-nil in hidden PDF speech buffers: use server language detection by default.")

(defvar-local my/read-source-language nil
  "Detected source language for the current reading buffer, or nil.")

(defun my/read--buffer-contains-japanese-p ()
  "Return non-nil when the current buffer contains Japanese script."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (point-min))
      (re-search-forward "[ぁ-んァ-ヶ一-龠々]" nil t))))

(defvar-local my/read-speech-language-override nil
  "Manual speech language for this buffer: nil (automatic), ja, or en.
The override lasts until changed or the buffer is closed, including EWW
navigation and redisplay in the same buffer.")

(defun my/read--configure-speech-language (&optional detected-language)
  "Configure speech, preferring the buffer's explicit language selection.
Use DETECTED-LANGUAGE when supplied, otherwise inspect the buffer text."
  (if (or (eq my/read-speech-language-override 'ja)
          (and (null my/read-speech-language-override)
               (if detected-language
                   (equal detected-language "ja")
                 (my/read--buffer-contains-japanese-p))))
      (progn
        (setq-local my/read-source-language "ja"
                    kokoro-reader-backend my/read-japanese-speech-backend
                    kokoro-reader-macos-voice my/read-japanese-macos-voice
                    kokoro-reader-macos-rate my/read-japanese-macos-rate)
        (kill-local-variable 'kokoro-reader-model)
        (pcase my/read-japanese-speech-backend
          ('irodori
           (setq-local kokoro-reader-model "irodori-tts"
                       kokoro-reader-voice my/read-irodori-voice
                       kokoro-reader-lang-code "j"
                       kokoro-reader-speed my/read-japanese-irodori-speed))
          ('kokoro
           (setq-local kokoro-reader-voice my/read-japanese-kokoro-voice
                       kokoro-reader-lang-code "j"
                       kokoro-reader-speed my/read-japanese-kokoro-speed))
          (_
           (dolist (variable '(kokoro-reader-voice kokoro-reader-lang-code
                                                   kokoro-reader-speed))
             (kill-local-variable variable)))))
    (setq-local my/read-source-language
                (if (eq my/read-speech-language-override 'en)
                    "en"
                  (or detected-language "en")))
    (kill-local-variable 'kokoro-reader-backend)
    (dolist (variable '(kokoro-reader-model kokoro-reader-voice kokoro-reader-lang-code
                                            kokoro-reader-speed))
      (kill-local-variable variable))
    ;; The global kokoro-reader-* values are the English Kokoro profile;
    ;; Irodori keeps its own voice and speed so either can be switched back.
    (when (eq (default-value 'kokoro-reader-backend) 'irodori)
      (setq-local kokoro-reader-model "irodori-tts"
                  kokoro-reader-voice my/read-irodori-voice
                  kokoro-reader-speed my/read-english-irodori-speed))
    (kill-local-variable 'kokoro-reader-macos-voice)
    (if (equal my/read-source-language "en")
        (setq-local kokoro-reader-macos-rate my/read-english-macos-rate)
      (kill-local-variable 'kokoro-reader-macos-rate))))

(defun my-read-set-speech-language (language)
  "Set the current Org or KINDLE/EWW/TEXT/EPUB buffer's speech LANGUAGE.
LANGUAGE is ja, en, or nil for automatic detection.  Stop current playback
and discard prefetched audio; press SPC or s to resume at the current point.
In a standalone Org buffer, resume with `my-read-org-buffer'.
The selection survives Kindle page turns and EWW navigation
until reset or closed."
  (interactive
   (list (pcase (completing-read "読み上げ言語: " '("ja" "en" "auto") nil t)
           ("ja" 'ja) ("en" 'en) (_ nil))))
  (unless (memq language '(nil ja en))
    (user-error "言語は ja、en、または nil を指定してください"))
  (unless (or (derived-mode-p 'org-mode)
              (and (my/read--center-window-active-p)
               (or (derived-mode-p 'eww-mode 'nov-mode 'my-read-k-document-mode 'pdf-view-mode 'doc-view-mode)
                   (my/read--text-file-buffer-p))))
    (user-error "Orgバッファまたはmy-readのKINDLE・PDF・EWW・TEXT・EPUB本文で実行してください"))
  (english-reading-mode-stop-continuous)
  (setq-local my/read-speech-language-override language)
  (if (derived-mode-p 'my-read-k-document-mode)
      (my-read-k--configure-buffer-language my-read-k--current-result)
    (my/read--configure-speech-language))
  (when (and (derived-mode-p 'pdf-view-mode 'doc-view-mode)
             (buffer-live-p english-reading-mode--pdf-text-buffer))
    (with-current-buffer english-reading-mode--pdf-text-buffer
      (setq-local my/read-speech-language-override language)
      (my/read--configure-speech-language)))
  (when (derived-mode-p 'eww-mode)
    (add-hook 'eww-after-render-hook #'my/read--configure-speech-language nil t))
  (message "読み上げ言語: %s（%s）"
           (pcase language ('ja "日本語") ('en "英語") (_ "自動判定"))
           (if (derived-mode-p 'org-mode)
               "M-x my-read-org-buffer で読み上げ"
             "SPC または s で再開")))

(defun my-read-use-japanese-speech ()
  "Select the configured Japanese speech engine for this Org or reader buffer."
  (interactive)
  (my-read-set-speech-language 'ja))

(defun my-read-use-auto-speech ()
  "Restore automatic language detection for this reading buffer."
  (interactive)
  (my-read-set-speech-language nil))

(add-hook 'english-reading-mode-pdf-text-buffer-hook
          #'my/read--configure-speech-language)

(defun my/read--stop-language-speech (language)
  "Stop active or warming speech only when it belongs to LANGUAGE."
  (let ((active-buffers
         (list (plist-get english-reading-mode--continuous-state :buffer)
               (and (overlayp kokoro-reader--overlay)
                    (overlay-buffer kokoro-reader--overlay)))))
    (when (cl-some (lambda (buffer)
                     (and (buffer-live-p buffer)
                          (equal (buffer-local-value 'my/read-source-language buffer)
                                 language)))
                   active-buffers)
      (english-reading-mode-stop-continuous))))

(defun my-read-set-japanese-speech-backend (backend)
  "Select Japanese BACKEND (kokoro, irodori or macos) for this session.
Stop Japanese speech and update existing Japanese reading buffers.
Resume with SPC or s.  English speech settings remain unchanged."
  (interactive
   (list (intern (completing-read "日本語の音声エンジン: "
                                  '("kokoro" "irodori" "macos") nil t nil nil
                                  (symbol-name my/read-japanese-speech-backend)))))
  (unless (memq backend '(kokoro irodori macos))
    (user-error "音声エンジンは kokoro、irodori または macos を指定してください"))
  (my/read--stop-language-speech "ja")
  (setq my/read-japanese-speech-backend backend)
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (equal my/read-source-language "ja")
        (my/read--configure-speech-language "ja"))))
  (message "日本語の音声エンジン: %s（SPC または s で再開）" backend))

(defun my-read-set-english-speech-backend (backend)
  "Select English BACKEND (kokoro, irodori or macos) for this session.
Stop English speech and update existing English reading buffers.
Resume with SPC or s.  Japanese speech settings remain unchanged."
  (interactive
   (list (intern (completing-read "英語の音声エンジン: "
                                  '("kokoro" "irodori" "macos") nil t nil nil
                                  (symbol-name (default-value 'kokoro-reader-backend))))))
  (unless (memq backend '(kokoro irodori macos))
    (user-error "音声エンジンは kokoro、irodori または macos を指定してください"))
  (my/read--stop-language-speech "en")
  (set-default 'kokoro-reader-backend backend)
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      ;; Other detected languages (fr, zh, ...) also use the English profile.
      (when (and my/read-source-language
                 (not (equal my/read-source-language "ja")))
        (my/read--configure-speech-language my/read-source-language))))
  (message "英語の音声エンジン: %s（SPC または s で再開）" backend))

;;; Speed: always the engine that speaks the text being read

(require 'ucs-normalize)

(defvar reader-http-speech-transport-mode)
(declare-function reader-http-speech-transport--auto-language-p
                  "reader-http-speech-transport" ())
(declare-function english-reading-mode-current-text-location
                  "english-reading-pdf" (&optional buffer))

(defcustom my/read-speed-change-resume t
  "Non-nil means a speed change restarts continuous reading at once.
Reading resumes at the current sentence with the new speed.  When nil,
matching speech only stops; resume with SPC or s.  A single sentence
\(SPC or j) only stops either way."
  :type 'boolean
  :group 'my-read)

(defconst my/read-speed-multiplier-step 0.25
  "Step used by `my-read-speed-up' and `my-read-speed-down' for multipliers.")

(defconst my/read-speed-rate-step-ratio 0.1
  "Fraction of the current macOS rate used as one wpm step.")

(defvar my/read-speed-step-resume-delay 0.5
  "Idle seconds after the last speed step before reading restarts.
Repeated `my-read-speed-up' or `my-read-speed-down' presses restart only
once, so the server does not render the same chunk for every press.")

(defvar my/read--speed-resume-timer nil
  "Idle timer that restarts continuous reading after speed steps.")

(defvar my/read--speed-resume-state nil
  "Continuous-reading state waiting for `my/read--speed-resume-timer'.")

(defun my/read--speed-multiplier-max (backend)
  "Return the largest speed multiplier BACKEND accepts.
Irodori is stretched after 1x synthesis, so it can go faster than Kokoro."
  (if (eq backend 'irodori) 3.0 2.0))

(defconst my/read--server-japanese-regexp
  (rx (any (#x3041 . #x3096) (#x309d . #x309f) (#x30a1 . #x30fa)
           (#x30fd . #x30ff) (#x31f0 . #x31ff) (#x3400 . #x4dbf)
           (#x4e00 . #x9fff) (#xf900 . #xfaff) (#x20000 . #x323af)))
  "Japanese characters, as `detect_language' in speech_http/server.py.")

(defun my/read--text-language (text)
  "Return \"ja\", \"en\" or nil for TEXT, using the HTTP server's rule.
TEXT is NFKC-normalized first.  nil means TEXT has neither Japanese nor
Latin letters, so the server falls back to the buffer's language."
  (when (stringp text)
    (let ((normalized (ucs-normalize-NFKC-string text))
          (case-fold-search nil))
      (cond ((string-match-p my/read--server-japanese-regexp normalized) "ja")
            ((string-match-p "[A-Za-z]" normalized) "en")))))

(defun my/read--speech-text-near-point ()
  "Return the text that would be spoken next in the current buffer."
  (if (and (eq (plist-get english-reading-mode--active-speech :buffer)
               (current-buffer))
           (plist-get english-reading-mode--active-speech :text))
      (plist-get english-reading-mode--active-speech :text)
    (let ((bounds (or (ignore-errors
                        (and (fboundp 'english-reading-mode--sentence-bounds-at-point)
                             (english-reading-mode--sentence-bounds-at-point)))
                      (bounds-of-thing-at-point 'sentence))))
      (when bounds
        (buffer-substring-no-properties (car bounds) (cdr bounds))))))

(defun my/read--pdf-view-buffer-p (buffer)
  "Return non-nil when BUFFER shows a PDF with pdf-view or DocView."
  (with-current-buffer buffer
    (derived-mode-p 'pdf-view-mode 'doc-view-mode)))

(defun my/read--pdf-owner (text-buffer)
  "Return the PDF view buffer whose hidden text buffer is TEXT-BUFFER."
  (cl-find-if (lambda (buffer)
                (and (local-variable-p 'english-reading-mode--pdf-text-buffer buffer)
                     (eq (buffer-local-value 'english-reading-mode--pdf-text-buffer
                                             buffer)
                         text-buffer)))
              (buffer-list)))

(defun my/read--speech-buffer (buffer)
  "Return the buffer whose text BUFFER speaks.
A PDF shown with pdf-view or DocView speaks its hidden text buffer."
  (with-current-buffer buffer
    (if (and (derived-mode-p 'pdf-view-mode 'doc-view-mode)
             (buffer-live-p (bound-and-true-p english-reading-mode--pdf-text-buffer)))
        english-reading-mode--pdf-text-buffer
      buffer)))

(defun my/read--pdf-speech-text (pdf)
  "Return the text PDF speaks now or next, at its reading position.
The hidden text buffer's point is not the reading position, so use the
sentence being spoken or the PDF text cursor.  This extracts the text
layer when it does not exist yet."
  (let ((text-buffer (buffer-local-value 'english-reading-mode--pdf-text-buffer pdf))
        (speech english-reading-mode--active-speech))
    (if (and (plist-get speech :text)
             (memq (plist-get speech :buffer) (list pdf text-buffer)))
        (plist-get speech :text)
      (car (ignore-errors (english-reading-mode-current-text-location pdf))))))

(defun my/read--speaking-buffers ()
  "Return live buffers that are speaking or reading continuously."
  (delete-dups
   (cl-remove-if-not
    #'buffer-live-p
    (list (plist-get english-reading-mode--active-speech :buffer)
          (and (overlayp kokoro-reader--overlay)
               (overlay-buffer kokoro-reader--overlay))
          (plist-get english-reading-mode--continuous-state :buffer)))))

(defun my/read--reading-buffer-p (buffer)
  "Return non-nil when BUFFER is a reading document rather than a utility pane."
  (with-current-buffer buffer
    (or my/read-speech-language-override
        my/read-source-language
        my/read-http-auto-language
        (derived-mode-p 'pdf-view-mode 'doc-view-mode 'eww-mode 'nov-mode
                        'my-read-k-document-mode))))

(defun my/read--speed-target-buffer ()
  "Return the buffer whose speech a speed command should change.
Prefer the speech in progress (or waiting to restart after a speed
step), then the current reading buffer, then the my-read center window,
so commands run from Lookup or notes still apply to the book."
  (or (car (my/read--speaking-buffers))
      (let ((pending (plist-get my/read--speed-resume-state :buffer)))
        (and (timerp my/read--speed-resume-timer) (buffer-live-p pending) pending))
      (and (my/read--reading-buffer-p (current-buffer)) (current-buffer))
      (let ((window (and (fboundp 'my/read-center-window)
                         (ignore-errors (my/read-center-window)))))
        (and (window-live-p window) (window-buffer window)))
      (current-buffer)))

(defun my/read--default-speech-backend (language)
  "Return the configured backend for LANGUAGE (\"ja\" or \"en\")."
  (if (equal language "ja")
      my/read-japanese-speech-backend
    (default-value 'kokoro-reader-backend)))

(defun my/read--speech-context (&optional buffer)
  "Return a plist describing the speech of BUFFER's current text.
:language is \"ja\" or \"en\" and :backend the engine.  :buffer is the
buffer whose settings build the request; a PDF view stands for its
hidden text buffer.  :auto is non-nil when the HTTP server detects the
language: it then picks the profile per chunk from the configured
defaults, so the text being read decides.  Otherwise the engine already
configured in the buffer decides, which may differ from
`my/read-japanese-speech-backend'.  For a PDF the text comes from its
reading position, which may extract the text layer; nothing else
changes."
  (let* ((buffer (or buffer (current-buffer)))
         (pdf (if (my/read--pdf-view-buffer-p buffer) buffer (my/read--pdf-owner buffer)))
         (pdf-text (and pdf
                        (not (memq (buffer-local-value 'my/read-speech-language-override pdf)
                                   '(ja en)))
                        (my/read--pdf-speech-text pdf))))
    (with-current-buffer (if pdf (my/read--speech-buffer pdf) buffer)
      (let* ((auto (and (bound-and-true-p reader-http-speech-transport-mode)
                        (fboundp 'reader-http-speech-transport--auto-language-p)
                        (reader-http-speech-transport--auto-language-p)
                        t))
             (text-language
              (and auto (my/read--text-language
                         (if pdf pdf-text (my/read--speech-text-near-point)))))
             (language
              (cond ((memq my/read-speech-language-override '(ja en))
                     (symbol-name my/read-speech-language-override))
                    (text-language)
                    ;; The server's fallback, and the profile of buffers
                    ;; configured for a language.  A buffer never configured
                    ;; speaks with the global (English) settings.
                    ((equal my/read-source-language "ja") "ja")
                    (t "en"))))
        (list :language language
              :backend (if (and (not auto) (local-variable-p 'kokoro-reader-backend))
                           kokoro-reader-backend
                         (my/read--default-speech-backend language))
              :buffer (current-buffer)
              :auto auto)))))

(defun my/read--speech-profile (&optional buffer)
  "Return (LANGUAGE BACKEND) that would speak BUFFER's current text.
See `my/read--speech-context'."
  (let ((context (my/read--speech-context buffer)))
    (list (plist-get context :language) (plist-get context :backend))))

(defun my/read--speed-variable (language backend)
  "Return the setting holding LANGUAGE's speed for BACKEND."
  (pcase (list language backend)
    (`("ja" irodori) 'my/read-japanese-irodori-speed)
    (`("ja" kokoro) 'my/read-japanese-kokoro-speed)
    (`("ja" macos) 'my/read-japanese-macos-rate)
    (`("en" irodori) 'my/read-english-irodori-speed)
    (`("en" kokoro) 'kokoro-reader-speed)
    (`("en" macos) 'my/read-english-macos-rate)
    (_ (user-error "%sの音声エンジン %s には速度設定がありません"
                   (my/read--speech-language-name language) backend))))

(defun my/read--current-speed (context)
  "Return the speed the engine in speech CONTEXT uses now.
Outside server language detection the buffer's own value is sent, even
when it differs from the global setting (for example after re-evaluating
an init `setq')."
  (let* ((language (plist-get context :language))
         (backend (plist-get context :backend))
         (buffer (plist-get context :buffer))
         (local (if (eq backend 'macos) 'kokoro-reader-macos-rate 'kokoro-reader-speed)))
    (if (and (not (plist-get context :auto))
             (buffer-live-p buffer)
             (equal (buffer-local-value 'my/read-source-language buffer) language)
             (local-variable-p local buffer))
        (buffer-local-value local buffer)
      (default-value (my/read--speed-variable language backend)))))

(defun my/read--speech-language-name (language)
  "Return the Japanese display name of LANGUAGE."
  (if (equal language "ja") "日本語" "英語"))

(defun my/read--speech-backend-name (backend)
  "Return the display name of BACKEND."
  (pcase backend
    ('irodori "Irodori") ('kokoro "Kokoro") ('macos "macOS say")
    (_ (format "%s" backend))))

(defun my/read--format-speed (backend value)
  "Format speed VALUE with BACKEND's unit."
  (if (eq backend 'macos)
      (format "%d語/分" (round value))
    (let ((text (format "%.2f" value)))
      (concat (replace-regexp-in-string "\\([.][0-9]\\)0\\'" "\\1" text) "倍"))))

(defun my/read--speed-prompt (language backend)
  "Return the minibuffer prompt for LANGUAGE's BACKEND speed."
  (format "%s %s の速度（%s）: "
          (my/read--speech-language-name language)
          (my/read--speech-backend-name backend)
          (if (eq backend 'macos) "毎分語数"
            (format "0.5〜%.1f倍" (my/read--speed-multiplier-max backend)))))

(defun my/read--validate-speed (backend value)
  "Signal a user error unless VALUE is a valid speed for BACKEND."
  (if (eq backend 'macos)
      (unless (and (integerp value) (> value 0))
        (user-error "速度は正の整数で入力してください"))
    (let ((max-speed (my/read--speed-multiplier-max backend)))
      (unless (and (numberp value) (<= 0.5 value max-speed))
        (user-error "音声合成の速度は0.5〜%.1fで入力してください" max-speed)))))

(defun my/read--stop-speech-using (language backend)
  "Stop speech read by LANGUAGE's BACKEND.
With server language detection every chunk's request carries the
default engine of both languages, so that speech counts too.  Return nil
when nothing stopped, the continuous-reading state when it was live (so
it can resume), or t otherwise."
  (when (cl-some (lambda (buffer)
                   (let ((context (my/read--speech-context buffer)))
                     (or (and (equal (plist-get context :language) language)
                              (eq (plist-get context :backend) backend))
                         (and (plist-get context :auto)
                              (eq backend (my/read--default-speech-backend language))))))
                 (my/read--speaking-buffers))
    (let ((state (and english-reading-mode--continuous-state
                      (english-reading-mode--continuous-live-p)
                      english-reading-mode--continuous-state)))
      (english-reading-mode-stop-continuous)
      (or state t))))

(defun my/read--resume-continuous (state)
  "Restart continuous reading saved in STATE at its current position.
Return non-nil when reading restarted."
  (let ((buffer (plist-get state :buffer))
        (window (plist-get state :window))
        (frame (plist-get state :frame)))
    (when (and (buffer-live-p buffer) (window-live-p window) (frame-live-p frame))
      (condition-case err
          (let ((restart
                 (lambda ()
                   (with-selected-frame frame
                     (with-selected-window window
                       (with-current-buffer buffer
                         (english-reading-mode-continuous-read)))))))
            (if (and (my/read--pdf-view-buffer-p buffer)
                     (fboundp 'english-reading-mode--pdf-continuous-source-p))
                ;; Keep the PDF reading position.  With no continuous state,
                ;; :prepare would reset it to the page at the top of the
                ;; window, which in roll mode can still be the previous page.
                (let ((owns (symbol-function
                             'english-reading-mode--pdf-continuous-source-p)))
                  (cl-letf (((symbol-function
                              'english-reading-mode--pdf-continuous-source-p)
                             (lambda ()
                               (or (eq (current-buffer) buffer) (funcall owns)))))
                    (funcall restart)))
              (funcall restart))
            t)
        (error
         (message "連続読み上げを再開できません: %s" (error-message-string err))
         nil)))))

(defun my/read--take-pending-resume ()
  "Cancel a pending restart after speed steps and return its state."
  (when (timerp my/read--speed-resume-timer)
    (cancel-timer my/read--speed-resume-timer))
  (prog1 (and my/read--speed-resume-timer my/read--speed-resume-state)
    (setq my/read--speed-resume-timer nil
          my/read--speed-resume-state nil)))

(defun my/read--resume-after-speed-steps ()
  "Restart reading stopped by speed steps, unless it started again."
  (let ((state my/read--speed-resume-state))
    (setq my/read--speed-resume-timer nil
          my/read--speed-resume-state nil)
    ;; `english-reading-mode-continuous-read' toggles: never stop reading
    ;; that the user restarted by hand meanwhile.
    (unless (or english-reading-mode--continuous-state
                english-reading-mode--active-speech)
      (my/read--resume-continuous state))))

(defun my/read--set-speech-speed (language backend value &optional defer-resume)
  "Set LANGUAGE's speed for BACKEND to VALUE for this session.
VALUE is words per minute for macOS, otherwise a multiplier from 0.5 to
`my/read--speed-multiplier-max'.  Update open buffers of LANGUAGE that use
BACKEND.  Continuous reading using that engine restarts at the current
sentence when `my/read-speed-change-resume' is non-nil; otherwise, and
for a single sentence, it only stops.  With DEFER-RESUME, restart after
`my/read-speed-step-resume-delay' idle seconds so repeated steps restart
once."
  (let ((variable (my/read--speed-variable language backend)))
    (my/read--validate-speed backend value)
    (let* ((stopped (my/read--stop-speech-using language backend))
           (pending (my/read--take-pending-resume))
           (state (cond ((consp stopped) stopped) (pending) (t stopped)))
           (resumed nil))
      (set-default variable value)
      (dolist (buffer (buffer-list))
        (with-current-buffer buffer
          (when (if (equal language "ja")
                    (equal my/read-source-language "ja")
                  ;; Other detected languages also use the English profile.
                  (and my/read-source-language
                       (not (equal my/read-source-language "ja"))))
            (if (eq backend 'macos)
                (setq-local kokoro-reader-macos-rate value)
              ;; English buffers follow the global `kokoro-reader-speed';
              ;; a buffer-local copy would hide later global changes.
              (when (and (eq (if (local-variable-p 'kokoro-reader-backend)
                                 kokoro-reader-backend
                               (my/read--default-speech-backend language))
                             backend)
                         (or (equal language "ja")
                             (local-variable-p 'kokoro-reader-speed)))
                (setq-local kokoro-reader-speed value))))))
      (when (and (consp state) my/read-speed-change-resume)
        (if defer-resume
            (setq my/read--speed-resume-state state
                  my/read--speed-resume-timer
                  (run-with-idle-timer my/read-speed-step-resume-delay nil
                                       #'my/read--resume-after-speed-steps)
                  resumed 'later)
          (setq resumed (my/read--resume-continuous state))))
      (message "%s %s: %s（%s）"
               (my/read--speech-language-name language)
               (my/read--speech-backend-name backend)
               (my/read--format-speed backend value)
               (cond ((eq resumed 'later) "まもなく新しい速度で再開します")
                     (resumed "新しい速度で再開しました")
                     (state "SPC または s で再開")
                     (t "次の再生から適用")))
      value)))

(defun my/read--language-speed-profile (language)
  "Return (LANGUAGE BACKEND) used for LANGUAGE in the current context."
  (let ((profile (my/read--speech-profile (my/read--speed-target-buffer))))
    (if (equal (car profile) language)
        profile
      (list language (my/read--default-speech-backend language)))))

(defun my-read-change-japanese-speed (rate)
  "Set Japanese speed to RATE, independently of English.
The engine is the one reading Japanese now (Irodori or Kokoro: a
multiplier; macOS: words per minute).  Interactively, use
`my-read-change-speed'."
  (apply #'my/read--set-speech-speed
         (append (my/read--language-speed-profile "ja") (list rate))))

(defun my-read-change-english-speed (rate)
  "Set English speed to RATE, independently of Japanese.
Irodori and Kokoro take a multiplier; macOS takes words per minute.
Interactively, use `my-read-change-speed'."
  (apply #'my/read--set-speech-speed
         (append (my/read--language-speed-profile "en") (list rate))))

(defun my-read-change-speed (rate &optional language backend)
  "Change the speed of the engine reading the current text to RATE.
The target is the speech in progress, else this reading buffer, else the
center reading window.  Irodori (0.5-3.0) and Kokoro (0.5-2.0) take a
multiplier; macOS say takes words per minute.  Only that engine's setting
changes.  Continuous reading using it restarts at the current sentence
\(see `my/read-speed-change-resume'); a single sentence only stops.
LANGUAGE (\"ja\" or \"en\") and BACKEND name the engine; interactively
they are the ones the prompt shows, so the change cannot move to another
engine while you type."
  (interactive
   (let ((context (my/read--speech-context (my/read--speed-target-buffer))))
     (list (read-number (my/read--speed-prompt (plist-get context :language)
                                               (plist-get context :backend))
                        (my/read--current-speed context))
           (plist-get context :language)
           (plist-get context :backend))))
  (unless (and language backend)
    (pcase-setq `(,language ,backend)
                (my/read--speech-profile (my/read--speed-target-buffer))))
  (my/read--set-speech-speed language backend rate))

(defun my/read--step-speed (direction)
  "Change the current engine's speed by one step in DIRECTION (1 or -1)."
  (let* ((context (my/read--speech-context (my/read--speed-target-buffer)))
         (language (plist-get context :language))
         (backend (plist-get context :backend))
         (current (my/read--current-speed context))
         (macos (eq backend 'macos))
         (high (and (not macos) (my/read--speed-multiplier-max backend))))
    (if (if (> direction 0)
            (and high (>= current high))
          (<= current (if macos 1 0.5)))
        (message "%s %s: %s（%s）"
                 (my/read--speech-language-name language)
                 (my/read--speech-backend-name backend)
                 (my/read--format-speed backend current)
                 (if (> direction 0) "上限です" "下限です"))
      (my/read--set-speech-speed
       language backend
       (if macos
           (let ((old (max 1 (round current))))
             (max 1 (+ old (* direction
                              (max 1 (round (* old my/read-speed-rate-step-ratio)))))))
         (min high (max 0.5 (/ (round (* 100 (+ current (* direction
                                                           my/read-speed-multiplier-step))))
                               100.0))))
       t))))

(defun my-read-speed-up ()
  "Make the engine reading the current text faster by one step.
Multipliers step by 0.25 within the engine's limit; macOS say steps by
10% of its words per minute.  Reading restarts once you stop pressing."
  (interactive)
  (my/read--step-speed 1))

(defun my-read-speed-down ()
  "Make the engine reading the current text slower by one step.
Multipliers step by 0.25 down to 0.5; macOS say steps by 10% of its
words per minute.  Reading restarts once you stop pressing."
  (interactive)
  (my/read--step-speed -1))

(defvar-keymap my-read-speed-repeat-map
  :doc "Repeat `my-read-speed-up' and `my-read-speed-down' with + and -."
  :repeat t
  "+" #'my-read-speed-up
  "=" #'my-read-speed-up
  "-" #'my-read-speed-down)

(keymap-set english-reading-mode-map "C-c +"
            '(menu-item "Faster speech" my-read-speed-up
                        :filter english-reading-mode--filter-key-binding))

(keymap-set english-reading-mode-map "C-c -"
            '(menu-item "Slower speech" my-read-speed-down
                        :filter english-reading-mode--filter-key-binding))

(defun my-read-restart-japanese-speech ()
  "Restart the resident speech engine and discard stale continuous playback."
  (interactive)
  ;; Kill first: a wedged bridge may not consume even its stop command.
  ;; Detach its sentinel before creating the replacement process.
  (let ((process kokoro-reader--macos-bridge-process))
    (setq kokoro-reader--macos-bridge-process nil
          kokoro-reader--macos-bridge-ready-p nil
          kokoro-reader--macos-bridge-fragment "")
    (when (process-live-p process)
      (delete-process process)))
  (english-reading-mode-stop-continuous)
  (kokoro-reader--ensure-macos-bridge))

(provide 'my-read-speech-settings)
;;; my-read-speech-settings.el ends here
