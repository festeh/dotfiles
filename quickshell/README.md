# Quickshell desktop shell

Launcher, workspaces, keyboard layout, volume, network, battery, clock, calendar, and tray built independently of AGS. `Theme.qml` borrows its Catppuccin colors,
rounded container, and right alignment from `ags/style.css`.

Run `./quickshell/run` from the dotfiles checkout. This entry point also supplies
the native menu palette; starting `quickshell --path ~/dotfiles/quickshell`
directly uses the system menu colors. Quickshell reloads QML edits live;
restart the shell after editing imported JavaScript logic.
Install the `papirus-icon-theme` package, or install Papirus and Papirus-Dark
under `~/.local/share/icons` for the current user. The shell selects Papirus-Dark
directly, without a wrapper theme or custom fallback. Theme changes require a
shell restart so Qt rebuilds its icon lookup.
Stop with `quickshell --path ~/dotfiles/quickshell kill`.
Hyprland starts the shared shell through UWSM at graphical login using
`shell-launcher --start`. This keeps the bar and app catalog warm without
opening the launcher or taking focus. Category hotkeys can also recover the shell
if it is not running.

Quickshell is the active bar on host `360`; AGS is stopped and its startup service
is no longer installed by that host's configuration. The AGS sources remain
available for reference. pCloud's autostart waits for the tray watcher without
starting AGS.

Each monitor gets a transparent top row that reserves 44 pixels. Only the
workspace strip and status widgets receive pointer input;
the clock remains visible when there are no tray items. All tray items remain visible, including
passive items, so applications do not silently disappear.

## Launcher

The launcher replaces the Rofi bindings in the Hyprland template and its generated
host config. `~/.local/bin/shell-launcher` links to `quickshell/launcher`; it starts
the shared shell when necessary, then sends a typed IPC request. The centered
overlay follows the focused monitor, takes keyboard focus, and dismisses on an
outside click. Opening the same category toggles it; another category hotkey
switches it. The sidebar is alphabetical.
The `quickshell-launcher` layer has its animations disabled, so the popup appears
immediately instead of inheriting the desktop's long layer/fade transitions.

| Category | Hotkey |
| --- | --- |
| Apps | Super+D |
| Books | Super+B |
| Clipboard | Super+V |
| Power | Super+Shift+M |
| Shortcuts | Super+/ |
| Widgets | Super+Shift+D |

Super+S opens the existing screenshot capture tool; its saved notification expires after five seconds.

Ctrl+J/K and Up/Down select results or widget controls. Ctrl+H/L switches
categories without losing search text. Reopening starts a fresh search in the
requested category, defaulting to Apps. Enter activates; Escape always closes,
including from cards and buttons. Escape/Enter tips are deliberately omitted.
There are no Normal/Insert modes, global All view, or Commands category; the old
Super+R command binding is retired. Clipboard uses Enter to copy and close, or
Shift+Enter to copy and paste into the original window. The launcher hides before
dispatching actions. Paste uses Hyprland's addressed `send_shortcut` and checks
that the original window regained focus; it never types into an unrelated window.
Text pasted into Kitty uses its Ctrl+Shift+V binding, so terminal apps receive
text rather than Ctrl+V (which Codex treats as image paste). Other apps and image
entries use Ctrl+V.

Apps use GIO's desktop catalog, visibility rules, change monitor and launch API,
preserving desktop field codes, working directories, terminal apps and D-Bus
activation. Search runs in QML over normalized cached metadata, with match
quality ahead of local usage when ranking. There is no subprocess per keystroke.
The backend has no arbitrary shell-command execution interface.

Books show compact cover rows, title, author, shelf and format. A background
initial scan indexes the library; subsequent file events rescan the changed
directory, recursing only into new subtrees. Opening again reuses the index.
F5/Refresh forces a rescan. If the mount is unavailable, the next Books open
tries it again. The launcher helper acknowledges open and refresh requests
before scanning. After five seconds without an acknowledgement, the launcher
restarts the helper once and reloads the category if it is still visible.
A second failure shows a message with a manual refresh option.
Visible covers render one at a time in low-priority, time-limited processes and
update without moving keyboard selection. FB2 covers come from their embedded
cover image; blank thumbnails use the reader icon instead. Activating a book
selects it in Reading Desktop and opens its reader and saved Codex conversation.
Super+Shift+B stops the pair or reopens the last selection. Existing book
recency is imported locally.
`QS_BOOK_LIBRARY` optionally overrides the default library root before startup.

Clipboard retains `cliphist` storage and the existing text/image capture watchers.
Entries are numbered before the icon, starting at 1 for the newest. Down and
Ctrl+J step toward older entries and stop at the end. Searching numbers the
matches in the same newest-first order.
Text entries use a T icon and images a picture icon, without redundant type labels.
It reads on opening, then follows database changes only while visible. Search
covers cliphist's previews (currently truncated to 100 characters), not full
stored text. Selected contents remain raw bytes through decode/copy, so images
are preserved. Text entries explicitly offer UTF-8 plain text, including single
characters that MIME inference can mistake for binary data. Shortcuts are
discovered from described live Hyprland bindings, and their actions run after
focus returns. Power actions execute immediately;
unavailable system capabilities are disabled. Lock is unavailable until a screen
locker is configured, rather than issuing a lock request that does nothing.

Widgets has four firmware power-profile choices, Sleep behavior and AI usage.
Calendar and Audio stay in the bar.
Sleep behavior offers explicit **Sleep after 25 min** and **Stay awake** choices,
with a mauve border and label marking the selected choice. Supporting copy explains
the current mode; a separate amber message reports other apps preventing sleep
without changing that selection. There is no explanatory footer.
Leaf, moon, scales and lightning icons identify Low power, Quiet, Balanced and
Performance; the active profile keeps its mauve border and label.
Profile state follows sysfs priority notifications and is refreshed on opening
and resume. Changes use the existing installed Polkit helper and are read back
before success; Quiet is preserved without installing power-profiles-daemon.
No profile polling timer or new native Quickshell patch is used.

