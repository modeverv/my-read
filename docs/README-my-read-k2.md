# my-read-k2: Kindle.app backend

`my-read-k2.el` adds a macOS Kindle.app backend to the shared `my-read-k`
reader UI. It supports horizontal and vertical books and reads only Kindle's native
Accessibility text.

## Setup

1. Open a book in Kindle.app.
2. Give Emacs Accessibility permission in **System Settings → Privacy &
   Security → Accessibility**. If the bridge is launched from a terminal while
   testing, that terminal may also need permission.
3. Add the repository root (the parent of `docs/`) to `load-path`, load `my-read.el`, then run:

   ```elisp
   (require 'my-read)
   (my-read)
   ```

`my-read` uses this Kindle.app backend by default. The first invocation builds
the Swift bridge in release mode when no release
binary exists. To build it ahead of time:

```sh
swift build --package-path companion-implementations/my-read-k2/bridge --configuration release
```

The reader keys are the same as `my-read-k`: `j`/`k` read by sentence and cross
page boundaries, `C-v`/`M-v` turn pages directly, `C-c g` refreshes, and `r`
reconnects to Kindle.app.

Navigation sends Page Down for the logical next page and Page Up for the
previous page. Kindle handles the book's layout, including English
left-to-right and Japanese vertical right-to-left books. The same mapping
applies to continuous reading, prefetch, and restoring the original page;
changing the speech language does not change navigation direction.

The bridge automatically reads the current book title from Kindle's local
`BookData.sqlite` metadata database in read-only mode. It does not use OCR or
send library data over the network. To override the detected title manually:

```elisp
(setq my-read-k2-book-name "My preferred title")
```

The bridge never crawls or saves a whole book. It reads only the currently
visible page and temporarily visits at most two following pages for the
existing in-memory prefetch queue, restoring Kindle.app to the source page.

## Pictures

Kindle.app puts the word `画像` in its page text where a picture is. The reader
shows the picture there instead.

Accessibility gives no position for a picture, so the bridge captures the
Kindle.app window and cuts it out. This needs one more permission: allow Emacs
in **System Settings → Privacy & Security → Screen & System Audio Recording**,
then restart Emacs. Without it the reader keeps showing `画像`. Only the Kindle
window is captured; the temporary file is removed as soon as it has been read,
and the pictures stay in memory.

- Picture-only pages (cover, illustrations, figures) show the whole picture.
- On pages with text, large pictures and solid ornaments are cut out. A tall
  thin rule from a vertical book is shown lying flat.
- If a picture cannot be located (for example a tiny inline glyph image), the
  whole text area of the page is shown instead.
- The underlying buffer text is still `画像`, so it is still spoken.
  Continuous reading waits `my-read-k-image-linger-seconds` (4) before leaving
  a picture-only page.
- The Kindle window must not be minimized.

```elisp
(setq my-read-k-show-images nil)        ; keep the word only; reconnect with r
(setq my-read-k-image-scale 1.5)        ; larger, still within the window
(setq my-read-k-image-linger-seconds 0) ; do not wait on picture pages
```
