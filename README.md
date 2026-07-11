# ReaderFlow

ReaderFlow is an iOS EPUB reader focused on smooth vertical autoscroll and fast excerpt capture.

The app is being designed for readers, proofreaders, and reviewers who want to move through DRM-free EPUB books quickly, pause with a tap, and save selected passages with useful chapter/location context.

## Current Status

ReaderFlow is an implemented, local-first beta candidate. EPUB import, continuous reading, autoscroll, progress restoration, excerpt capture/export, library management, and reader appearance controls are present.

Important documents:

- [Design spec](docs/design-spec.md)
- [Beta readiness backlog](docs/beta-readiness.md)
- [Testing checklist](docs/testing-checklist.md)
- [Technical notes](docs/technical-notes.md)
- [Prepared TestFlight metadata](docs/testflight-metadata.md)

The detailed implementation plan is kept locally at `docs/implementation-plan.md` and intentionally ignored because it is a working orchestration artifact.

## Product Direction

- iOS and iPadOS 18+.
- Import DRM-free reflowable EPUB, DOCX, plain-text, Markdown, and HTML books.
- Continuous vertical autoscroll.
- Tap to pause/resume.
- Adjustable speed, nine fonts, text size, line height, margins, and seven curated foreground/background palettes.
- One-color highlights saved as excerpts.
- Plain text excerpt export through the iOS share sheet.
- Local-first storage with no account or backend in the MVP.

## Development

The implementation plan commits to:

- SwiftUI app shell.
- Swift 6.
- SwiftData for local metadata and excerpts.
- Readium Swift Toolkit for EPUB opening and metadata.
- A custom continuous `WKWebView` reader for the core reading surface.
- A local Swift document converter that packages non-EPUB manuscripts as standards-based EPUB 3 before import, including safely embedded DOCX images.
- A local-first privacy model with no account, analytics, tracking, or cloud upload service.
- Adaptive iPhone and iPad library layouts, first-run interaction guidance, and an in-app privacy summary.
- XcodeGen for reproducible project generation.

Generate the Xcode project with:

```sh
make generate
```

Then build or test with:

```sh
make build
make build-iphone
make build-ipad
make test
```

This requires Xcode 16.4+ and XcodeGen.