The Stay awake choice owns an idle-only logind inhibitor through the optional
`quickshell-keep-awake.service` user unit. The host configuration installs its
symlink; run `systemctl --user daemon-reload` after installation. It is not enabled
for automatic startup. The lease survives closing/reloading the shell and normal
suspend/resume, but stops with `graphical-session.target` at logout. The existing
25-minute swayidle suspend timer stays running. Its startup command includes
`idlehint 1500`, which makes swayidle connect to logind and follow idle inhibitors;
a timeout-only command does not establish that connection. Releasing the final
idle inhibitor starts a fresh 25-minute interval on the installed swayidle/Hyprland
versions.
Manual suspend and lid behavior remain available. The card reads acquired
inhibitors instead of maintaining an optimistic Boolean; other apps' inhibition
is also reported.
A coffee-cup indicator appears in the bar only while **Stay awake** is on.
Click it to open the Sleep behavior settings. It reads the acquired inhibitor
at startup and follows changes even while the launcher is closed; normal sleep
mode and other apps' inhibitors leave the indicator hidden.

### AI usage

Open Widgets with **Super+Shift+D**. Bars show remaining subscription allowances.
Credit cards show the available balance. OpenAI and Gemini show the amount
that expires next, the number of calendar days left and the date. Ollama
shows its monthly reset. After a grant's expiry date, the card labels the
saved amount as the last balance until you refresh it. Hover over a card
for check times and expiry or reset details. Readings older than ten minutes are
marked stale. Once a window resets, its previous percentage is only shown in
the tooltip. Use Page Up and Page Down to scroll on smaller displays.

On opening and every 30 seconds while visible, `provider_usage.py` reads the
active Claude Team account's `cachedUsageUtilization` entry in `~/.claude.json`.
When you open Widgets with a missing, stale or expired reading, Quickshell asks
the installed Claude Code CLI to refresh its cache. **F5** also requests a
refresh. These requests have a one-minute cooldown. The timer only rereads
the cache and never starts Claude Code.

Claude Code handles its own sign-in and contacts Anthropic. The widget sends
a single experimental `get_usage` control request in safe mode with no model
prompt, tools or session persistence. It discards the response and displays
only the matching account's cached allowances. The widget never reads the
credential store or forwards Claude data to `private`. If a Claude Code update
changes the protocol or cache format, the last reading can become stale.

The other cards come from `ssh private provider-usage status`. The standalone
collector in `~/infra` refreshes subscriptions every five minutes. **F5** also
requests a server collection. If SSH fails, the last server readings remain
visible with an offline warning.

Opening Widgets and passive polling use saved API balances. Click **Refresh API
credits** in the AI usage header to check OpenAI and Gemini together. **F5**
and the main refresh button include both checks in a full refresh. These
actions share a one-minute cooldown for the billing pages.

`provider-api-credits collect --upload` uses Kimi WebBridge to read OpenAI
Credit grants and Google AI Studio billing in temporary background tabs in
your signed-in browser. The Gemini API card shows eligible Google Cloud
credits on the selected billing account. Each successful reading goes to
`private` over SSH. A failed check leaves that card's previous balance visible.

### Launcher history and checks

History is private local data under `$XDG_STATE_HOME/quickshell/launcher.json`
(default `~/.local/state`); covers live under `$XDG_CACHE_HOME/quickshell/launcher`
(default `~/.cache`). Filenames and clipboard values are never logged or written
into repository files. Runtime IPC `launcher.status` exposes counts/state, not
queries or result contents. Example:

```sh
quickshell ipc --path ~/dotfiles/quickshell call launcher open widgets
quickshell ipc --path ~/dotfiles/quickshell call launcher close
node --test quickshell/tests/launcher-logic.test.cjs
python3 quickshell/tests/launcher-backend.test.py
python3 quickshell/tests/provider-usage.test.py
python3 quickshell/tests/check-launcher-ui
```

The UI check uses an offscreen window with the production content/controller and
a mock transport. It never sends keys to desktop applications or executes power
actions. Backend checks include a harmless fixture desktop launch to verify field
codes and working directory, binary copy, safe addressed paste, incremental
indexing, unavailable actions and failed profile authorization.

## Work Gmail and Calendar

Two compact widgets live in the main status row. Gmail shows an envelope and an
unread-inbox count only when nonzero. Left click opens sender/subject/snippet
previews with a separate **Mark as read** action; right click opens work Gmail.
Clicking a message opens its thread in Gmail. Reading a preview does not mark it
read. The read action removes only `UNREAD` after Google confirms success and
keeps the popup open. Failures preserve the count and allow retry.

The AGS implementations and styles are retained. `ags/features.ts` sets
`legacyStatusWidgetsEnabled` and `legacyGoogleWidgetsEnabled` to `false`, disabling
the old right-hand bar controls and Google extra row. The Google polling helper
and clock timer also stay inactive behind these flags. The AGS service is retired
on host `360`, including its workspace row. Agent pills and their polling tracker
are retained behind `legacyAgentStatusEnabled = false`. The recording implementation is retained,
with its Super+E shortcut removed.

Calendar shows a meeting icon and the current/next meeting's start time only for
today. `outOfOffice` uses a palm, including all-day absences. Left click opens the
upcoming agenda; each row opens its Google Calendar link. Right click opens work
Calendar. Both popups close with Escape or an outside click. Event titles and
message text are plain text; mail HTML, remote images and attachments are not loaded.

`GoogleWorkState` owns one persistent Python process across monitors. Gmail
bootstraps an exact paginated unread-inbox ID list, then checks mailbox history
every 60 seconds. Only changed IDs are reconciled. Preview pages are fetched on
opening and cached; private custom Gmail queries tag messages on demand. An
expired history cursor causes a full unread-index refresh. Calendar fetches a
paginated eight-day agenda every three minutes. Meeting boundaries and midnight
update locally using the shared clock and one boundary timer. Resume and network
reconnection trigger a coalesced refresh; failed requests use bounded backoff.
Gmail and Calendar each keep their cached display for the first minute of a
temporary sync failure. The shell retries the affected service every 15 seconds
during that minute and restarts the helper if it stops.
When reconnection is needed, the affected widget shows a red `!` badge, border
and tinted background immediately. A sync failure that lasts a minute turns the
affected widget amber until it recovers. Icons stay fully visible,
including when there is no unread count or meeting time to display.

Install the small Google authentication environment using the system interpreter
so it also sees the installed PyGObject D-Bus bindings:

```sh
uv venv --python /usr/bin/python3 --system-site-packages \
  ~/.local/share/quickshell/google-work-venv
uv pip install --python ~/.local/share/quickshell/google-work-venv/bin/python \
  'google-auth-oauthlib>=1.2,<2'
```

