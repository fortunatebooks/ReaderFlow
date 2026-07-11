# ReaderFlow TestFlight Metadata

Prepared for the 0.1.0 external beta. Replace the owner-only placeholders before upload.

## Beta description

ReaderFlow is a private, local-first reader for DRM-free EPUB books and common manuscript formats. It combines smooth vertical autoscroll with fast excerpt capture, reading-position restoration, an adaptive iPhone/iPad library, and carefully tuned fonts and color themes. Books, reading history, and excerpts remain on the device.

## What to test

- Import DRM-free EPUB, DOCX, TXT, Markdown, or HTML documents.
- Start, pause, and adjust autoscroll, including tap-to-pause and the right-edge speed gesture.
- Change the font, text size, spacing, margins, and color theme.
- Select text, save an excerpt, reopen the book, and export saved excerpts.
- Archive a local book copy and confirm its saved excerpts remain available.
- On iPad, test portrait, landscape, Split View, keyboard/trackpad navigation, and larger text sizes.

Please report the source format, device model, OS version, and the smallest reproducible steps. Do not send copyrighted book files unless you have permission to share them.

## Beta release notes

Welcome to the first ReaderFlow beta. You can now import books and manuscripts, read with smooth adjustable autoscroll, save and export excerpts, resume where you stopped, and choose from seven reading themes and nine fonts. This build supports both iPhone and iPad and keeps your reading data on your device.

## App Store Connect fields

- App name: `ReaderFlow`
- Version: `0.1.0`
- Primary category: `Books`
- Secondary category: `Productivity`
- Keywords: `reader,epub,autoscroll,excerpts,proofreading,manuscript,books`
- Privacy policy URL: `[OWNER: publish the reviewed privacy text and insert its HTTPS URL]`
- Support URL: `[OWNER: insert a monitored HTTPS support page]`
- Contact email: `[OWNER: insert the monitored beta-support address]`
- Demo account: Not required; ReaderFlow has no account or sign-in.

## Review notes

ReaderFlow works entirely on device and has no account, analytics, advertising, tracking, or backend. Use the Import control to choose a DRM-free test publication. The app declares access to user-selected documents and stores imported files in its private application container. No special hardware is required.

## Owner-only upload gates

- Confirm the final bundle identifier, Apple Developer team, signing certificate, and provisioning profile.
- Publish and enter the privacy-policy and support URLs.
- Confirm App Privacy answers against `PrivacyInfo.xcprivacy`.
- Add reviewed iPhone and iPad screenshots.
- Complete export-compliance answers; the project declares no non-exempt encryption.
- Add internal and external tester groups, contact details, and feedback routing.
