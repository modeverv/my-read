;;; reader-kindle-tests.el --- Kindle regressions -*- lexical-binding: t; -*-

(require 'reader-test-helpers)

(ert-deftest my-read-k-process-filter-assembles-partial-and-multiple-lines ()
  (my-read-k-test--isolated
   (let ((seen nil))
     (puthash 1 (lambda (response)
                  ;; Deliberately clobber match data inside the callback.
                  (string-match "x" "x")
                  (push (my-read-k--alist-get 'id response) seen))
              my-read-k--callbacks)
     (puthash 2 (lambda (response) (push (my-read-k--alist-get 'id response) seen))
              my-read-k--callbacks)
     (my-read-k--process-filter nil "{\"id\":1,\"ok\":true")
     (should-not seen)
     (my-read-k--process-filter nil "}\n{\"id\":2,\"ok\":true}\n")
     (should (equal seen '(2 1)))
     (should (string-empty-p my-read-k--process-output)))))

(ert-deftest my-read-k-stale-generation-does-not-replace-buffer ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert "newer page")
     (setq my-read-k--buffer (current-buffer)
           my-read-k--generation 5
           my-read-k--busy-p t)
     (my-read-k--finish-page-request
      '((ok . t) (result . ((text . "old page")))) 4 'next nil)
     (should (equal (buffer-string) "newer page"))
     (should my-read-k--busy-p))))

(ert-deftest my-read-k-current-error-clears-busy-and-enters-error-state ()
  (my-read-k-test--isolated
   (setq my-read-k--generation 2 my-read-k--busy-p t my-read-k--state 'busy)
   (my-read-k--finish-page-request
    '((ok . nil) (error . ((code . "NO_TEXT") (message . "No text"))))
    2 'refresh nil)
   (should-not my-read-k--busy-p)
   (should (eq my-read-k--state 'error))
   (should (equal (plist-get my-read-k--last-error :code) "NO_TEXT"))))

(ert-deftest my-read-k-page-replacement-keeps-normal-read-only-text ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (setq my-read-k--buffer (current-buffer))
     (my-read-k--apply-page
      '((text . "First sentence.\n\nSecond sentence.")
        (fingerprint . "abc") (ocrMs . 12) (lines . nil))
      'next nil)
     (should buffer-read-only)
     (should (equal (buffer-string) "First sentence.\nSecond sentence.\n"))
     (should (equal (thing-at-point 'word t) "First"))
     (should (equal my-read-k--last-fingerprint "abc"))
     (should (equal (my-read-k--alist-get 'text my-read-k--current-result)
                    "First sentence.\n\nSecond sentence.")))))

(ert-deftest my-read-k-formats-accessibility-text-one-sentence-per-line ()
  (should
   (equal
    (my-read-k--one-sentence-per-line
     "Prologue \u201cReady, Sousuke? We need paper.\u201d Chidori spoke to Mr. Sayama. He nodded.")
    (string-join '("Prologue"
                   "\u201cReady, Sousuke?"
                   "We need paper.\u201d"
                   "Chidori spoke to Mr. Sayama."
                   "He nodded.")
                 "\n"))))

(ert-deftest my-read-k-mode-keeps-kindle-buffer-read-only ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (my-read-k-mode 1)
     (should buffer-read-only)
     (my-read-k-mode -1)
     (should-not buffer-read-only))))

(ert-deftest my-read-k-uses-title-or-asin-for-target-identifier ()
  (should (equal (my-read-k--target-book-name
                  "A Real Book Title"
                  "https://read.amazon.co.jp/?asin=B012345678")
                 "A Real Book Title"))
  (should (equal (my-read-k--target-book-name
                  "Kindle Cloud Reader"
                  "https://read.amazon.co.jp/?asin=B012345678&foo=1")
                 "Kindle-B012345678")))

(ert-deftest my-read-k-next-request-increments-generation-once ()
  (my-read-k-test--isolated
   (let (sent)
     (cl-letf (((symbol-function 'my-read-k--send)
                (lambda (command _params _callback generation)
                  (setq sent (list command generation)))))
       (my-read-k--request-page 'next)
       (should (equal sent '("next" 1)))
       (should my-read-k--busy-p)
       (should (= my-read-k--generation 1))))))

(ert-deftest my-read-k-next-consumes-cache-and-advances-app ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (setq my-read-k--buffer (current-buffer)
           my-read-k--state 'attached
           my-read-k--last-fingerprint "source"
           my-read-k--current-result
           '((fingerprint . "source") (text . "Current"))
           my-read-k--prefetch-source-fingerprint "source"
           my-read-k--prefetch-queue
           '(((fingerprint . "next") (text . "Cached next") (ocrMs . 7))
             ((fingerprint . "after-next") (text . "Cached after next") (ocrMs . 8))))
     (let (applied sent)
       (cl-letf (((symbol-function 'my-read-k--apply-page)
                  (lambda (result direction speak)
                    (setq applied (list result direction speak))))
                 ((symbol-function 'my-read-k--send)
                  (lambda (command _params _callback generation)
                    (setq sent (list command generation)))))
         (my-read-k--request-page 'next nil)
         (should (equal (cdr applied) '(next nil)))
         (should (equal sent '("advanceNext" 1)))
         (should my-read-k--sync-busy-p)
         (should (= (length my-read-k--prefetch-queue) 1))
         (should (equal (my-read-k--alist-get
                         'fingerprint (car my-read-k--prefetch-queue))
                        "after-next"))
         (should (equal my-read-k--prefetch-source-fingerprint "next")))))))

(ert-deftest my-read-k-next-cache-remembers-current-page-for-instant-back ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (setq my-read-k--buffer (current-buffer)
           my-read-k--state 'attached
           my-read-k--last-fingerprint "current"
           my-read-k--current-result
           '((fingerprint . "current") (text . "Current page"))
           my-read-k--prefetch-source-fingerprint "current"
           my-read-k--prefetch-queue
           '(((fingerprint . "next") (text . "Next page"))))
     (cl-letf (((symbol-function 'my-read-k--send)
                (lambda (&rest _) nil)))
       (my-read-k--request-page 'next)
       (should (equal (buffer-string) "Next page\n"))
       (should (my-read-k--history-valid-p))
       (should (equal (my-read-k--alist-get
                       'fingerprint (car my-read-k--back-queue))
                      "current"))))))

(ert-deftest my-read-k-prev-consumes-history-and-restores-forward-cache ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (setq my-read-k--buffer (current-buffer)
           my-read-k--state 'attached
           my-read-k--last-fingerprint "current"
           my-read-k--current-result
           '((fingerprint . "current") (text . "Current page"))
           my-read-k--back-source-fingerprint "current"
           my-read-k--back-queue
           '(((fingerprint . "previous") (text . "Previous page"))))
     (let (sent)
       (cl-letf (((symbol-function 'my-read-k--send)
                  (lambda (command _params _callback generation)
                    (setq sent (list command generation)))))
         (my-read-k--request-page 'prev)
         (should (equal (buffer-string) "Previous page\n"))
         (should (equal sent '("advancePrev" 1)))
         (should my-read-k--sync-busy-p)
         (should (my-read-k--prefetch-valid-p))
         (should (equal (my-read-k--alist-get
                         'fingerprint (car my-read-k--prefetch-queue))
                        "current")))))))

(ert-deftest my-read-k-history-keeps-only-two-nearest-pages ()
  (my-read-k-test--isolated
   (let ((my-read-k-history-count 2)
         (my-read-k--last-fingerprint "page-4"))
     (setq my-read-k--back-queue
           '(((fingerprint . "page-2")) ((fingerprint . "page-1"))))
     (my-read-k--remember-transition '((fingerprint . "page-3")) 'next)
     (should (equal (mapcar (lambda (page)
                              (my-read-k--alist-get 'fingerprint page))
                            my-read-k--back-queue)
                    '("page-3" "page-2")))
     (should (equal my-read-k--back-source-fingerprint "page-4")))))

(ert-deftest my-read-k-successful-advance-refills-two-page-queue ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (setq my-read-k--buffer (current-buffer)
           my-read-k--state 'syncing
           my-read-k--sync-busy-p t
           my-read-k--generation 4
           my-read-k--last-fingerprint "current"
           my-read-k--prefetch-queue
           '(((fingerprint . "next") (text . "Next")))
           my-read-k--prefetch-source-fingerprint "current")
     (let (sent)
       (cl-letf (((symbol-function 'my-read-k--send)
                  (lambda (command params _callback generation)
                    (setq sent (list command
                                     (my-read-k--alist-get 'prefetchCount params)
                                     generation)))))
         (my-read-k--finish-advance
          '((ok . t) (result . ((fingerprint . "current"))))
          4 "current" 'next)
         (should (equal sent '("prefetchNext" 2 4)))
         (should my-read-k--prefetch-busy-p)
         (should-not my-read-k--sync-busy-p))))))

(ert-deftest my-read-k-forward-within-buffer-reuses-next-sentence-movement ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert "One sentence. Another sentence.")
     (goto-char (point-min))
     (let ((calls 0))
       (cl-letf (((symbol-function 'english-reading-mode-next-sentence)
                  (lambda () (interactive) (cl-incf calls)))
                 ((symbol-function 'my-read-k--request-page)
                  (lambda (&rest _) (ert-fail "unexpected page request"))))
         (my-read-k-forward)
         (should (= calls 1)))))))

(ert-deftest my-read-k-forward-at-end-requests-one-next-page ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert "One sentence.")
     (goto-char (point-max))
     (let (request)
       (cl-letf (((symbol-function 'my-read-k--request-page)
                  (lambda (direction &optional speak)
                    (setq request (list direction speak)))))
         (my-read-k-forward)
         (should (equal request '(next nil))))))))

(ert-deftest my-read-k-backward-at-first-sentence-requests-prev-page ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert "First sentence. Second sentence.")
     (goto-char (point-min))
     (let (request)
       (should (eq (lookup-key my-read-k-mode-map (kbd "k"))
                   #'my-read-k-backward))
       (cl-letf (((symbol-function 'my-read-k--request-page)
                  (lambda (direction &optional speak)
                    (setq request (list direction speak)))))
         (my-read-k-backward)
         (should (equal request '(prev nil))))))))

(ert-deftest my-read-k-busy-input-is-serialized-as-last-intent ()
  (my-read-k-test--isolated
   (setq my-read-k--busy-p t)
   (my-read-k-forward)
   (should (equal my-read-k--pending-intent '(next)))
   (my-read-k-backward)
   (should (equal my-read-k--pending-intent '(prev)))))

(ert-deftest my-read-k-down-within-buffer-keeps-normal-line-movement ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert "first line\nsecond line\n")
     (goto-char (point-min))
     (cl-letf (((symbol-function 'my-read-k--request-page)
                (lambda (&rest _) (ert-fail "unexpected page request"))))
       (my-read-k-down)
       (should (= (line-number-at-pos) 2))))))

(ert-deftest my-read-k-down-at-buffer-bottom-requests-next-page ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert "last line")
     (goto-char (point-max))
     (let (request)
       (cl-letf (((symbol-function 'my-read-k--request-page)
                  (lambda (direction &optional speak)
                    (setq request (list direction speak)))))
         (my-read-k-down)
         (should (equal request '(next nil)))
         (should (= (point) (point-max))))))))

(ert-deftest my-read-k-down-at-long-page-start-never-turns-page ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert (make-string 300 ?x))
     (goto-char (point-min))
     (cl-letf (((symbol-function 'next-line) (lambda (&rest _) nil))
               ((symbol-function 'my-read-k--request-page)
                (lambda (&rest _) (ert-fail "unexpected page request"))))
       (my-read-k-down)))))

(ert-deftest my-read-k-down-while-busy-queues-one-next-page ()
  (my-read-k-test--isolated
   (setq my-read-k--busy-p t)
   (my-read-k-down)
   (should (equal my-read-k--pending-intent '(next)))))

(ert-deftest my-read-k-up-within-buffer-keeps-normal-line-movement ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert "first line\nsecond line\n")
     (goto-char (point-min))
     (forward-line 1)
     (cl-letf (((symbol-function 'my-read-k--request-page)
                (lambda (&rest _) (ert-fail "unexpected page request"))))
       (my-read-k-up)
       (should (= (line-number-at-pos) 1))))))

(ert-deftest my-read-k-up-at-buffer-top-requests-prev-page ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert "first line")
     (goto-char (point-min))
     (let (request)
       (cl-letf (((symbol-function 'my-read-k--request-page)
                  (lambda (direction &optional speak)
                    (setq request (list direction speak)))))
         (my-read-k-up)
         (should (equal request '(prev nil)))
         (should (= (point) (point-min))))))))

(ert-deftest my-read-k-up-at-long-page-end-never-turns-page ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert (make-string 300 ?x))
     (goto-char (point-max))
     (cl-letf (((symbol-function 'previous-line) (lambda (&rest _) nil))
               ((symbol-function 'my-read-k--request-page)
                (lambda (&rest _) (ert-fail "unexpected page request"))))
       (my-read-k-up)))))

(ert-deftest my-read-k-up-while-busy-queues-one-prev-page ()
  (my-read-k-test--isolated
   (setq my-read-k--busy-p t)
   (my-read-k-up)
   (should (equal my-read-k--pending-intent '(prev)))))

(ert-deftest my-read-k-malformed-response-does-not-throw ()
  (my-read-k-test--isolated
   (let ((my-read-k--last-error nil))
     (my-read-k--process-filter nil "not-json\n")
     (should (equal (plist-get my-read-k--last-error :code)
                    "MALFORMED_RESPONSE")))))

(ert-deftest my-read-k-page-success-runs-update-and-followers-once ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (setq my-read-k--buffer (current-buffer)
           my-read-k--generation 3
           my-read-k--busy-p t)
     (let ((apply-count 0) (follow-count 0))
       (cl-letf (((symbol-function 'my-read-k--apply-page)
                  (lambda (&rest _) (cl-incf apply-count)))
                 ((symbol-function 'my-read-k--refresh-followers)
                  (lambda () (cl-incf follow-count))))
         ;; Count the common follower call through the real apply function is
         ;; covered separately; here the response must invoke apply only once.
         (my-read-k--finish-page-request
          '((ok . t) (result . ((text . "Page")))) 3 'next nil)
         (should (= apply-count 1))
         (should (= follow-count 0))
         (should-not my-read-k--busy-p))))))

(ert-deftest my-read-k-apply-page-calls-common-followers-once ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (setq my-read-k--buffer (current-buffer))
     (let ((follow-count 0))
       (cl-letf (((symbol-function 'my-read-k--refresh-followers)
                  (lambda () (cl-incf follow-count))))
         (my-read-k--apply-page '((text . "Page sentence.") (ocrMs . 1))
                                'next nil)
         (should (= follow-count 1)))))))

(ert-deftest my-read-k-process-death-clears-busy-state ()
  (my-read-k-test--isolated
   (let ((process (make-process :name "my-read-k-test-exit"
                                :command '("sh" "-c" "exit 1")
                                :noquery t
                                :sentinel #'ignore)))
     (setq my-read-k--process process my-read-k--busy-p t my-read-k--state 'busy)
     (while (process-live-p process) (accept-process-output process 0.05))
     (my-read-k--process-sentinel process "exited abnormally with code 1\n")
     (should-not my-read-k--process)
     (should-not my-read-k--busy-p)
     (should (eq my-read-k--state 'detached))
     (should (equal (plist-get my-read-k--last-error :code) "BRIDGE_EXIT")))))

(ert-deftest my-read-k-r-restarts-the-connection ()
  (let ((my-read-k--reconnect-function
         (lambda () (interactive) 'reconnected)))
    (should (eq (call-interactively #'my-read-k-reconnect) 'reconnected))))

(ert-deftest my-read-k-splits-only-standalone-picture-placeholders ()
  (should (equal (my-read-k--split-at-images " 画像")
                 '(image)))
  (should (equal (my-read-k--split-at-images "長谷敏司  画像 角川ｅ文庫")
                 '("長谷敏司" image "角川ｅ文庫")))
  (should (equal (my-read-k--split-at-images "画像 画像処理の話。")
                 '(image "画像処理の話。"))))

(ert-deftest my-read-k-picture-replaces-placeholder-display-but-not-text ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (setq my-read-k--buffer (current-buffer))
     (cl-letf (((symbol-function 'my-read-k--image-spec)
                (lambda (image) (list 'image :id (alist-get 'data image))))
               ((symbol-function 'my-read-k--refresh-followers) #'ignore))
       (my-read-k--apply-page
        '((text . "著者 画像 次の文。") (fingerprint . "f")
          (images . (((data . "one")))))
        'next nil))
     (should (equal (buffer-substring-no-properties (point-min) (point-max))
                    "著者\n\n画像\n\n次の文。\n"))
     (goto-char (point-min))
     (search-forward "画像")
     (should (equal (get-text-property (match-beginning 0) 'display)
                    '(image :id "one")))
     ;; The picture is a sentence of its own, although nothing ends it with 。
     (setq-local sentence-end-double-space nil)
     (goto-char (match-beginning 0))
     (let ((bounds (bounds-of-thing-at-point 'sentence)))
       (should (equal (string-trim (buffer-substring-no-properties
                                    (car bounds) (cdr bounds)))
                      "画像"))))))

(ert-deftest my-read-k-prefetch-text-matches-the-picture-page ()
  (my-read-k-test--isolated
   (let ((page '((text . "著者 画像 次の文。") (images . (((data . "x")))))))
     (cl-letf (((symbol-function 'my-read-k--image-spec)
                (lambda (_) '(image))))
       (should (equal (substring-no-properties (my-read-k--page-text page))
                      (my-read-k--page-text page t)))
       (should-not (text-property-not-all
                    0 (length (my-read-k--page-text page t))
                    'display nil (my-read-k--page-text page t)))))))

(ert-deftest my-read-k-page-without-pictures-keeps-previous-layout ()
  (should (equal (my-read-k--page-text '((text . "画像 Text.")
                                         (imageError . "IMAGE_CAPTURE_FAILED")))
                 (my-read-k--one-sentence-per-line "画像 Text."))))

(ert-deftest my-read-k-pictures-fit-the-window-and-section-rules-lie-flat ()
  (my-read-k-test--isolated
   (let (arguments)
     (cl-letf (((symbol-function 'display-images-p) (lambda (&rest _) t))
               ((symbol-function 'image-type-available-p) (lambda (_) t))
               ((symbol-function 'window-body-width) (lambda (&rest _) 400))
               ((symbol-function 'window-body-height) (lambda (&rest _) 500))
               ((symbol-function 'create-image)
                (lambda (&rest args) (setq arguments (cdddr args)) '(image))))
       (my-read-k--image-spec
        `((type . "png") (data . ,(base64-encode-string "x"))
          (width . 30) (height . 35)))
       (should (equal arguments '(:scale 1 :width 30 :height 35)))
       (my-read-k--image-spec
        `((type . "jpeg") (data . ,(base64-encode-string "x"))
          (width . 450) (height . 900)))
       (should (equal arguments '(:scale 1 :width 225 :height 450)))
       (my-read-k--image-spec
        `((type . "png") (data . ,(base64-encode-string "x"))
          (width . 21) (height . 443)))
       (should (equal arguments '(:scale 1 :width 18 :height 380 :rotation 90)))))))

(ert-deftest my-read-k-continuous-reading-lingers-on-a-picture-page ()
  (my-read-k-test--isolated
   (with-temp-buffer
     (insert "画像\n")
     (goto-char (point-min))
     (setq my-read-k--buffer (current-buffer)
           my-read-k--last-fingerprint "cover"
           my-read-k--current-result '((text . " 画像") (images . (((data . "x"))))))
     (let ((english-reading-mode--continuous-timer nil)
           (my-read-k-image-linger-seconds 4)
           delay callback requested)
       (cl-letf (((symbol-function 'english-reading-mode--session-timer)
                  (lambda (seconds _repeat function)
                    (setq delay seconds callback function)
                    'timer))
                 ((symbol-function 'english-reading-mode--continuous-live-p)
                  (lambda () t))
                 ((symbol-function 'my-read-k--request-page)
                  (lambda (&rest request) (setq requested request))))
         (my-read-k-continuous-next)
         (should (equal delay 4))
         (should-not requested)
         (funcall callback)
         (should (equal requested '(next continuous))))))))

(defmacro my-read-k-test--with-player (pages &rest body)
  "Read PAGES continuously through a fake player, then run BODY.
The player starts the next utterance as soon as one finishes, like the real
ones.  BODY can use `log' (started and enqueued texts, commands), `finish'
to end the current utterance and `elapse' to run the pending session timers."
  (declare (indent 1))
  `(my-read-k-test--isolated
    (let* ((pages ,pages) (player nil) (playing nil) (held nil) (hold-ids nil)
           (log nil) (timers nil)
           (kokoro-reader-backend 'kokoro)
           (kokoro-reader-macos-queued-start-hook
            '(english-reading-mode--macos-queued-start))
           (kokoro-reader-player-finish-hook
            '(english-reading-mode--player-finished))
           (kokoro-reader--macos-prefetch-queue nil)
           (kokoro-reader--macos-current-entry nil)
           (kokoro-reader--overlay nil)
           (reader-speech-queue-event-functions nil)
           (reader-speech-queue-transport
            (list :prepare (lambda (text)
                             (list :backend 'kokoro :command "enqueue" :text text))))
           (english-reading-mode--continuous-timer nil)
           (english-reading-mode--active-speech nil)
           (my-read-k--lingered-p nil)
           (english-reading-mode-speech-start-hook
            '(my-read-k--hold-on-picture-page
              english-reading-mode--prefetch-next-macos-sentence))
           (english-reading-mode-speech-highlight-hook nil)
           (english-reading-mode-speech-prepare-hook nil)
           (english-reading-mode-speech-finish-hook
            '(english-reading-mode--continuous-speech-finished))
           (english-reading-mode--speech-watch-timer nil)
           (my-read-k-show-images t)
           (my-read-k-image-linger-seconds 4)
           (buffer (generate-new-buffer " *kindle-player*"))
           (english-reading-mode--continuous-state
            (list :buffer buffer :window (selected-window)
                  :frame (selected-frame))))
      (cl-labels
          ((start ()
             (when (and player (not playing) (not held))
               (setq playing (pop player))
               (push (cons 'started (cdr playing)) log)
               (reader-speech-queue-notify
                (list :event "started" :id (car playing)))))
           (finish ()
             (should playing)
             (let ((id (car playing)))
               (setq playing nil)
               (when (memq id hold-ids) (setq held t))
               (reader-speech-queue-notify (list :event "finished" :id id))
               (start)))
           (elapse ()
             (let ((due (nreverse timers)))
               (setq timers nil)
               (mapc #'funcall due)
               (start)))
           (receive (_process line)
             (let ((command (json-parse-string line :object-type 'alist)))
               (pcase (alist-get 'command command)
                 ("enqueue"
                  (push (cons 'enqueued (alist-get 'text command)) log)
                  (setq player
                        (append player (list (cons (alist-get 'id command)
                                                   (alist-get 'text command))))))
                 ("holdAfter" (push (alist-get 'id command) hold-ids))
                 ("play" (push 'play log) (setq held nil))
                 ("stop" (push 'stop log)
                  (setq player nil playing nil held nil))))))
        (ignore #'finish #'elapse)
        (unwind-protect
            (cl-letf (((symbol-function 'process-send-string) #'receive)
                      ((symbol-function 'process-live-p) (lambda (p) (eq p 'player)))
                      ((symbol-function 'kokoro-reader--ensure-macos-bridge)
                       (lambda () 'player))
                      (kokoro-reader--macos-bridge-process 'player)
                      ((symbol-function 'english-reading-mode--session-timer)
                       (lambda (_seconds _repeat function)
                         (push function timers) 'timer))
                      ((symbol-function 'english-reading-mode--start-watch) #'ignore)
                      ((symbol-function 'my-read-k--configure-buffer-language) #'ignore)
                      ((symbol-function 'my-read-k--refresh-followers) #'ignore)
                      ((symbol-function 'my-read-k--send) #'ignore))
              (set-window-buffer (selected-window) buffer)
              (set-buffer buffer)
              (setq-local kokoro-reader-backend 'kokoro
                          sentence-end-double-space nil
                          english-reading-mode t
                          english-reading-mode-continuous-next-function
                          #'my-read-k-continuous-next
                          english-reading-mode-continuous-prefetch-text-function
                          #'my-read-k--continuous-prefetch-page-texts)
              (setq my-read-k--buffer buffer
                    my-read-k--prefetch-queue (cdr pages)
                    my-read-k--prefetch-source-fingerprint
                    (alist-get 'fingerprint (car pages)))
              (my-read-k--apply-page (car pages) 'next nil)
              (english-reading-mode-speak-current-sentence)
              (start)
              ,@body)
          (kill-buffer buffer))))))

(defun my-read-k-test--page (text)
  "Return a page of TEXT, with a picture for each placeholder in it."
  `((text . ,text) (fingerprint . ,text)
    ,@(when (string-match-p "画像" text) '((images . (((data . "x"))))))))

(ert-deftest my-read-k-picture-page-keeps-prefetched-speech ()
  (my-read-k-test--with-player
      (mapcar #'my-read-k-test--page
              '("Before." "画像" "After one. After two. After three."))
    ;; Forget the initial stop; from here on nothing may be thrown away.
    (setq log (remq 'stop log))
    (finish)
    (should (equal (string-trim (buffer-string)) "画像"))
    (finish)
    ;; The picture stays, in silence, until the pause is over.
    (should-not playing)
    (should (equal (string-trim (buffer-string)) "画像"))
    (elapse)
    (should (equal (cdr playing) "After one."))
    (should (string-prefix-p "After one." (buffer-string)))
    (finish)
    (finish)
    (should (equal (cdr playing) "After three."))
    (should-not (memq 'stop log))
    (should (= 5 (cl-count 'enqueued log :key #'car-safe)))
    (should (= 5 (cl-count 'started log :key #'car-safe)))))

(ert-deftest my-read-k-consecutive-picture-pages-keep-prefetched-speech ()
  (my-read-k-test--with-player
      (mapcar #'my-read-k-test--page '("Before." "画像" " 画像" "After."))
    (setq log (remq 'stop log))
    (finish)
    (dotimes (_ 2)
      (should (equal (cdr playing) "画像"))
      (finish)
      (should-not playing)
      (elapse))
    (should (equal (cdr playing) "After."))
    (should (string-prefix-p "After." (buffer-string)))
    (should-not (memq 'stop log))))

(ert-deftest my-read-k-reading-can-start-on-a-picture-page ()
  (my-read-k-test--with-player
      (mapcar #'my-read-k-test--page '("画像" "After."))
    (setq log (remq 'stop log))
    (should (equal (cdr playing) "画像"))
    (finish)
    (should-not playing)
    (elapse)
    (should (equal (cdr playing) "After."))
    (should-not (memq 'stop log))))

(ert-deftest my-read-k-speech-is-prepared-while-a-picture-lingers ()
  (my-read-k-test--with-player (list (my-read-k-test--page "画像"))
    (finish)
    (setq log nil)
    (setq my-read-k--prefetch-queue (list (my-read-k-test--page "After."))
          my-read-k--prefetch-source-fingerprint my-read-k--last-fingerprint)
    (my-read-k--refresh-continuous-speech-prefetch)
    (should (equal log '((enqueued . "After."))))
    (start)
    (should-not playing)
    (elapse)
    (should (equal (cdr playing) "After."))
    (should-not (memq 'stop log))))

(ert-deftest my-read-k-missing-screen-permission-is-reported-once ()
  (let ((my-read-k--image-error nil)
        (count 0))
    (cl-letf (((symbol-function 'my-read-k--log) #'ignore)
              ((symbol-function 'message) (lambda (&rest _) (cl-incf count))))
      (my-read-k--report-image-error "SCREEN_RECORDING_PERMISSION_REQUIRED")
      (my-read-k--report-image-error "SCREEN_RECORDING_PERMISSION_REQUIRED")
      (should (= count 1)))))

(ert-deftest my-read-k-hidden-kindle-loses-only-its-pictures ()
  (let ((my-read-k--image-error nil) shown)
    (cl-letf (((symbol-function 'my-read-k--log) #'ignore)
              ((symbol-function 'message)
               (lambda (format &rest args)
                 (push (apply #'format-message format args) shown))))
      (my-read-k--report-image-error "KINDLE_NOT_VISIBLE")
      (my-read-k--report-image-error "KINDLE_NOT_VISIBLE"))
    (should (= (length shown) 1))
    (should (string-match-p "画像だけ" (car shown)))))

(provide 'reader-kindle-tests)