The `google-work` wrapper can use another interpreter via `QS_GOOGLE_PYTHON`.
OAuth desktop credentials live in
`~/.config/quickshell/google-work/credentials.json`; account and optional bucket
settings use `config.json` beside it (see `google-work.example.json`). Tokens live
in `~/.local/state/quickshell/google-work/token.json`, with private cached state
under `~/.cache/quickshell/google-work`. All writes use mode 0600 and atomic
replacement. Standard XDG roots and `QS_GOOGLE_CONFIG`, `QS_GOOGLE_STATE`,
`QS_GOOGLE_CACHE` overrides are supported. Never commit account data or tokens.

`./quickshell/google-work --migrate-ags` imports existing local credentials,
authorization and custom queries once without overwriting a new configuration.
The Google project/client is retained under Desktop Work Hub branding. The work
mailbox is pinned after validation, and web links select that account instead of
relying on browser account index 1. Enabling **Mark as read** requests
`gmail.modify`; Calendar retains `calendar.events.readonly`. Existing read-only
tokens continue to show mail and meetings while the popup offers authorization.
Only an explicit Connect/Enable action opens the browser consent flow, using
PKCE and a loopback callback. A sign-in to a different mailbox is rejected.
Google apps in external Testing status normally need renewed consent after seven
days; renaming the app does not change that Google setting.

Counts-only diagnostics and checks:

```sh
quickshell ipc --path ~/dotfiles/quickshell call work status
python3 quickshell/tests/google-work.test.py
node --test quickshell/tests/google-work-logic.test.cjs
python3 quickshell/tests/check-google-work-ui
```

The UI check uses fake mail/meetings in an offscreen window. It verifies both
mouse buttons, event links, individual read actions, failed writes, zero counts,
out-of-office icons and Escape without modifying actual mail.

## sb today

A compact widget at the start of the status row lists today's open tasks from
sb, the vault app (`~/projects/sb`). It shows a checklist and the number of
tasks that are due or scheduled today or earlier; the number is red while any
of them is overdue. It is hidden when nothing is left and while sb is not
running.

Left click opens the tasks: overdue first, then today, each with its project,
its own reminder time (with `!` for a reminder that repeats until done), an
in-progress marker, and the due date of an overdue task. The checkbox completes
a task in sb exactly as sb's task board does, so a recurring task moves to its
next date and the change syncs to the phone; the popup stays open, and a failed
completion is shown and leaves the task in place. Clicking a title opens that
task in sb. The field at the bottom adds a task due today. Up/Down select a
task, Space completes it, Enter opens it, Tab reaches the field, and Escape
closes. Right click opens sb's task view.

sb decides everything: which tasks count, their order, and which are overdue,
by the same rule as the Today section of its board. It serves them while it
runs on a private socket, `$XDG_RUNTIME_DIR/sb/today.sock`, one JSON line each
way (`client/src/widget.rs` in sb). `SbTodayState` connects when sb's
tray item (`id` `sb_status_icon_<n>` from Electron, or the old `sb`) appears
and drops the widget when the socket closes, so nothing polls; sb sends a new
snapshot whenever a vault change or midnight changes today. A development
build of sb serves `today-dev.sock` instead and leaves this widget alone.

Counts-only status and checks:

```sh
quickshell ipc --path ~/dotfiles/quickshell call sb status
node --test quickshell/tests/sb-today-logic.test.cjs
python3 quickshell/tests/check-sb-today-ui
```

The UI check runs the production widget and popup offscreen against a fake sb
serving made-up tasks. It covers both mouse buttons, completing, quick add, a
refused completion, opening a task, and hiding when the day is clear.

## Tray

- Left click activates an application, or opens its menu for menu-only items.
- Right click opens the native menu, including dynamic and nested submenus.
  It uses our Catppuccin colors with Qt's standard shape, spacing, and
  checkbox/radio indicators. Selection text is mauve.
- Middle click sends the application's secondary action.
- Vertical and horizontal scrolling are forwarded to the application.
- After clicking an icon, use Left/Right, Home/End, or Tab to navigate.
  Enter/Space activates; Menu or Shift+F10 opens the menu; Escape clears focus.
- Pointer movement clears the keyboard highlight, so only the current icon is
  highlighted. Keyboard navigation restores its own focus indicator.
- Tooltips use one compact line with normalized whitespace and 6px horizontal /
  3px vertical padding. Long text is elided. Items requesting attention get a
  yellow border and dot.

## Keyboard layout

A compact mauve `RU` lettermark appears immediately left of the volume while the main
physical keyboard uses Russian. It hides for other layouts and unavailable data.
The letter shapes are SVG paths, selected as option 04 in the icon comparison;
they render without relying on installed fonts.
Click, press Enter/Space, or use the accessibility action to cycle the identified
keyboard's configured layouts. Hover or focus for its current layout name.

`LayoutState.qml` is shared across outputs. One transient `hyprctl -j devices`
request finds the main keyboard at startup; `activelayout` events from the
existing native Hyprland connection update its name directly. Config reloads and
events from another physical keyboard trigger a coalesced device refresh so the
widget can follow a newly selected main keyboard. Virtual keyboards are ignored.
The device name is discovered rather than hardcoded, and switching uses separate
process arguments. A follow-up snapshot confirms the result of an explicit click.
Newer events take precedence over an older snapshot already in flight.
There is no periodic polling, persistent helper process, or new core patch.
Requests have a two-second timeout and at most two retries after a failed read;
later relevant events can retry after recovery. The native event connection's
restart limitation described below also applies to layout events.

Check discovery, event updates, activation, races, and idle behavior without
changing the user's keyboard:

```sh
node --test quickshell/tests/layout-logic.test.cjs
python3 quickshell/tests/check-layout
```

Compare 16 flags, lettermarks, and icon-set alternatives in the standalone
[`previews/layout-icons.html`](previews/layout-icons.html) page. It previews the
same bar slot, symbol colors, icon heights, and hiding the indicator on English.

