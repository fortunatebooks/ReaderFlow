# ReaderFlow Beta Readiness

Last audited: 2026-08-10

This is the working release backlog. Priorities describe what blocks an external beta.

The 2026-08-10 pass was an intentionally source-only review because the development machine was under memory pressure. No build, simulator run, or test suite was performed for that pass; the prior recorded simulator results below are not current verification of the new changes.

## Completed in the 2026-08-10 source pass

- [x] Make autoscroll generation-safe across rapid pause/restart, stop correctly for one-screen documents, and move chapter scans off the animation-frame hot path.
- [x] Add a host-neutral [Flow behavior contract](flow-behavior-v1.md) for a future Bookshift Writer implementation without coupling its editor to ReaderFlow's WebKit/EPUB internals.
- [x] Make reader reload cancellation propagate into background parsing and preserve the live position across appearance reloads.
- [x] Block top-level publication-resource navigation from replacing the reader surface.
- [x] Restore archived books when the same source is imported again, with staged validation and persistence rollback.
- [x] Preserve inline EPUB head styles, strengthen CSS scoping, and make reader preferences reliably override author colors and typography.
- [x] Improve VoiceOver playback access, loading-state feedback, safe-area handling, adaptive playback controls, settings language, library cover presentation, accent color, and app-icon artwork.

## Completed in this readiness pass

- [x] Correct stale project-status and toolchain documentation.
- [x] Enable universal iPhone and iPad packaging and orientations.
- [x] Add explicit iPhone and iPad build commands.
- [x] Expand appearance choices to system, paper, sepia, dusk, forest, dark, and true-black palettes.
- [x] Keep nine font choices, including three licensed bundled reading families.
- [x] Add a live preview for font, size, spacing, foreground color, and background color.
- [x] Extract table-of-contents and playback controls from the main reader view.
- [x] Regenerate the Xcode project and resolve pinned packages.
- [x] Port Bookshift document-conversion concepts to offline Swift and support DOCX, TXT, Markdown, HTML, and HTM imports through EPUB 3.
- [x] Reuse the normal EPUB preflight, deduplication, storage, and reader pipeline for converted documents.
- [x] Preserve supported embedded DOCX images while rejecting external and unsafe media relationships.
- [x] Preflight DOCX archives for path traversal, excessive entries, oversized members, and expansion bombs before extraction.
- [x] Decode UTF-8, BOM-aware UTF-16, Windows-1252, and Latin-1 text manuscripts without mojibake.
- [x] Install the iOS simulator runtime and compile on iPhone 17 Pro and iPad Pro 13-inch destinations.
- [x] Add a first-run guide covering playback, speed gestures, excerpt saving, and local-first privacy.
- [x] Add an in-app About & Privacy screen with bundled-font attribution.
- [x] Add a universal manifest test for iPhone/iPad families and supported document types.
- [x] Add an adaptive, cover-forward library grid for regular-width iPad layouts.
- [x] Add a valid privacy manifest declaring no tracking or collection and required-reason API usage.
- [x] Add and asset-catalog validate final-size app-icon artwork.
- [x] Prepare external-beta description, test instructions, release notes, review notes, privacy summary, and App Store Connect field guidance.
- [x] Replace silent settings, excerpt, archive, reading-position, and reader-state persistence failures with recoverable user-facing errors.
- [x] Extract reader progress/locator mapping and adaptive library presentation into focused modules.
- [x] Extract background conversion/import preparation and book construction from `LibraryView` into `LibraryImportPipeline`.
- [x] Add WCAG AA contrast regression coverage for every curated reader palette.
- [x] Honor Reduce Motion in SwiftUI control transitions and reader highlight/scroll styling.
- [x] Add explicit VoiceOver values/hints and minimum touch sizing to primary reader controls.
- [x] Keep the first-run action pinned and verified at the largest accessibility text category.
- [x] Add deterministic EPUB 2/3, DOCX, text-encoding, malformed-archive, sanitization, image, navigation, and long-running autoscroll fixture coverage.
- [x] Add simulator UI coverage for import presentation, appearance, playback/tap-to-pause, excerpt export, archive retention, onboarding, launch, and the largest accessibility text size.
- [x] Add a full-screen launch configuration and launch background so iPhone and iPad builds do not fall back to compatibility sizing.
- [x] Simplify the library toolbar around Excerpts, Import, and More, with explicit local-copy deletion and archived-excerpt wording.
- [x] Use native typed navigation for book opening and deterministic programmatic routes for library toolbar destinations.
- [x] Normalize reading speed to ten understandable levels across reader controls, settings, gestures, accessibility values, and persistence.
- [x] Keep Appearance available from the reader toolbar and make reader-load failures actionable with an in-place retry.
- [x] Add deterministic UI-test fixture reset for book, excerpt, file, and appearance state.
- [x] Harden imported markup, CSS, archives, media, and the reader bridge against traversal, active content, expansion bombs, duplicate paths, oversized publications, and malformed messages.
- [x] Make locally converted EPUB output reproducible and add byte-for-byte regression coverage.
- [x] Pass 113 unit tests across 19 suites and seven simulator UI tests.

