# ReaderFlow Testing Checklist

## Automated Checks

Last verified on 2026-07-11 with Xcode 26.3 and the iOS 26.3.1 simulator runtime: both device-family builds succeeded, 112 unit tests passed across 19 suites, and seven launch/onboarding/accessibility/product-flow UI tests passed.

- Generate project with `make generate`.
- Build with `make build`.
- Compile the named phone simulator with `make build-iphone`.
- Compile the named tablet simulator with `make build-ipad`.
- Run unit/UI tests with `make test`. The automated suite includes deterministic 30-minute autoscroll simulation, delayed-frame recovery, hardened import fixtures, and seeded end-to-end product flows.

## Device Smoke Test

Run this checklist on both an iPhone and iPad. On iPad, repeat reader checks in portrait, landscape, split view, and Stage Manager.

- On a clean install, verify the guide explains tap-to-pause, right-edge speed adjustment, excerpt saving, and local-first privacy, then dismisses permanently.
- Import a DRM-free EPUB.
- Import representative DOCX, TXT, Markdown, HTML, and HTM manuscripts and verify chapter titles, author/title metadata, lists, quotations, and scene breaks.
- Import DOCX fixtures with JPEG/PNG artwork and unsafe or external image relationships; verify local images render and unsafe media is omitted.
- Try an empty file, malformed DOCX, oversized input, duplicate document, and HTML containing scripts/iframes; verify safe, useful failures.
- Import UTF-8, UTF-16, Windows-1252, and Latin-1 text fixtures; verify punctuation and accented characters remain intact.
- Try DOCX archives containing traversal paths, excessive entry counts, and highly compressed oversized members; verify rejection occurs before extraction.
- Open the book.
- Start and pause autoscroll.
- Change speed.
- Change font, size, line height, margins, and every palette; verify the preview matches the reader.
- Select text and save an excerpt.
- Reopen the book and verify auto-resume.
- Export excerpts.
- Open Settings → About & Privacy and verify version/build information and privacy disclosures.
- At regular iPad widths, verify the adaptive cover grid remains readable in portrait, landscape, Split View, and larger Dynamic Type sizes.

## Beta Gates

- VoiceOver can import, open, control, and exit a book without unlabeled controls.
- Larger Accessibility Text does not clip library, settings, or excerpt controls.
- Reduce Motion avoids unnecessary UI transitions while autoscroll remains explicitly user-controlled.
- A typical novel opens within two seconds on a recent physical device.
- Autoscroll remains smooth for a 30-minute session and after rotation or multitasking.
- Malformed, encrypted, image-heavy, RTL, CJK, and very large EPUB fixtures fail safely or render acceptably.
- Backgrounding, low-memory termination, and relaunch preserve the last reliable reading position.
- Privacy labels, font licenses, app icon, screenshots, support URL, and beta release notes are complete.
