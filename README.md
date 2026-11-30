# Storyshift

Storyshift is an iPhone and iPad app for reading ebooks, listening to audiobooks, and watching vertical stories. Its EPUB reader uses ReaderFlow’s continuous autoscroll and excerpt tools.

The app is being designed for readers, proofreaders, and reviewers who want to move through DRM-free EPUB books quickly, pause with a tap, and save selected passages with useful chapter/location context.

## Current Status

ReaderFlow is an implemented, local-first beta candidate. EPUB import, continuous reading, autoscroll, progress restoration, excerpt capture/export, library management, and reader appearance controls are present.

Important documents:

- [Design spec](docs/design-spec.md)
- [Beta readiness backlog](docs/beta-readiness.md)
- [Testing checklist](docs/testing-checklist.md)
- [Technical notes](docs/technical-notes.md)
- [Flow behavior contract](docs/flow-behavior-v1.md)
- [Prepared TestFlight metadata](docs/testflight-metadata.md)

The detailed implementation plan is kept locally at `docs/implementation-plan.md` and intentionally ignored because it is a working orchestration artifact.

## Product Direction

- iOS and iPadOS 18+.
- Import DRM-free reflowable EPUB, DOCX, plain-text, Markdown, and HTML books.
- Continuous vertical autoscroll.
- Tap to pause/resume.
- Ten perceptual speed levels, nine fonts, text size, line spacing, page margins, and seven curated foreground/background palettes.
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

## Storyshift catalog

The Storyshift shell uses ReaderFlow's existing EPUB reader and on-device library. The bundled catalog contains two original demo stories, one with all three formats and one with ebook and video. Demo narration uses macOS text-to-speech. Imports remain available under Library → Imported Books.

For a curated network beta, set the Xcode build setting `STORYSHIFT_CATALOG_URL` to an HTTPS index. For a simulator or a development run, the process environment variable of the same name overrides the build setting.

```json
{
  "schemaVersion": 1,
  "manifests": ["example/storypack.json"]
}
```

The sample [catalog](ReaderFlow/Resources/StoryCatalog/catalog.json) and [complete story manifest](ReaderFlow/Resources/StoryCatalog/last-light/storypack.json) document version 1. Media references can be relative to their manifest or absolute HTTPS URLs. Guests can open free and preview items. Remote EPUBs, audio, and progressive video can be downloaded. HLS remains streaming-only. The remote catalog should only expose files this build is permitted to deliver to guests.

The manifest and media are platform independent. EPUB passage anchors use the package-relative spine href and a stable `data-bs-anchor`. Audio intervals are chapter-relative and half-open. Outside a mapped passage use an explicit chapter start. Keep each format's position independent. Save episode resume only in the episode player.
