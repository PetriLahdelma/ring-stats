# Changelog

All notable user-visible changes are documented here. The project uses
versioned GitHub releases and annotated tags for new releases.

## Unreleased

### Added

- A fourth text size, Largest, at twice the standard size. Pop-up choices and
  buttons now follow the text size too.
- VoiceOver announces connection errors, a finished reauthorization, a
  disconnect, refused notifications, and stats shown or hidden from the
  keyboard. Window titles and setting groups are headings.
- Space or Return on a stat that failed to load retries it, and the
  Diagnostics report scrolls from the keyboard.

### Changed

- The stats spread across the popover, so five stats at the default width no
  longer leave an empty space on the right.
- The ring battery icon fills to the exact level, and its charging bolt is
  easy to see.
- The Landscape theme shows more of the ground and keeps its small text
  readable over the bright sky at every width.
- Appearance shows a small picture of each theme, and every tab groups its
  settings in the same cards. Connection's status page matches, and About
  shows the Ring Stats mark.
- The open tab in Appearance is filled with the accent color, and the Client
  ID and Client Secret fields keep their labels once filled.
- VoiceOver and Siri say "15 minutes ago" and "42 minutes" instead of "15m"
  and "42m", and VoiceOver reads the age of a heart rate.
- When Oura denies every stat, the tiles say "Needs access" and the popover
  mentions your Oura Membership, because Oura answers the same way when it
  has lapsed. Before, the refresh only failed.
- After Oura rate limits a whole refresh, opening the popover waits as long as
  Oura asks, up to an hour. Refresh Now still asks at once.
- The Holographic background does much less processor work while it follows
  the pointer. It looks the same.

### Fixed

- "Today's scores are in" respects quiet hours and comes afterwards, and no
  longer appears for old scores after a failed refresh.
- The low battery alert works again after a charge during quiet hours. Before,
  the next time the ring ran low could pass without a notification.
- "Charge before bed" estimates the drain correctly after a charge the app did
  not see, and works when quiet hours start and end at the same time.
- Ring Stats works on Macs set to the Buddhist, Japanese, or another
  non-Gregorian calendar. It asked Oura for the wrong year.
- A Keychain that could not be read when the app started is tried again,
  instead of leaving the app disconnected until you quit it.
- Running a Shortcut, or reauthorizing, no longer forgets the stat in the menu
  bar when that stat is hidden in the popover.
- Get Ring Stat says when a score is from an earlier day.
- Setting the Mac's clock back no longer stops refreshes until the time
  catches up.
- The browser page after sign-in no longer says "Connected" when you declined
  access, or before sign-in has finished.
- Signing in again while a refresh is running can no longer be undone by it.
- The menu and the popover no longer say that Oura is opening during an
  ordinary refresh, and a sign-in that is cancelled no longer leaves the
  window waiting.
- The Client ID and Client Secret fields are cleared once you are connected.
- Saving a diagnostics report says so when it fails.
- The loading spinner stops when you close the popover during a refresh. It
  used to keep drawing, unseen, until the refresh ended.
- Values under icons sit on one line; 42m sat higher than 58 before.
- "Refreshing…" is no longer too faint to read, and only the word "Retry" is
  underlined in the status line.
- The popover has a visible edge in Dark Mode.
- With a mouse connected, a popover with more stats than fit no longer loses
  its arrow or gains an empty band under the stats.
- Pressing the menu-bar icon with VoiceOver's keys could open the menu
  instead of the popover.
- The text size slider had no name in VoiceOver, and the refresh status lost
  the keyboard focus when it was used to retry.
- VoiceOver gave no name to the area that holds the stats.
- Several colors were too faint: a stale score's arc, "Charging" in the
  Landscape theme, and the selected row in the stats list. Turning on Increase
  Contrast now also applies to windows that are already open.

## 1.5.0 (2026-12-30)

### Added

- Open at login, off by default, in Appearance and on the last setup step.
  Without it, the icon, the notifications, and the background refresh stay
  off after a restart until you open the app.
- **See an Example**, on the first setup step and in the popover before you
  connect, fills the popover with made-up values, labeled as such, so you can
  try the app before creating an Oura developer app.

### Changed

- The setup window says that Gen3 and later rings need an Oura Membership,
  instead of stopping at Ring 4, and the README lists Oura Ring 5.

### Fixed

- The battery icon turns red below the low battery level you chose, instead
  of always below 20%. In the Landscape theme it stays white, as before.

## 1.4.2 (2026-11-03)

### Added

