# web/ — GoGoBetter preview (translation of the SwiftUI UI)

Not a mockup: this is a structural translation of the SwiftUI view tree, so what you see here is
what the iOS app renders. Colours, radii, spacing, font sizes and durations all come from
`../design/tokens.json` through the generated `tokens.css` — the same file that generates
`Tokens.swift`.

## Run

```powershell
powershell -ExecutionPolicy Bypass -File web\serve.ps1
# http://localhost:5173
```

`serve.ps1` uses the portable Python already present in `_work/py`, else `py`/`python`, else tells you
to open `index.html` directly.

## What is mirrored 1:1

| SwiftUI | Preview |
|---|---|
| `HomeView` (`topBar`, `hero`, `GradientDivider`, `metrics`) | `#tab-home` with `.topbar`, `.hero`, `.divider`, `.metrics` |
| `LockControl` (blue locked / grey unlocked, pulse, busy state) | `.lock.is-locked`, `.lock:not(.is-locked)`, `.lock.is-busy` |
| `NamePill`, `BluetoothBadge`, `BatteryBadge`, `RangeLabel` | `.name-pill`, `.bt`, `.battery`, `.range` |
| `MetricCard` ×4 (ride time, odometer, gear, headlight) | `.metric` cards, `.is-on` for headlight |
| `SettingsView` rows + `GlassSegmented` | `.card`, `.row`, `.switch`, `.segmented` |
| `PairScooterView` (scan list, demo option) | `#pair-scrim` sheet + `.pair-device` rows |
| `SettingsView` "Read values from scooter" + toast | `#sync-row`, `.toast` |
| Speed limit row (disabled + notice) | `.row.is-disabled`, `.notice`, `.flag` |
| `GlassTabBar` (settings / home / profile) | `.tabbar`, `.tab`, `.avatar-tab` |
| `FaultsSheet`, `SignInView` | `#fault-scrim`, `#auth-scrim` sheets |
| `ScooterStore` state + actions | `state` object in `app.js` (same field names, optimistic updates) |

## Preview inspector

The panel on the right is **preview-only tooling** (it has no iOS counterpart). It lets you:

* toggle Bluetooth connected / disconnected,
* drag battery and range to check the green → yellow → red thresholds,
* inject a scooter alert (bell badge + sheet),
* reset everything,
* watch the live state object.

## Icons

Icons are Google's **Material Icons**, self-hosted in `fonts/` (356 KB TTF, no CDN dependency), and
used with ligatures:

```html
<span class="ms">home</span>          <!-- house glyph -->
<span class="ms lock-icon">lock</span>
<span class="ms small accent">label</span>
```

`fonts/material-icons.css` defines `@font-face` plus the `.ms` sizes (`.small`, `.big`, `.chevron`,
`.accent`, `.metric-icon`, `.lock-icon`). Sizes/colours come from the same tokens.

Two intentional design decisions: the **lock card shows only the lock glyph** (no LOCKED text) and
the **gear tile shows only the letter** (L/M/H, no gear icon).

## Checks

```powershell
# every DOM id referenced by app.js exists
# every CSS var resolves against the generated tokens
# (same commands used during development; see docs/04-REVERSING-NOTES.md)
```
