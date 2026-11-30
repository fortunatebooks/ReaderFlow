# Flow Behavior v1

This document defines ReaderFlow's host-neutral continuous-reading behavior. It is a product contract, not a shared framework: an EPUB WebView and a rich-text editor can implement it in their own native stack while still feeling like the same feature.

## Speed scale

The user sees ten discrete levels. Implementations store the underlying CSS-point speed so the motion remains consistent across hosts.

| Level | CSS points / second |
| ---: | ---: |
| 1 | 5 |
| 2 | 8 |
| 3 | 12 |
| 4 | 18 |
| 5 | 25 |
| 6 | 35 |
| 7 | 48 |
| 8 | 65 |
| 9 | 88 |
| 10 | 120 |

Level 5 is the default. Speed preference may persist; active playback never does.

## Animation contract

- Keep exactly one animation-frame loop alive. Starting a new run invalidates every callback from an older generation.
- Advance by `speed * min(frameDelta, 50 ms)`. A delayed frame must not skip a large passage.
- Read only cheap scroll metrics on each frame. Calculate a chapter/section locator and publish progress no more than roughly once per second.
- Treat `scrollHeight - viewportHeight <= 1 CSS point` as the end. A document that already fits in one viewport is complete and must not spin forever.
- Stopping invalidates the active generation and clears its timestamp.

## Interaction contract

- Pause on direct user scrolling, text selection, navigation, appearance reload, app deactivation, or host teardown.
- Tap-to-toggle is an explicit resume action in ReaderFlow. Other hosts may use a dedicated control, but must not resume merely because an interruption ended.
- An edge-speed gesture changes one level at a time and gives a visible and accessible announcement.
- Controls remain reachable while paused, while loading, at large text sizes, with Reduce Transparency, and with VoiceOver enabled.
- Navigation and settings changes flush the latest position before changing context.

## Minimal host adapter

A host implementation needs only these concepts:

1. Read the current scroll position, viewport height, and content height.
2. Apply a relative scroll delta without smooth-scroll interpolation.
3. Publish coarse progress plus the host's durable locator.
4. Receive start, pause, and speed-level commands.
5. Report a pause reason and end-of-content state.

EPUB chapter locators, WebKit message tokens, DOM highlight wrapping, editor transactions, themes, fonts, and document parsing remain host-specific.

## Future Bookshift Writer use

Bookshift Writer should reuse this behavior contract while implementing Flow against its existing editor scroll container and editor lifecycle. Keep the loop, controller hook, and controls inside Writer; do not import ReaderFlow's WebKit bridge or EPUB model. Start paused, stop for editing/selection/navigation, keep run state ephemeral, and initially disable Flow in raw Markdown/source views where document geometry is less stable.