- Notifications in Appearance, all off by default: the low battery level is
  yours to choose (10% to 30%); quiet hours hold notifications and announce a
  still-low ring afterwards; "Charge before bed" watches today's drain and
  suggests charging in the evening when the ring would be low by morning;
  "Today's scores are in" says so once a day when the morning sync lands,
  without naming a value.
- The Connected step links to a voluntary week-in check-in thread, the
  project's only measure of whether it earns its place, since it keeps no
  telemetry.

### Changed

- Appearance is three tabs, Look, Notifications, and Stats, so the window
  fits a 13-inch display; stacked, its last control scrolled below the fold.
  Each tab is as tall as its own content, the window resizes to the tab,
  and it reopens on the last tab used.
- Tile ages and the battery row's "Stale" age tick while the popover is
  open, as the status line already did.
- A stat that failed with nothing to show reads "Retry" instead of
  "Unavailable", and clicking the tile refreshes.
- Resizing the popover ends on a width that shows whole stat tiles, four at
  the narrowest and seven at the widest, instead of slicing a tile at 420
  points with no hint that more stats were there.

### Fixed

- "Updated just now" fades three seconds after a refresh again, as it did
  before 1.4.0, instead of captioning the popover all the time. The age
  comes back once the data is older than the refresh interval, where it is
  a freshness warning, and "nothing published yet" never fades.

## 1.4.1 (2026-10-19)

### Changed

- First-run setup is two steps instead of three: the redirect URI, with its
  Copy button, now sits on the first step beside the portal link, because the
  portal asks for it when the application is created. The first step also
  says that Gen3 and Ring 4 need an Oura Membership, the credentials step
  links back to the portal, and after 20 seconds in the browser the window
  names the usual cause of a browser-side error.
- When every stat is waiting for today's scores, the popover says that they
  arrive after the ring syncs, and the status line reads "Checked 2m ago ·
  nothing published yet" instead of "Updated".
- The disconnected popover says connecting is free, takes about two minutes,
  and uses your own Oura developer app.
- A port already in use by another copy of Ring Stats is named as such when
  connecting, instead of a POSIX message.
- A declined consent in the browser is reported as declined; other provider
  error codes are no longer echoed.

### Fixed

- A background refresh or a Shortcut running while the browser was open for
  authorization no longer resets the Connection window, which dropped its
  Cancel button and re-enabled the fields mid-flow.
- Opening the popover after the authorization expired no longer demotes the
  state to "not connected" for Shortcuts and Diagnostics.
- A Retry-After longer than five minutes from Oura is honored when the
  popover opens, instead of re-hitting the rate-limited endpoint.
- A saved redirect URI outside the app's loopback address is ignored.
- A token refresh that finishes after a disconnect no longer restores the
  connection.
- The Appearance window now fits its content. At the standard text size its
  last line, the note about keeping one stat visible and reordering with the
  keyboard, was cut off; at Extra Large there was an empty band under the
  stats list.

## 1.4.0 (2026-10-10)

### Added

- Dark Mode. The Ring Stats theme and every window now follow the system
  appearance, with colors measured for contrast in both. Landscape stays
  dark and Holographic stays light.
- An optional value beside the menu-bar icon: today's Readiness, any other
  stat, or the battery percentage only when it is low. Off by default; set it
  in Appearance under "In the menu bar".
- The refresh status now stays visible ("Updated 2m ago") and is a button:
  click it to refresh. When an update fails it reads "Update failed · 1h ago
  · Retry", and the separate error sentence under the stats is gone.
- A stale stat shows how old it is ("Stale · 2h"), and so does a stale
  battery reading.
- Daily scores look back two days, so after an unsynced night the newest
  published score shows with its day ("From Oct 8") instead of nothing.
- A stat Oura has not published yet reads "Not published" instead of
  "No data yet" under an "Updated just now" status.
- The About menu item is now "About Ring Stats", matching its window.

### Fixed

- Reauthorizing a connection made before 1.3.2 failed with "invalid_request"
  at Oura, because the app still sent the old `127.0.0.1` redirect, which
  Oura now rejects. Every connection uses `localhost`; add that address to
  your Oura application if it only has the old one.
- A malformed rate-limit header from the API no longer crashes the app or
  silences refreshes; only whole seconds up to an hour are honored.
- Two refreshes could run at once when several parts of the app waited on
  the same fetch, which briefly hid the spinner and could drop a stat the
  other fetch had just loaded. Waiters now take turns.
- A freshly issued sign-in token is kept even if the Keychain cannot store
  it at that moment, instead of being discarded and forcing a new sign-in.
- The low battery alert re-arms when the ring has clearly recharged, not
  only when a charging sample happens to be seen, so a charge between two
  checks no longer silences every later alert.
- A battery reading kept through failures now expires after 24 hours like
  the stats do, instead of showing an old percentage indefinitely.
