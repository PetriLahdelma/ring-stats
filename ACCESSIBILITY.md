# Accessibility

[PRODUCT.md](PRODUCT.md) promises keyboard access, VoiceOver support,
sufficient contrast, reduced motion, and that no state relies on color alone.
This page records the evidence for each promise and what still needs a person
to verify. An item is **Verified** only when an automated test or a recorded
manual check proves it.

## Rules

These rules apply to every change, by people and by coding agents alike. A
pull request that breaks one is not merged. Each names the WCAG 2.2 success
criterion it serves and what enforces it. They are written for SwiftUI and
AppKit; web techniques such as ARIA do not apply.

1. **Measure contrast; never estimate it.** Text meets 4.5:1 and icons,
   arcs, and control glyphs meet 3:1 against the worst-case background of
   every theme, including the brightest pixel of the Landscape photograph
   and the darkest pixel of the Holographic marble. Add every new color
   token to `themeTextColorsMeetWCAGContrastForSmallText` and to the table
   below. Do not use the system `.secondary` or `.tertiary` styles for text
   on the warm canvas; they measure 3.88:1 and 2.2:1 there. Use
   `Palette.secondaryInk` or the theme's `secondaryContent`. (1.4.3, 1.4.11)
2. **Respect Increase Contrast.** Faded text and control tokens become solid
   while it is on (`AppTheme.increasesContrast`). Never add a faded token
   that ignores it. (1.4.3, 1.4.11)
3. **Never rely on color alone.** Every state that has a color also has
   text: stale tiles say "Stale · 2h", failures say so, the low battery
   alert names the level. (1.4.1)
4. **Name every control, and include its visible text.** Icon-only controls,
   such as the ☰ menu, get an `accessibilityLabel`. A
   control with visible text keeps that text at the start of its label, so
   Voice Control can find it by what it shows. A text field's label stays
   visible when the field is filled; a placeholder is not a label.
   (1.1.1, 2.5.3, 3.3.2, 4.1.2)
5. **Group each stat into one element.** A tile reads as title, value, and
   state ("Readiness, 84, Good"), not as separate fragments. Decorative
   images are hidden from VoiceOver; menu icons are decorative and the
   titles carry the meaning. Window titles and setting groups are headings:
   use `windowTitle()` and `sectionTitle()`. Write ages and units out in
   words for speech with `SpokenText`; VoiceOver reads "15m" as fifteen
   meters. (1.3.1, 1.1.1, 2.4.6)
6. **Announce what changes out of sight.** When something a person asked for
   finishes or fails and the change is easy to miss, post an
   `AccessibilityNotification.Announcement`: a refresh, a reorder, a copy,
   a connection, a permission refused. Do not disable or remove the control
   that has focus while its action runs; that drops the focus. Do not announce background refreshes. (4.1.3)
7. **Everything works from the keyboard.** Every action has a keyboard path:
   Escape closes the popover, Tab reaches the stats, arrows move between
   them, Option-arrows reorder them, Tab then reaches the ☰ button, and
   every window completes without a pointer. Every control must be
   reachable by default, with the system Keyboard navigation setting off:
   use `keyboardActivatable`, `keyboardToggle`, or `keyboardStepper` on
   each new control. Focus is always visible; prefer native controls, which draw the
   system focus ring. (2.1.1, 2.4.7, 2.4.11)
8. **Dragging always has an alternative.** Every drag, such as reordering
   stats, also works with keys and with VoiceOver actions ("Move Up",
   "Move Down"). (2.5.7)
9. **Respect Reduce Motion.** Read `accessibilityReduceMotion` and skip
   reordering animation, status fades, spinners, and the Holographic twist
   and pinch. Hover effects are decorative only and never carry
   information. (2.3.3, 1.4.13)
10. **Text grows without breaking.** The Text size setting scales every view,
    and no tile detail truncates at any size or popover width
    (`everyTileDetailFitsTheTileWithoutTruncation`,
    `everyTextSizeRendersWithinBounds`). The largest step is 200%. System
    pop-up buttons ignore the setting, so use `ScaledPicker`. (1.4.4, 1.4.10)