## P0 — required before external beta

- [ ] Run the device checklist on at least one physical iPhone and iPad.
- [ ] Complete the hands-on fixture pass for representative commercial EPUBs, especially encrypted, image-heavy, RTL, CJK, footnote, internal-link, and near-limit books. Synthetic EPUB 2/3, DOCX, TXT, Markdown, HTML, malformed, image, and navigation fixtures now run automatically.
- [ ] Measure frame pacing and memory over 30 minutes with Instruments on physical devices. A deterministic 30-minute animation simulation and delayed-frame regression test now run automatically, and oversized DOMs are rejected during preflight.
- [ ] Verify selection saving against current iOS/iPadOS edit-menu behavior and add the documented Save-menu fallback if automatic capture is unreliable.
- [ ] Complete the final hands-on VoiceOver and touch-target audit on physical iPhone/iPad hardware; automated contrast, Reduce Motion, labels, and largest-text checks are complete.
- [ ] Choose the final bundle identifier, signing team, version, privacy declarations, support URL, and TestFlight metadata.
- [ ] Choose and add the repository/application license and verify the release bundle's third-party notices.
- [x] Replace silent persistence failures in user-triggered actions with recoverable errors.

## P1 — strongly recommended

- [ ] Re-run source changes through unit/UI tests and both universal simulator builds when machine pressure allows.

- [x] Add tests for theme CSS and setting bounds/defaults.
- [x] Add a manifest-level test for universal target configuration.
- [x] Add UI tests for import, appearance, playback, seeded excerpt/export availability, and archive retention. Text selection itself remains a physical edit-menu gate.
- [x] Add a short first-run explanation of tap-to-pause, edge speed gestures, and excerpt saving.
- [x] Audit cover rendering and library layout at iPad widths; add an adaptive grid.
- [x] Add an About/Privacy screen covering local-first behavior and bundled font licenses.

## P2 — post-beta candidates

- [ ] Search within a book.
- [ ] Bookmarks and optional excerpt notes.
- [ ] Validated custom-font import.
- [ ] Multiple highlight colors and optional per-book appearance profiles.
- [ ] Cross-device sync only after a separate privacy and architecture decision.

## Code-health follow-up

- [x] Split `EPUBContentLoader.swift` into resource, stylesheet, navigation, body, and chapter-metadata modules while preserving fixture coverage.
- [x] Split `ReaderHTMLBuilder.swift` into packaged CSS/JavaScript assets and focused document/placeholder construction.
- [x] Decompose `ReaderView.swift` into controls, document loading, progress mapping, navigation, and excerpt-saving collaborators.
- [x] Break `LibraryView.swift` import/archive orchestration and reusable book presentation into focused services and views.
- [x] Split package parsing, XML delegates, stylesheet scoping/URL rewriting, reader-web coordination, excerpt rows, import progress, and appearance preview into focused files.
- [x] Keep production Swift files to roughly 270 lines or fewer after the readiness refactor.
- [x] Keep the generated Xcode project untracked unless the team deliberately changes that policy.