- On battery power, a failed refresh now counts as an attempt, so the app
  waits the full two hours instead of retrying every half hour.
- The first-run Connect button and the "Enable … Access" button drew grey,
  as if disabled, because the popover is never the active window. They now
  use the theme's own color.
- Four empty stray source files are removed from the repository.

### Accessibility

- Every control in every window is reachable with Tab by default. Before,
  Tab reached only text fields and lists unless macOS Keyboard navigation
  was turned on. Space activates buttons, links, and switches, the arrow
  keys step the text size, and keyboard focus draws a blue ring.
- In the Appearance stats list, Space shows or hides the selected stat and
  Option-Up and Option-Down move it.

## 1.3.6 (2026-10-03)

### Accessibility

- VoiceOver announces the result of Refresh Now: "Stats updated", that some
  stats could not be updated, or "Update failed".
- Increase Contrast now turns faded detail text, window captions, and
  control glyphs solid.
- Small text in the Appearance, Connection, Diagnostics, and About windows
  now meets 4.5:1 contrast; the system gray it used measured 3.88:1. The
  unselected theme circle and the reorder grip are now clearly visible.
- ACCESSIBILITY.md now starts with the rules every change must follow.
- The ☰ menu is reachable from the keyboard: Tab moves past the stats to
  it, and Space, Return, or Down Arrow opens it. Before, it could only be
  opened with the pointer unless macOS Keyboard navigation was turned on.
- Escape closes the Appearance, Connection, About, and Diagnostics windows.
- The Appearance theme choices are reachable with Tab and change with the
  arrow keys, like a macOS radio group.
- Stat tiles no longer show the system's rectangular focus box after a
  click or drag. Keyboard focus draws a rounded ring in the theme's color
  instead, and the pointer becomes a hand over a tile and while dragging it.

### Fixed

- Menu icons show again on macOS 27, which hides them unless an app asks.
  The ☰ menu and the menu-bar icon's right-click menu are now the same menu,
  and every item has an icon, including Reauthorize Permissions and Quit.
  The icons share one width, so every title starts at the same edge.

## 1.3.5 (2026-10-03)

### Security

- Release provenance archives are now free of local paths in every form. The
  1.3.4 archive still carried the build machine's folder path in the candidate
  manifest, where it was written JSON-escaped, and a temporary-folder path in
  its debug symbols. Paths are now rewritten in both forms, the build maps the
  temporary folder out of debug symbols, and publishing fails on any local
  path. No release has contained credentials or keys.

## 1.3.4 (2026-10-02)

### Security

- The sign-in listener closes each connection only after macOS has stopped
  watching it, answers requests where it reads them so every connection stays
  counted and closable, and accepts connections in bounded batches so a
  program connecting nonstop cannot starve sign-in.
- Release provenance archives no longer include the build machine's local
  folder paths, and publishing fails if any remain. Earlier archives contain
  the maintainer's build paths; they hold no credentials or keys.

## 1.3.3 (2026-10-02)

### Security

- During sign-in, another app on the Mac could listen on the
  `127.0.0.1:43828` callback address alongside Ring Stats 1.3.2 and receive
  the authorization code. Ring Stats now holds the callback port exclusively
  on both `127.0.0.1` and `::1`. The code alone cannot be exchanged without
  your Client Secret.

## 1.3.2 (2026-10-02)

### Fixed

- New connections could not be set up: Oura's developer portal now rejects
  the `http://127.0.0.1:43828/oauth/callback` redirect with "http protocol is
  only allowed for localhost". Ring Stats now uses
  `http://localhost:43828/oauth/callback` for new connections and listens on
  both loopback addresses. Existing connections keep the address they
  registered.

## 1.3.1 (2026-10-02)

### Fixed

- The Stress and Resilience icons were swapped compared with the Oura app.
  Stress now shows waves and Resilience shows wind lines.

## 1.3.0 (2026-09-30)

### Added

- Holographic theme: black gauges, icons, and text on pastel marbled
  holographic foil, which twists slightly and pinches under the pointer.
- Background refresh: Ring Stats refreshes the visible stats every 30 minutes,
  so they are current when you open the popover. On battery power or in Low
  Power Mode it waits at least two hours between fetches.
- Low battery alert, off by default in Appearance: one notification when the
  ring drops below 20%, and another only after it has charged.

### Changed

- The connection window's main action is now a solid blue button and Back is
  a blue outline, so the next step stands out even when the window is not
  active.

## 1.2.0 (2026-09-28)

### Fixed

- The charging bolt disappeared into the battery icon above about half charge.
  It is now cut out of the fill, as in macOS, and shows at every level.