11. **Custom targets are at least 24 by 24 points.** Custom controls such as
    the ☰ menu (28 points) and the Appearance list's drag handle (24 points) meet it; native
    controls keep their system size. Give a link or a small line of text
    `expandedHitArea()`. (2.5.8)
12. **A value in the menu bar is opt-in.** It is visible to anyone who can
    see the screen, so Appearance says so and the default is Nothing. The
    menu-bar item's VoiceOver label names the stat and value. (Privacy, not
    a WCAG criterion.)
13. **Notifications stand alone.** A notification's text makes sense
    without opening the app: "Your ring is at 15%". (3.3.1)
14. **Record the evidence.** When behavior changes, update the matrix below,
    and when a manual check is run, add it to the log.

Status key: **Verified** (automated), **Verified** (manual, dated), **Needs
manual check** (implemented, not yet confirmed with assistive technology), or
**Gap** (known shortfall).

## Matrix

| Area | Requirement | Status | Evidence |
| --- | --- | --- | --- |
| Contrast | Small text meets 4.5:1 in every theme | Verified (automated) | `themeTextColorsMeetWCAGContrastForSmallText`; ratios below |
| Contrast | Icons and arcs meet 3:1 | Verified (automated) | Light: Signal Blue 6.99:1, alert icon 3.21:1 on canvas. Dark: Signal Blue 6.87:1, alert icon 4.78:1 on Ink; `themeTextColorsMeetWCAGContrastForSmallText` |
| Dark Mode | The Ring Stats theme and all windows follow the system appearance | Verified (automated) | Every popover state and window renders in both appearances in the state gallery; heights match (`themesKeepTheSameLayoutForEveryState`, `windowsRenderAtEveryTextSize`); dark tokens are measured in the contrast test |
| Contrast | Window captions and control glyphs meet 4.5:1 | Verified (automated) | `Palette.secondaryInk` 4.65:1 in `themeTextColorsMeetWCAGContrastForSmallText`; replaced the system secondary label color (3.88:1), the unselected theme circle (2.21:1), and the reorder grip (1.96:1) |
| Color independence | Every value and state appears as text | Verified (automated) | `staleTileSaysSoInTextAndToVoiceOver`, detail copy tests, state gallery |
| Freshness | A stale value shows its age to sighted users, not only to VoiceOver | Verified (automated) | `staleTileSaysSoInTextAndToVoiceOver`: tiles and the battery row say "Stale · 2h"; `everyTileDetailFitsTheTileWithoutTruncation` covers the longest ages |
| Freshness | The refresh status is the retry control, and shows whenever it says something | Verified (automated) | `successAgeStaysVisibleAndIsRetryable`, `failuresStayVisibleInAlertTone`. Failures and ages past the refresh interval always show; "Updated just now" fades after three seconds, except while the keyboard is on it. The button stays enabled during a refresh, so retrying from the keyboard or VoiceOver does not lose the focus |
| Truncation | Tile detail text is never cut off | Verified (automated) | `everyTileDetailFitsTheTileWithoutTruncation` |
| Theme parity | Themes show the same lines and labels | Verified (automated) | `themesKeepTheSameLayoutForEveryState` |
| Widths | Layout holds at 420, 680, and 840 pt | Verified (automated) | `popoverStatesRenderWithinBoundsAtEverySupportedWidth` |
| Overflow | Hidden stats are discoverable | Verified (automated) plus hint | Edge fades from `MetricStripLayout.overflow`; VoiceOver hint "More stats are available by scrolling" |
| Reduced motion | Reordering, settling, and status fades do not animate | Verified (automated) for reordering; Needs manual check for status fade and spinner | `reducedMotionReorderSettlementIsImmediate`; `RefreshStatusView` and `ScoreLoadingSpinner` read `accessibilityReduceMotion` |
| VoiceOver labels | Each tile reads title, value, and state, in the order shown | Verified (automated) | `thePopoverReadsInOrder` reads the accessibility tree VoiceOver is given; `AccessibilityTextTests` cover the words. Ages and minutes are spelled out, because VoiceOver reads "15m" as meters |
| VoiceOver labels | Example values are never mistaken for the user's | Verified (automated) | `exampleValuesSaySo`: every example tile carries the value "Example", and the line "Example values, not your data" comes before them |
| VoiceOver speech | The real VoiceOver reads the first setup step and the example popover in words | Verified (automated) on macOS 26; not a required check | `Tests/VoiceOver/voiceover.js` drives the built app through Guidepup in the VoiceOver workflow and keeps a transcript. It can't press the menu-bar icon on a runner; that stays a manual check |
| VoiceOver labels | Every control in the popover and every window has a name and a role, and is one stop | Verified (automated) | `thePopoverReadsWell` in all 14 states and `everyWindowReadsWell` at the smallest and largest text size walk the accessibility tree; the trees are in `.build/state-gallery/accessibility` for review |
| VoiceOver labels | Window titles and setting groups are headings | Verified (automated) | `windowTitle()` and `sectionTitle()`; `everyWindowReadsWell` requires a heading in each window |
| VoiceOver status | Refresh status is readable and actionable | Verified (automated) for role and label; Needs manual check in use | `onlyAFailedStatIsAButton`: the status is a button whose label starts with the visible text; a failed stat is a button that retries, and other stats are text |
| VoiceOver | The menu-bar item opens the popover | Verified (automated) for routing; Needs manual check in use | `leftClickTogglesAndRightOrControlClickShowsTheMenu`: a press that is not a mouse click always opens the popover. VoiceOver's own keys include Control, which used to count as a Control-click |
| VoiceOver announcements | Reorder, show or hide, copy, connection results and errors, refused notifications, and Open at login problems are announced | Verified (automated) for connection text; Needs manual check in use | `connectionResultsAreAnnouncedButCancellingIsNot`; `AccessibilityNotification.Announcement` at each place |
| VoiceOver announcements | Refresh Now announces its result | Verified (automated) for text; Needs manual check in use | `explicitRefreshAnnouncesEveryOutcome`; posted after Refresh Now from either menu, never for background refreshes |
| Keyboard | Popover dismisses with Escape | Verified (automated) | `statusPopoverEscapeInvokesCancellationHandler` |
| Keyboard | Every popover action is reachable without a pointer, with the system Keyboard navigation setting off | Verified (automated) for reach; Needs manual check for opening | `tabReachesEveryStatAndTheOptionsMenu`: Tab visits each stat, then the ☰ button, which opens the full menu with Space, Return, or Down Arrow. The permission and Connect buttons follow the system setting; their actions are also in that menu |
| Keyboard | Escape closes every window | Verified (automated) | `escapeClosesEveryWindow` |
| Keyboard | Every window control works without a pointer, by default | Verified (automated) for reach; Needs manual check in use | `tabReachesEveryControlInEveryWindow` counts the Tab stops in Appearance, About, Diagnostics (with its report, which scrolls with the arrow and page keys: `theDiagnosticsReportScrollsFromTheKeyboard`), and both Connection states with the system Keyboard navigation setting off. `KeyboardReachable` makes each button, link, switch, and slider focusable when that setting is off (Space activates; arrows step the slider) and steps aside when it is on, so no control gets two stops. The theme group changes with the arrows (`themeArrowsStopAtEitherEnd`); in the stats list, Space shows or hides the selected stat and Option-Up and Option-Down move it |
| Keyboard | Onboarding completes without a pointer | Needs manual check | Default-action buttons on every step, focused Client ID field |
| Keyboard | Stats can be reordered without a pointer | Verified (automated) for reach; Needs manual check in use | In Appearance, the arrows select a row, Space shows or hides it, and Option-Up and Option-Down move it and announce the position (`tabReachesEveryControlInEveryWindow`); in the popover, Option-Left and Option-Right move the focused stat |
| Keyboard | Metric strip is reachable, scrollable, and reorderable without a pointer | Verified (automated) for logic and focus path; Needs manual check in use | `arrowKeysMoveFocusAcrossVisibleStatsOnly`, `optionArrowMovesAStatPastItsVisibleNeighbor`; `openingThePopoverDoesNotFocusAStatTile` proves Tab reaches a tile while nothing is focused on open |
| Focus | Focus is visible on every control | Verified (automated) for stat tiles; Needs manual check elsewhere | Stat tiles draw `MetricFocusRing` in the theme's action color (3:1 or more in every theme), rendered in the `keyboard-focus` gallery state; it shows only for keyboard focus (`focusCameFromPointer`). Other controls are native; the Appearance list uses the system selection and focus |
| Increased contrast | Increase Contrast makes faded text, control glyphs, stale values, dividers, and the popover's edge solid, in windows that are already open too | Verified (automated) for tokens; Needs manual check in use | `increaseContrastMakesSecondaryTextSolid`; the tokens are dynamic colors that read the setting each time they are drawn |
| Text size | Text can be enlarged to 200% | Verified (automated) | Appearance > Text size (Standard, Large, Extra Large, Largest at 200%) scales type, tile geometry, and the text of pop-up choices and buttons everywhere. `textReachesTwiceItsStandardSize`, `everyTextSizeRendersWithinBounds`, `everyTileDetailFitsTheTileWithoutTruncation` at every size, `popoverHeightDoesNotDependOnWidth` at every size, `windowsRenderAtEveryTextSize`. macOS does not apply Dynamic Type to SwiftUI text on the Mac, so the system setting cannot drive it |
| Labels | Form fields keep a visible label once filled | Verified (automated) for names; gallery for the visible label | "Client ID" and "Client Secret" stand beside their fields; placeholders alone disappeared on typing |
| Target size | Links and the status line can be clicked in a 24-point height | Verified (automated) for the links' size | `expandedHitArea` |
| Transparency | Reduce Transparency needs no change | By design | No window or popover uses a blur or a see-through material. The card fills are translucent over a solid color |
| Localization | Layout survives longer translations | Gap | English only; truncation tests cover current copy |