References: [Hyprland layout events](https://wiki.hypr.land/IPC/) and
[hyprctl commands](https://wiki.hypr.land/Configuring/Using-hyprctl/).

## Volume

The volume pill sits immediately left of the network. Its rounded speaker icon
shows three volume levels; zero has no waves, mute adds a soft red × beside the speaker, and
unavailable data is gray with a question mark. Hover for the output name, mute
state, and exact percentage in one compact line.

The bar groups the speaker with compact −/+ buttons and shows no percentage.
Left click on the speaker toggles mute; −/+ adjust by 5%, matching AGS.
Right click opens Sound controls; scrolling changes volume by 2% per notch.
Tab moves between buttons and Enter/Space activates the focused button. Down,
Menu, or Shift+F10 opens the popup; middle click or M also toggles mute.
Each button has its own hover/focus highlight. The rounded popup has a mauve
slider, percentage, explicit Mute/Unmute action, and an output list with the
current device highlighted. Device nicknames keep labels such as Speaker and
HDMI 1 readable without a repeated hardware prefix. Escape, the close button, or an outside click closes
it. Only one sound popup can be open across outputs, and it is created on demand.

`VolumeState.qml` uses the stock native PipeWire service, enabled at build time.
All outputs share one connection, and only the current output's detailed audio
properties are tracked. Changes from other applications, device removal, and
PipeWire restarts update the widget through events. There is no polling timer,
audio helper process, peak meter, or added Quickshell source patch.

Percentage follows the loudest channel. Adjustments preserve channel balance,
including through zero, and leave mute unchanged. Controls cannot increase
volume above 100%; externally boosted values remain visible and wheel-down can
reduce them gradually. A drag that began on a different default output cannot
change the replacement device. Selecting an output sets PipeWire's preferred
default; WirePlumber applies that preference, and the highlight follows the
actual default. A failed switch reports an inline message after five seconds.

## Network

The network pill sits immediately left of the battery. Its vector icon shows
Wi-Fi strength in three coarse levels (dot, one arc, two arcs), Ethernet, or
another connection type. The tooltip retains the exact signal percentage.
Known mobile hotspots use a phone icon when an associated saved NetworkManager
profile has `user.data["dotfiles.mobile-hotspot"] = "true"`. The profile is tagged
once through NetworkManager; its name and credentials stay outside this checkout.
`NetworkState.qml` reads the tag with the stock `NMSettings.read()` API and follows
profile updates. This is explicit recognition of a known hotspot, without a
metering heuristic, classification cache, or custom native module.

Hover, or focus with Tab, for one compact line containing the connection name,
Wi-Fi strength, the mobile-hotspot label when tagged, and connectivity status.
Disabled radios, hardware blocks, connecting/disconnecting, and disconnected
states have distinct descriptions. Captive portals and limited/no
internet get a yellow warning only when NetworkManager connectivity checking is
available and enabled. Unknown strength stays unknown rather than showing 0%.

`NetworkState.qml` shares stock `Quickshell.Networking` across outputs. It chooses
the first connected device, then a connecting/disconnecting device or Wi-Fi
adapter. This does not identify NetworkManager's primary route. Native model
and property changes update the icon and tooltip while the picker is closed.
There is no persistent status helper, polling timer, scan request, connectivity
probe, or Quickshell networking patch. The native Wi-Fi scanner remains disabled.
Click or press Enter/Space/Down to open the Wi-Fi picker. It pins the connected
network first and orders other networks by live strength, with stable name ties.
List items show signal icons without percentages; the bar tooltip keeps the exact value.
It groups access points by raw SSID and security family, so an open access point
cannot replace a secured network with the same name. The connected row reports
the active access point's strength rather than a stronger unconnected neighbour.
Use Up/Down/Home/End and Enter to select a network; Escape or an outside click
closes the popup. Escape first cancels an open password prompt.

Saved compatible profiles are reused, choosing the most recently used profile.
New personal WPA/WPA2/WPA3 networks prompt for a masked password; open and
enhanced-open networks connect directly. A failed personal connection allows
password retry. Updating a saved password preserves the profile UUID and other
settings. NetworkManager owns profile and secret storage. Passwords travel over
the helper's stdin and D-Bus, never command arguments or our cache files, and the
input clears on submit, cancel, and close. New enterprise/WEP configurations need
a configured NetworkManager profile. The explicit Disconnect and Turn off
buttons control Wi-Fi; selecting the already connected row does nothing.

`network_picker.py` uses the installed Python/PyGObject/libnm stack. One helper
runs only while a picker is open; only one picker can be open across outputs.
It requests one scan when opened or Wi-Fi is enabled, and another on Refresh.
There are no periodic scans: libnm signals update the list and signal ordering,
and idle callbacks coalesce changes. A one-shot timeout ends a pending scan's
visual state. Closing the picker removes the helper and its subscriptions while
the bar's native status observer continues. This adds no Quickshell core patches.

## Battery

The battery sits immediately left of the clock. Its vertical vector indicator
fills from the bottom to the actual charge level while on battery or charging.
Charging uses green without an overlay. When plugged in without charging, the
icon shows a full green battery; the tooltip retains the actual charge level.
The bar shows only the icon in a fixed-width pill; the exact percentage is
available on hover.
While discharging on battery power, the icon stays text gray above 20%, turns
yellow at 11–20%, peach at 6–10%, and red at 0–5%. Charging overrides the
percentage color with green; paused charging on battery stays neutral. The low (20%) and
critical (5%) thresholds match the current UPower policy on this machine.
Missing batteries are hidden; unavailable data
shows a question mark instead of an invented `0%`.

Hover, or focus with Tab, for a compact one-line tooltip containing the percentage, state,
approximate remaining/charging time, and power in watts when available. Unknown
estimates are omitted. Direction comes from the charging state, not the sign of
the rate, and paused/complete states do not reuse stale estimates.

`BatteryState.qml` shares the native UPower display device across outputs and
reacts to D-Bus property changes. There is no battery timer, command polling,
notification sender, power-mode switch, or charging-limit control. UPower owns
hardware refreshes, including after resume. The Quickshell notification service
and system power policy operate independently of battery monitoring.

## Notifications

Quickshell owns `org.freedesktop.Notifications`. AGS's original notification
implementation is retained behind `legacyNotificationsEnabled = false` in
`ags/features.ts`; disabling that call also prevents AstalNotifd from acquiring
the notification service. AGS's remaining widgets stay active.

One native `NotificationServer` serves all monitors. Compact cards appear at the
top right, below reserved bar space, on the monitor focused when they arrive.
Monitor removal moves live cards to an available output. Popups do not take
keyboard focus, and their rounded input regions leave gaps clickable through.

Explicit sender timeouts are respected, in milliseconds. Zero means no automatic
expiration. When no timeout is supplied (`-1`), low and normal notifications
default to 30 seconds; critical notifications stay until dismissed. An explicit
positive timeout also applies to a critical notification.
Hover does not extend a deadline; leaving a hovered noncritical card dismisses
it immediately. A thin mauve outline traces the rounded border clockwise from
the top center, completing one lap at the notification's deadline. It resets
when notification content changes and resumes at the correct position after
reload or suspend; only visible cards animate.
Clock reconciliation never rewinds the outline, and a completed lap stays full
until expiration instead of restarting for a final frame.
Notifications without a deadline have no timeout indicator. Critical notifications
do not dismiss on hover leave. Sender withdrawal and action
semantics, including resident actions, are handled by the native service.
Timeout sends the expired close reason; the close button and hover leave send
the user-dismissed reason.

At most three cards are visible, with fewer on short screens. Critical alerts
have priority, while the stack under the pointer stays in place on arrival.
Hyprland animations are disabled for the notification layer: animating its height
when a card disappears stretches the colored border into a temporary rectangle.
The timeout outline still animates within each card.
Queued ordinary notifications keep their original deadline. Ordinary bursts are
bounded to 64 active notifications; excess entries expire instead of growing a
backlog. There is no notification center, saved history, DND, or server sound.

Bodies and summaries are literal plain text. App icons and action icons use the
current theme with a bundled bell fallback. Local images and native `image-data`
have bounded display sizes; remote image URLs are not fetched. Cards support
default actions, separate action buttons, and numeric progress hints.

One single-shot timer handles expiration; a `gdbus monitor` process subscribes to
logind resume events without polling. Resume reconciles wall-clock deadlines
immediately, and visible relative timestamps reuse the existing shared clock.
QML reloads retain only lifetime/monitor metadata through `PersistentProperties`;
they preserve the original deadlines and live native actions without disk writes.

Notifications use the stock native service without a notification source patch.
QML observes its public content, including action labels, hints, urgency, and
timeout. Changes are combined into one deadline reset while preserving the card.
An identical resend has no observable property change and retains its original
arrival time and deadline; it does not restart the timeout outline. Reload also
preserves existing deadlines.

Validation uses a private D-Bus session, real notification method calls/signals,
and the production cards with Qt mouse events:

```sh
node --test quickshell/tests/notification-logic.test.cjs
quickshell/tests/check-notifications
# Optional full 30-second animation/expiration regression:
quickshell/tests/check-notifications --deadline
```

Privacy-preserving live status: `quickshell ipc --path ~/dotfiles/quickshell call notifications status`.

## Clock and calendar

The clock sits immediately left of the tray and displays 24-hour `HH:mm`.
Hover for the full date; click or press Enter/Space/Down to open the calendar.
The calendar starts weeks on Monday, highlights today, and supports previous /
next month, selecting a date, and returning to Today. Arrow keys move the
selection, Page Up/Down changes the month, Home returns to today, and Escape
or an outside click closes it. The calendar is created only while open.

`ClockState.qml` shares one stock minute-precision `SystemClock` across all
outputs. There is no per-second polling, spawned clock/date process, or clock
source patch. Its QML `refresh()` function toggles the clock's `enabled` property
off and on to sample the current time and realign the next minute tick. The
existing logind subscription in `NotificationState.qml` calls it on resume;
opening the calendar also refreshes immediately. No additional resume monitor
is started for the clock.

System-clock corrections appear at the next native tick or explicit refresh.
DST handling follows upstream; the former timerfd and DST workarounds have been
removed.
Calendar arithmetic uses local civil dates at noon to handle month ends,
leap years, and DST without skipping dates.

Applications decide what activation, secondary activation, and scrolling do.
The tray uses Quickshell's event-driven StatusNotifier service and native menu
anchors; it does not poll applications or run commands for clicks.
It can share the existing StatusNotifierWatcher with AGS.
Icons are sorted by category and application ID so their order survives reloads.
Native menus use `menu-palette.json` for Catppuccin colors, including nested menus.
The `run` entry point sets `QT_GUI_GTK_JSON` to its absolute path before Qt starts;
login startup and launcher recovery both use that entry point. The palette is
scoped to this shell process. Qt's GTK platform backend reads this file without a
Quickshell source patch or stylesheet. This is an internal Qt backend setting;
check it after Qt upgrades. Restart the shell after changing the palette.
Menu shape, spacing, fonts, and indicators follow Qt's standard style.
Missing icons remain empty in both the tray and menus. The preview uses the compose input
context and skips portal registration to avoid Qt Wayland input and duplicate
portal-registration warnings. The Wi-Fi picker uses a Qt Quick password field.
Icons use Papirus-Dark directly, including its standard inherited themes. There
is no added Adwaita icon fallback or custom Quickshell theme override.
Symbolic icons are tinted to the menu text color so dark source
artwork remains readable against the dark menu background.

## Hyprland workspaces and window icons

The left strip groups every normal workspace with an icon for each of its
windows. Kitty windows containing agents show one icon per agent pane, including
inactive tabs and splits; repeated agents keep separate icons and statuses. Empty
workspaces retain their numbered button. Numbered workspaces sort numerically;
named workspaces have a stable name order. Special workspaces are identified by
their names and omitted, without hiding normal named workspaces with negative IDs.
The number sits close to its window icons. Spacing stays the same when focus
changes, and workspace backgrounds stay neutral. A workspace visible on another
monitor has a subtle border. The focused window has a mauve underline; when the
focused workspace is empty, its number gets the same underline instead.

Click a workspace number to activate it, or an app icon to focus that exact
window. An agent icon selects its Kitty tab/pane before focusing the window.
Tab moves between buttons; Enter/Space activates the focused button.
Each button has an independent hover/focus highlight and a compact one-line
tooltip. Window tooltips show the app name and title to distinguish duplicates.
Unknown applications and unavailable artwork use a neutral window symbol and
remain clickable. The strip scrolls horizontally when space runs out, and
keyboard focus reveals clipped buttons. The status row keeps its space on the
right; the unused center remains click-through through a union of input regions.

`WorkspaceState.qml` shares the stock native Hyprland models and desktop-entry
catalog across monitor views. `ScriptModel` preserves delegates by native object
identity, and windows keep a stable address order when focus changes. Membership
uses workspace IDs from the initial IPC snapshot and move events. The native
workspace pointer resolves by name, which can group windows incorrectly when
AGS assigns the same name to several numbered workspaces. Workspace selection
also uses IDs from monitor snapshots and workspace events. Wayland app IDs,
exact desktop IDs, and unambiguous
`StartupWMClass` matches resolve app icons. Desktop catalog notifications clear
our icon cache, including when previously missing applications are installed.
When a single registered tray item matches an app ID, desktop-entry ID, or
startup class, its live icon source takes priority. This includes app-provided
pixmaps and icon updates, without app-specific assets or overrides. Missing or
ambiguous tray matches fall back to the desktop icon.
Desktop artwork prefers the configured icon theme using its explicit icon name,
desktop-entry ID, and app IDs before falling back to a bundled image path. This
also covers launchers with absolute `Icon=` paths, such as Zed, without an
app-specific rule. Icon identifiers retain their case.
Explicit user overrides in `WorkspaceState.qml` take precedence: `codex` and
`book-codex-*` app IDs use the bundled Codex SVG artwork also used by AGS.
Kitty uses WhiteSur's terminal artwork, including the terminal fallback. Foliate
uses Phosphor's open-book duotone icon in mauve, selected from
[`previews/foliate-icons.html`](previews/foliate-icons.html). Bundled artwork retains
its upstream license and attribution in `assets/whitesur/` and `assets/phosphor/`.
For Kitty windows, the foreground app in the active tab/pane supplies the icon.
Installed desktop IDs, startup classes, and unambiguous `Exec` executable names
resolve the artwork first. Codex and Claude use bundled overrides when their
foreground executables have no usable app icon. Other unknown apps and shell
prompts fall back to Kitty; failed image loads also retain that fallback.

`TerminalState.qml` owns one shared `terminal_tracker.py` worker for all monitors.
It attaches `kitty/terminal-watcher.py` to each Kitty instance over its existing
abstract remote-control socket. The small no-UI attachment kitten adds callbacks
to existing panes, so current terminals do not need restarting. The watcher is
also configured in `kitty.conf` for new terminals. Attachment and updates use no
`kitty @` subprocesses or new Quickshell native patches. The attachment adapter
uses Kitty's watcher objects; validate it after Kitty upgrades.

Kitty pushes inventory changes and normalized agent-state transitions over one
private Unix datagram socket. Tab/pane switches, command start/stop, closes and
meaningful title changes refresh inventory in-process after a short coalescing
delay. Shell integration is enabled in the supplied Kitty config. Spinner and
blinking permission frames do not rescan processes or publish repeated states.
Healthy watched instances have no periodic inventory or `/proc` polling. Only an
instance that rejects watcher attachment after three attempts falls back to a
five-second snapshot; a valid watcher snapshot ends that fallback.

Claude panes also show compact counts of background agents and of other
background tasks (shells, monitors, MCP tasks). They come from the same program
status records as the session state, described below, so there is no timer,
screen reading, subprocess or transcript access. Record titles and messages stay
inside Kitty; only a state and two counts cross the existing socket, and
unchanged reports produce no messages. Agents are told apart by the type letter
that starts Claude Code's task ids (agent, remote agent, teammate, workflow);
any other id counts as a task. Claude lists a subagent only while it runs in the
background. A pane that has not reported hides the badges rather than reporting
zero. Nonzero counts use small icons beside the session label, with the
breakdown on hover.

Each agent pane has its own app icon and static 18×2px overline: green for idle,
blue for running, and amber for needs action. Unknown states have no overline.
The focused agent pane also has an 18px underline. Hover identifies its tab,
pane and state. Pane IDs keep buttons stable through status updates, including
multiple instances of the same agent. Windows without agents keep the existing
single app icon, following the active terminal program, and have no overline.
This reuses the shared event stream without adding polling or helper processes.
Agent activation uses the same worker's Kitty socket, validates current pane
ownership and process identity, then focuses the Hyprland window after success.

Agent icons include a muted label, capped at 121 pixels and elided at the end, with the full
name and project on hover. Codex uses its conversation name from the default
`activity`, `thread-name`, `project-name` terminal title. Claude Code uses its
session title after stripping activity markers, excluding generic startup
titles such as `Claude Code`. Until an agent has a name,
and for other agents, the default is the nearest Git/worktree root name or
the launch directory's name outside Git. Right-click an agent icon (or use
Menu/Shift+F10 while focused) to rename it. Enter saves; Escape or an outside click
closes the editor. **Use automatic name** restores its automatic label. A failed
save keeps the editor open and preserves the existing label.

Manual labels and project defaults freeze for the running agent process. Codex
and Claude Code automatically adopt their session names when available, and
follow actual name changes. Status frames, tab reordering, working-directory changes
and bar reloads do not rename labels. Duplicate names
receive stable suffixes, such as `shell` and `shell·2`. Each pane stores its small
label record in Kitty's `quickshell_agent_label` user variable; no agent session
database or transcript is read. A new agent process in that pane gets a fresh
project label. Labels survive Quickshell reloads for that pane; opening a new
terminal or resuming in another pane does not transfer an alias automatically.
Automatic conversation names are currently supported for Codex and Claude Code.
Other agents use project defaults or manual task aliases.

An unlabeled agent sends its directory to the existing local worker, which
finds the project root without running Git. After saving its label, snapshots
carry only the project name and alias. Label creation/renaming uses one targeted
Kitty request; ongoing state updates do not discover projects or rewrite labels.

Claude Code, Codex and Antigravity report their own state through the Program
Status Protocol (OSC 7501; Kitty 0.50+, Claude Code 2.1.295+, checked with Codex
0.170 and Antigravity 1.5). Kitty keeps the records per pane, and the
watcher's `on_program_status_change` callback pushes each change. The record
without an id is the session: working is running, blocked is needs action, and
idle, done, error or no record is idle. A blocked background record also needs
action. Once an agent process has reported, its reports outrank hooks and
titles; Kitty drops a finished turn's record when it is seen, so no record then
means idle. The watcher keeps that memory through its own updates. An approval
prompt, an Esc interrupt and a finished turn were checked for each agent.

Claude reports the session as working while it waits on background work
that will wake it, so the overline stays blue until then; long-running servers do
not count. This covers what hooks cannot see: Esc interrupts, `/compact` and idle
compaction have no Stop event. Kitty answers the protocol query, so Claude leaves
the state glyph out of its title there and the title can no longer settle a hook.

Until a Codex pane reports, its state comes from its terminal activity title.
Shared app-server/exec-server processes are excluded.

Kimi uses `agent-hook` and `agent_events.py`:
small state-only hooks write atomic, private runtime files only on state changes.
One inotify watch reads changed files; publishing never rereads every agent file.
Compaction counts as running and then returns to the state it interrupted,
explicit user questions/permissions need action, and stop/interruption is idle.
Claude's tracked settings no longer register these hooks, so a Claude pane that
cannot report (an older release, tmux, or `CLAUDE_CODE_DISABLE_TERMINAL_TITLE`)
shows no state. `git revert claude-hooks-removed` restores them as that
fallback; the tracker still reads Claude's hook files, and where its title keeps
the glyph a later idle title settles a stale running hook after an Esc
interrupt. A Kitty process start token prevents PID reuse from
adopting another instance's hook state. Ambiguous OS-window mappings keep the
Kitty icon and no agent marker instead of borrowing another window's agents.

Antigravity CLI (`agy` or `antigravity`) uses its installed app icon and the same
project labels, rename controls and status colors. Print mode and
remote-control/microphone helpers do not create agent icons. Its own report also
shows the folder trust prompt as needs action. A custom title command remains
the fallback for a pane that has not reported: it maps
`idle` to green, `initializing`/`thinking`/`working`/`tool_use` to blue, and
`tool_confirmation_pending` to amber. Merge this into
`~/.gemini/antigravity-cli/settings.json`, preserving other settings:

```json
{
  "title": {
    "type": "command",
    "command": "python3 \"$HOME/dotfiles/quickshell/antigravity-title\"",
    "enabled": true
  }
}
```

Start a new Antigravity session after changing its settings. The formatter runs
on Antigravity's title updates, consumes only state and the directory basename,
and writes no files. Kitty forwards normalized state changes through the existing
watcher; there is no added polling, daemon or Quickshell patch. Unknown payloads
produce no status overline. See Antigravity's
[title command](https://antigravity.google/docs/cli/title/) and
[state payload](https://antigravity.google/docs/cli/statusline/).

App basenames, agent names, pane/tab IDs, normalized states, project names and
labels and supported session names reach QML; arguments, environment, full paths, prompts and transcripts do
not. Runtime hook files
contain only identity/state metadata, live under `$XDG_RUNTIME_DIR/quickshell-agents`
with mode 0600, and are removed on session end. No AGS cache is read.
`codex/hooks.json` is empty and Claude's tracked settings have no hooks; Kimi's
local config uses only the Quickshell state hook. Former AGS/Herdr hook scripts are removed, with no
compatibility forwarding. Existing clients may need restarting to forget cached
hook commands.

References: [Kitty watcher callbacks](https://sw.kovidgoyal.net/kitty/launch/#watching-launched-windows),
[custom kittens](https://sw.kovidgoyal.net/kitty/kittens/custom/),
[Kitty program status](https://sw.kovidgoyal.net/kitty/misc-protocol/#reporting-the-status-of-a-program),
[Claude session status](https://code.claude.com/docs/en/terminal-config#see-session-status-in-your-terminal), and
[Claude hook events](https://code.claude.com/docs/en/hooks).

The open-window event supplies class metadata before the first full IPC snapshot.
Since that event contains only a workspace name, a single-shot 40 ms timer
coalesces open bursts into one client snapshot to obtain workspace IDs. Initial
load and monitor/configuration changes also refresh metadata once.
Hyprland membership uses no repeating timers, `hyprctl` polling, per-window
processes, or new Quickshell core patches. AGS supplies visual references and
Codex/Claude artwork only. Expanded agent pills, transcript/session inspection,
tool counts and workspace renaming are out of scope.

Workspace activation uses the native Hyprland dispatcher with numeric IDs for
numbered workspaces and explicit names for named workspaces, with Lua-mode
support. Window activation uses an exact, validated address.
The Wayland activation method silently returns if Qt has no last input device;
the dispatcher also works before pointer input and for windows on other workspaces.
An empty focus event explicitly clears our window highlight rather than relying
on the native active-toplevel pointer retaining the previous window.

The inspected native event connection does not reconnect automatically after a
socket disconnect. Its last state can remain visible; QML reload alone does not
recreate the native connection. Stop the preview with
`quickshell --path ~/dotfiles/quickshell kill`, then start `./quickshell/run`
after it exits. Restart recovery is checked with private sockets. Automatic
reconnection remains a separate stock-runtime/upstream review.

The initial read-only probe verified Lua mode, workspace membership, and Wayland
mapping against the installed Hyprland 0.56.2. Private request/event sockets and
an offscreen widget check duplicate windows, missing/changing app metadata and
artwork, focus clearing, exact-window mouse and keyboard activation, delegate
reuse, open/close/move/title events, named/special workspaces, workspace
creation/removal/rename, identical workspace names at startup and after moves,
ID-based workspace selection, terminal executable matching and icon fallbacks,
monitor changes, overflow, idle IPC traffic, and
restart recovery. Two disposable application windows verified real exact-window and
cross-workspace activation; the original desktop state was restored afterward.
Physical multi-monitor hotplug and laptop suspend/resume remain unverified.

Run the workspace checks with:

```sh
node --test quickshell/tests/workspace-logic.test.cjs
python3 quickshell/tests/terminal-tracker.test.py
python3 quickshell/tests/check-workspaces
# Real Kitty event check with synthetic agents, on the graphical session:
quickshell/tests/check-terminal-events
quickshell ipc --path ~/dotfiles/quickshell call terminals status
```

References: [native Hyprland service](https://quickshell.org/docs/v0.3.2/types/Quickshell.Hyprland/Hyprland/),
[stable script models](https://quickshell.org/docs/v0.3.2/types/Quickshell/ScriptModel/),
and [Hyprland dispatchers](https://wiki.hypr.land/Configuring/Basics/Dispatchers/).

## Local runtime

Upstream source: `~/github/quickshell`, fetched from
<https://github.com/quickshell-mirror/quickshell>.
The local runtime is built against the host Qt version and installed under
`~/.local`. Rebuild Quickshell after Qt upgrades: it uses private Qt APIs.

The current build enables PipeWire, notifications, networking, UPower, the tray, Wayland panels, Hyprland integration, and
Unix sockets. Other desktop services and the crash reporter are disabled for
this experiment. The build configuration is recorded in
`~/github/quickshell/build/CMakeCache.txt`.

```sh
cmake -S ~/github/quickshell -B ~/github/quickshell/build -G Ninja \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX="$HOME/.local" \
  -DCMAKE_PREFIX_PATH="$HOME/.local" -DINSTALL_QML_PREFIX=lib/qt6/qml \
  -DDISTRIBUTOR='Local tray prototype' -DCRASH_HANDLER=OFF -DSCREENCOPY=OFF \
  -DSERVICE_PIPEWIRE=ON -DSERVICE_MPRIS=OFF -DSERVICE_PAM=OFF \
  -DSERVICE_POLKIT=OFF -DSERVICE_GREETD=OFF -DSERVICE_UPOWER=ON \
  -DSERVICE_NOTIFICATIONS=ON -DBLUETOOTH=OFF -DNETWORK=ON -DX11=OFF \
  -DI3=OFF -DWAYLAND_SESSION_LOCK=OFF -DWAYLAND_TOPLEVEL_MANAGEMENT=ON
./quickshell/build-runtime
```

CLI11 headers and their CMake package were installed to `~/.local` from
`~/.cache/quickshell-deps/CLI11`; no system packages were replaced.

`build-runtime` applies `runtime.patch` to the upstream checkout before building.
The local patch supports symbolic icon tinting and empty missing icons;
it also caches missing menu images so moving
the pointer does not repeatedly load them. The shell opts in through the
`QS_SYMBOLIC_ICON_COLOR` and `QS_HIDE_MISSING_ICONS`
pragmas. It does not change
the appearance of other Quickshell configurations unless they opt in.
Clock and networking use stock Quickshell APIs; the former clock and
`NetworkStatus` source changes have been removed.
Native menu styling also uses stock Qt configuration; the stylesheet loader and
menu transparency changes have been removed.
Reapply the patch when building a fresh upstream checkout; the helper detects
conflicts and stops. Normal package updates do not update this custom binary.
The vault task `Review local Quickshell source patches` records the audit and
stock-runtime alternatives, due 2026-11-20.

## Validation

Checked the live Hyprland layer: AGS occupies y=0..68 and this preview starts at
y=68 with a 44-pixel row. A temporary D-Bus tray application exercised primary
and secondary activation, both scroll axes, menu-only activation, passive and
attention states, literal tooltip text, keyboard activation, nested menu actions,
and menu layout updates while a submenu was open.
The styled menus were also checked with live checkbox and radio indicators,
a disabled action, nested submenu selection, and a layout update while open.
Deliberately missing menu icons and both missing-name and empty-pixmap tray
icons rendered without a checkerboard. The runtime patch was checked against
the pristine upstream revision.

Calendar navigation, Today, keyboard input, and outside-click dismissal were
checked in the running preview. A real midnight rollover updated the clock
and today's date. The clock check now exercises the production QML adapter and
resume parser with the stock native clock on an isolated session bus. It freezes
a timestamp, feeds a simulated logind resume event, and checks immediate catch-up,
minute precision, repeated refresh, and formatted output. `check-clock --minute`
also waits for a real native minute rollover. An actual laptop suspend/resume has
not been performed.

The battery and its one-line tooltip were inspected in the running panel against
the laptop's live UPower data. Battery state checks cover unknown/absent data,
the low/critical boundaries, charging pauses, estimates, and rate-sign handling.
An isolated mock UPower service checks native D-Bus changes and the rendered
widget's colors, markers, visibility, and fixed width without changing hardware
state. Physical charger transitions and battery behavior after actual suspend
have not been exercised.

The network icon and compact tooltip were inspected in the restarted bar against
live NetworkManager data after rebuilding without the networking patch.
Presentation checks cover signal levels, unknown data, explicit hotspot tags,
disabled radios, transitions, and checked versus unchecked connectivity.
A QML fixture exercises the production adapter with reactive stock-shaped
device/network/profile models: signal updates while the picker is closed,
hotspot tag updates, captive portals, reconnects, Ethernet selection, radio
blocks and a missing backend. It does not change real connections. Actual
network reconnects, a connection to the tagged hotspot, and laptop resume remain
unverified; the adapter relies on the stock service for refreshing native state.
The picker was opened and closed in the live panel, and its helper exited on
close. Mock checks cover access-point grouping and live ordering, compatible
saved profiles, profile validation, password retries, and asynchronous radio
commands without changing the current connection. A QML/stdio fixture checks
masked entry, password clearing, retry, and activation without a password for
saved profiles. Actual connection changes and radio toggles remain unverified.

The volume icon, compact tooltip, readable output names, slider, and popup close
button were inspected in the running bar. The real default output and every
output's volume/mute settings were unchanged after the checks. A separate private
PipeWire server with null sinks exercises actual native updates and slider
writes, channel balance through zero, mute preservation, amplification limits,
preferred/default output changes, stale interaction rejection, disappearing
outputs, and server restart/reconnection. It loads no hardware devices and does
not alter the host's audio. Hardware output switching, existing stream migration,
and laptop resume remain unverified. Actual mouse checks against private null
sinks cover speaker mute/unmute, −/+ steps, separate button hover, and right-click
opening the popup without changing audio. The native check sends mouse and wheel
events to an offscreen window, so it does not move the desktop pointer. It requires
PipeWire tools, the QtTest QML module, and the locally built Quickshell with PipeWire enabled.

Run the focused checks with:

```sh
node --test quickshell/tests/volume-logic.test.cjs
python3 quickshell/tests/check-volume
node --test quickshell/tests/battery-logic.test.cjs
node --test quickshell/tests/network-logic.test.cjs
./quickshell/tests/check-network
python3 quickshell/tests/network-picker.test.py
python3 quickshell/tests/check-network-picker-ui
TZ=Europe/Berlin node --test quickshell/tests/calendar-math.test.cjs
TZ=America/New_York node --test quickshell/tests/calendar-math.test.cjs
TZ=UTC node --test quickshell/tests/calendar-math.test.cjs
./quickshell/tests/check-clock
./quickshell/tests/check-clock --minute
```

The local runtime suppresses Quickshell's checkerboard fallback when an
application supplies no usable icon. Tray entries retain their hit target and
tooltip; menu rows retain their text and action, with an empty icon area.

Qt 6's `qmllint` exits successfully. It reports upstream type-metadata warnings
for the dynamically registered `PanelWindow`, menu handle inheritance, and edge
flag combinations; these paths were checked in the running preview.

API reference: <https://quickshell.org/docs/v0.3.2/types/Quickshell.Services.SystemTray/SystemTrayItem/>.
Clock API: <https://quickshell.org/docs/v0.3.2/types/Quickshell/SystemClock/>.
