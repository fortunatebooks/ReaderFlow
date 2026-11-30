# ReaderFlow Technical Notes

## Current Implementation Notes

- The tracked repo contains implementation source and public product docs.
- The detailed implementation plan remains local and ignored at `docs/implementation-plan.md`.
- XcodeGen 2.45.4 and SwiftFormat 0.62.1 are installed locally through Homebrew.
- Xcode 26.3 is selected with the iOS 26.3.1 simulator runtime installed. Project generation, package resolution, iPhone/iPad compilation, 112 unit tests, and seven product-flow UI tests have been verified on this machine.
- Readium 3.10 depends on a Readium fork of ZIPFoundation. ReaderFlow uses `ReadiumZIPFoundation` rather than the older upstream `ZIPFoundation` package to avoid SwiftPM package identity conflicts.
- ReaderFlow bundles Atkinson Hyperlegible, Literata, and Source Serif 4 under SIL OFL 1.1 for offline reader font choices. The reader serves them through the `readerflow://app/fonts/...` scheme.
- The app target is universal (`TARGETED_DEVICE_FAMILY = 1,2`) and declares phone and tablet orientations separately.
- `Core/Conversion` is a Swift port/fork of the relevant local conversion ideas from Bookshift's `translation_system/doc_conversion.py`. ReaderFlow does not bundle Python or upload manuscripts: DOCX is parsed from its Open XML package, text/Markdown/HTML are normalized into structural blocks, and `GeneratedEPUBBuilder` writes EPUB 3 locally before handing it to the existing hardened importer.
- DOCX extraction is preceded by archive-path and expansion-budget validation. Embedded media also has per-file and aggregate limits. Plain-text conversion recognizes common Unicode and legacy Western encodings locally.
- The ReaderFlow port intentionally excludes Bookshift's translation, remote API, DOCX export, retail publishing, and style-profile machinery. It retains the applicable principles: metadata sanitization, structural headings, scene-break normalization, safe archive handling, and standards-based EPUB output.
- User-triggered SwiftData writes surface recoverable errors rather than failing silently. Routine reading-position writes are isolated through `ReadingProgressStore`; failures are reported in the reader without discarding the in-memory position.
- Reader HTML uses packaged, parity-tested CSS and JavaScript with a per-document Content Security Policy nonce. Imported markup and styles are DOM-sanitized, resource requests stay inside validated publication roots, and the web view uses a nonpersistent data store.
- Publication preflight and conversion enforce entry, expansion, image, chapter, text, and estimated-DOM budgets. Locally generated EPUBs are deterministic for identical inputs.
- Continuous reading follows the host-neutral [Flow behavior v1](flow-behavior-v1.md) contract. The WebKit bridge and EPUB locators remain ReaderFlow-specific so a future rich-text editor integration can share behavior without inheriting reader internals.

## Verification Status

- The 2026-08-10 review intentionally used source inspection and lightweight syntax/asset validation only. It did not build the app or run unit, UI, simulator, or performance tests because the machine was under memory pressure.
- The simulator/build figures above describe the earlier verified baseline, not the current working tree. Re-run the universal verification pass before an external beta.

## Human-Gated Items

- Run the first real-device reader/highlight spike on an iPhone.
- Run the iPad multitasking/rotation checklist on physical hardware.
- Choose final signing team and bundle identifier before TestFlight.