## Measured contrast

Ratios use WCAG 2.x relative luminance. Default theme text is measured on
Canvas Warm (`#F4F1EC`). Landscape is measured against the brightest pixel of
the bundled photograph under its lightest veil, `rgb(108, 92, 81)`, which is
the worst case; the 95th-percentile background is `rgb(69, 72, 80)`.
Holographic is measured against the darkest pixel of the bundled marble, pink
`rgb(243, 185, 223)`, which is the worst case for its black text.

| Token | Use | Ratio | Target |
| --- | --- | --- | --- |
| Ink `#181B1F` | Values and titles | 15.34:1 | 4.5:1 |
| Ink at 62% | Details and status | 4.65:1 | 4.5:1 |
| Ink at 68% | Charging state | 5.64:1 | 4.5:1 |
| Signal blue at 70% | A stale score's arc | 3.47:1 | 3:1 |
| White on Signal Blue | The open Appearance tab | 7.9:1 | 4.5:1 |
| Alert text `#B23A2E` | "Not updated", failures | 5.27:1 | 4.5:1 |
| Alert `#E05C4E` | Low-battery icon only | 3.21:1 | 3:1 (non-text) |
| Signal blue `#375377` | Arcs, actions | 6.99:1 | 3:1 |
| White | Landscape values and titles | 6.37:1 worst, 9.08:1 typical | 4.5:1 |
| White at 78% | Landscape details | 4.63:1 worst, 6.30:1 typical | 4.5:1 |
| Landscape alert `#FFD4CC` | Landscape failures | 4.73:1 worst | 4.5:1 |
| Holographic ink `#0D0F10` | Holographic values, titles, arcs | 11.73:1 worst | 4.5:1 |
| Holographic ink at 68% | Holographic details | 5.39:1 worst | 4.5:1 |
| Holographic alert `#8C2A1F` | Holographic failures and low-battery icon | 5.20:1 worst | 4.5:1 |
| Dark text `#ECE9E4` | Dark Mode values, titles, window text, on Ink | 14.27:1 | 4.5:1 |
| Dark text at 62% | Dark Mode details and captions | 6.2:1 | 4.5:1 |
| Dark Signal Blue `#7FA6D8` | Dark Mode arcs, links, secondary buttons | 6.87:1 | 3:1 (non-text), 4.5:1 (text) |
| Ink on Dark Signal Blue | Dark Mode filled buttons | 6.87:1 | 4.5:1 |
| Dark alert text `#F2857A` | Dark Mode failures and staleness | 6.92:1 | 4.5:1 |
| Secondary ink (ink at 62%) | Window captions, theme circles, reorder grip | 4.65:1 | 4.5:1 |