- A stat that fails to refresh keeps its last known value, dimmed and marked
  "Not updated", instead of turning into "Unavailable" while the refresh
  reports success. Failed stats are retried on the next open after a minute,
  or after Oura's Retry-After, and a value older than a day is no longer shown.
- A missing battery permission is shown as "Needs access" with an Enable
  Battery Access action instead of an endless partial refresh.
- The OAuth listener no longer waits forever when its port is already taken.
- The battery gauge rendered white in the default theme; it is signal blue
  again, and the options menu now uses the theme color.
- "Updated now" no longer freezes while the popover stays open.
- Tile details no longer truncate: earlier-day values read "From yesterday",
  and missing permission reads "Needs access".
- Small failure text now meets 4.5:1 contrast.
- Opening the popover no longer puts a focus ring on the first stat.

### Changed

- The battery row no longer says "Not charging". A charging ring reads
  "Charging", and one in its charger at 100% reads "Charged".
- The status line shows a spinner and "Refreshing…" while fetching, confirms
  "Updated just now" for three seconds and then fades, and stays visible when
  data is old or a refresh failed or was partial.
- Landscape keeps score labels, so both themes show the same information.
- The battery row no longer shows when the reading was sampled.
- Customize left the metric strip; stats are customized from Appearance in
  the menu. The strip fades at edges where more stats continue.
- Connection is now a three-step guided setup that ends on "Connected
  securely" and opens the popover.
- Release tags must be signed, and releases publish a provenance archive.

### Added

- Shortcuts actions: "Get Ring Stat" returns any of the six stats, and "Get
  Ring Battery" returns the battery percentage. Both refresh from Oura when
  the data is more than five minutes old and write nothing to disk.
- Text size: a stepped slider in Appearance, from a small to a large "Aa",
  offers Standard, Large, and Extra Large, scaling the popover's text and
  tiles and every window.
- Keyboard access to the stats row: Tab reaches it, arrow keys move and
  scroll, and Option-arrow reorders.
- Ring Stats now runs in the App Sandbox; existing preferences move into its
  container on first launch.
- Releases publish a CycloneDX SBOM and a signed in-toto attestation.
- Diagnostics: privacy-safe events in the macOS unified log and a report you
  can review, copy, or save. It never contains health values or secrets.
- State gallery renders of every popover state, theme, and width.
- THREAT_MODEL.md, ACCESSIBILITY.md, and a usability study protocol.

- Local candidate installation now preserves the prior app at a printed Trash
  recovery path, restores it after injected install failures, and never
  recursively deletes the installed bundle.
- Candidate builds now retain matching universal dSYMs and emit tree-bound
  provenance manifests; explicit local Gate A and exact-artifact Gate B approval
  preflights protect later remote release steps.

## 1.1.1 — 2026-09-27

### Fixed

- Metric reordering now uses a contained move interaction without a copy badge,
  shifts neighboring metrics live, and cancels cleanly when released outside.

## 1.1 — 2026-09-27

### Added

- Five-minute refresh-on-open policy, manual refresh, footer freshness, and
  stale snapshot retention.
- Per-reading source-day or sample-age context.
- Metric-aware OAuth scopes and endpoint fetching.
- Typed app/auth/API state, rate-limit guidance, and authorization cancellation.
- Numeric `127.0.0.1` callback, fragmented callback handling, and resilience to
  invalid local connections.
- Data-protection Keychain preference with compatible-Keychain and plaintext
  migration.
- Connection, privacy, release, and project architecture documentation.
- Universal application/DMG artifact verification and app icon verification.

### Changed

- Reauthorization now obtains and saves a replacement token before attempting
  to revoke the previous token.
- Concurrent token users share one refresh operation.
- Connection and deletion controls remain reachable in all configured states.
- Hidden statistics no longer produce health endpoint requests.
- Older daily values and heart-rate samples no longer appear without freshness
  context; timestamped records are sorted by parsed dates.

### Fixed

- Landscape Resilience values and the Customize icon now align with the other
  metric values.
- Default-theme donut charts no longer clip at the top of their gauge bounds.
- OAuth redirect/listener mismatch between `localhost` and IPv4 loopback.
- Indefinite loading, stale-data ambiguity, case-sensitive SwiftPM test layout,
  callback fragmentation/cancellation, and full-screen/Escape popover behavior.

## 1.0 — 2026-09-26

- First public Ring Stats release.
- Developer ID-signed, Apple-notarized universal DMG with SHA-256 checksum.
- Readiness, Sleep, Activity, Heart Rate, Stress, optional Resilience, battery,
  customization, and two visual themes.
- Bring-your-own Oura OAuth credentials stored in macOS Keychain.