Before this pass, the battery sample age used ink at 50% (3.23:1) and failure
text used the icon red (3.21:1). Both failed 4.5:1 and were changed. Later,
window captions used the system secondary label color (3.88:1), the
unselected theme circle used ink at 36% (2.21:1), and the reorder grip used
the system secondary color at 55% (1.96:1); all now use secondary ink. A
later audit found four more: a stale score's arc at 62% (2.93:1), the charging
state in Landscape (white at 68%, under 4.5:1), the open tab in Appearance
(1.2:1 against the bar), and ink on the blue selection of the stats list
(3.2:1, and 2.2:1 for the grip). The arc is now at 70%, the charging state
uses the theme's secondary color, the open tab is filled with Signal Blue, and
selected rows use the system's selected-text color. Under
Increase Contrast, every secondary token is solid ink.

## Manual check procedure

Run these on the current release with the state gallery open for reference
(`swift test`, then open `.build/state-gallery/popover/index.html`). Record the
date, macOS version, and result in the log below.

1. **VoiceOver order.** Turn on VoiceOver (Command-F5). Move to the menu-bar
   icon with VO-M, M, press VO-Space, and confirm that the popover opens, not
   the menu. Then
   move through it with VO-Right. Expect: refresh status, each tile in order
   ("Readiness, 84, Good"), permission button if shown, battery,
   menu. Confirm a stale tile reads "Not updated; showing the last known value".
2. **Announcements.** In Appearance, select a stat in the list and press
   Option-Down; confirm the new position is announced. Copy the callback URL and
   confirm "Callback URL copied". Choose Refresh Now and confirm "Stats
   updated" (or the failure) is announced.
3. **Keyboard-only onboarding.** Disconnect, then complete all three
   Connection steps using only Tab, Space, and Return.
4. **Keyboard strip and menu.** Open the popover, press Tab to reach the
   first stat, then Left and Right Arrow to move and scroll, and Option-Right
   to move a stat. Confirm the new position is announced. Press Tab until
   the ☰ button shows its ring, press Space, and choose an item with the
   arrow keys and Return.
5. **Text size.** Set Appearance > Text size to Largest and check the
   popover at its narrowest width and every window for clipping.
6. **Reduced motion.** Enable Reduce Motion. Refresh and confirm the status
   label and spinner do not animate; drag a stat and confirm it moves without
   interpolation. In Holographic, move the pointer over the popover and confirm
   the background stays flat.
7. **Increase Contrast.** Enable Increase Contrast, reopen the popover, and
   check that details and the footer turn solid in every theme, and that
   window captions turn solid in Appearance and Connection.
8. **Focus.** Tab through Appearance and Connection and confirm a visible focus
   ring on every control.

## Manual check log

| Date | macOS | Checks | Result | By |
| --- | --- | --- | --- | --- |
| Not yet run | | | | |
