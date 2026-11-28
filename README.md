<p align="center">
  <img src="assets/icon.png" width="128" alt="Keyglance icon" />
</p>

<h1 align="center">Keyglance</h1>

<p align="center">
  A beautiful, floating cheat-sheet of your <b>current keyboard layout</b> — one hotkey away.<br/>
  Built for people learning Colemak, Dvorak, Workman, or any new layout.
</p>

<p align="center">
  <img src="media/glass.png" alt="Keyglance showing Colemak with the Glass theme" />
</p>

## Why

The built-in macOS Keyboard Viewer is functional but clunky. Keyglance is a Raycast command you bind to a hotkey:
press it, glance at the layout, keep typing. It floats above every window (even full-screen apps), never steals
focus, and fades away on its own.

## Typing pad

The overlay includes a typing pad: start typing and every key lights up on the layout as you press it (in its finger
colour), with live WPM. If you don't type, it fades like a normal glance. Once you start, it stays open until
<kbd>Esc</kbd> or the hotkey. <kbd>⌘K</kbd> clears.

Flip the **Typing** switch in the overlay's header to show or hide the pad on the fly. With the pad off, the overlay
is glance-only and never takes keyboard focus. The switch remembers its position between launches; changing the **Typing Pad** extension setting resets it to that setting.

<p align="center">
  <img src="media/practice.png" alt="Practice Typing mode with keys lighting up" />
</p>

## Features

- **Reads your real layout from macOS.** Any input source works — Colemak, Dvorak, Workman, AZERTY, QWERTZ, custom
  `.keylayout` files — no hard-coded maps. Switch input source while it's open and it updates instantly.
- **Live modifier layers.** Hold <kbd>⇧</kbd> or <kbd>⌥</kbd> and every key morphs to show that layer. Or show
  them permanently in the key corners.
- **Learning aids**
  - **QWERTY ghost labels** — the old QWERTY letter sits faintly in the corner of every key that moved.
  - **Finger-zone colours** — each key is tinted by the finger that should press it.
  - **Home-row highlight** — home keys are outlined, with the tactile bumps marked.
- **Live key highlighting** in the typing pad — pressed keys glow and leave a short trail, so you can see where
  your fingers actually went. Uses only your own keystrokes in the pad (no Input Monitoring permission).
- **ANSI and ISO** keyboard shapes, auto-detected.
- **Five themes** — Glass (real frosted macOS blur), Midnight, Paper, Dusk and Matcha.
- **Dismiss your way** — fade after 2–30 s (hovering or holding a modifier pauses the countdown), or stay until you
  press the hotkey again.
- Position (center / top / bottom on the screen under your mouse), size, opacity and click-through options.

<table>
  <tr>
    <td><img src="media/glass-shift.png" alt="Shift layer" /><p align="center">Holding ⇧ — live Shift layer</p></td>
    <td><img src="media/midnight-corners.png" alt="Midnight theme with corner legends" /><p align="center">Midnight · Dvorak · corner legends</p></td>
  </tr>
  <tr>
    <td><img src="media/paper-iso.png" alt="Paper theme ISO" /><p align="center">Paper · ISO keyboard</p></td>
    <td><img src="media/dusk.png" alt="Dusk theme" /><p align="center">Dusk</p></td>
  </tr>
</table>

## Install (from source)

Requirements: macOS 13+, [Raycast](https://raycast.com), Node 20+, and the Swift toolchain (Xcode or Command Line
Tools: `xcode-select --install`).

```bash
git clone https://github.com/Tsk78/keyglance.git
cd keyglance
npm install
npm run dev
```

`npm run dev` compiles the native overlay helper and imports the extension into Raycast. You can stop the dev server
afterwards; the extension stays installed.

### Bind a hotkey

Raycast → Settings → Extensions → **Keyglance** → **Show Keyboard Layout** → *Record Hotkey* (for example
<kbd>⌥</kbd><kbd>⌘</kbd><kbd>K</kbd>). Press it to show the overlay, press it again (or <kbd>Esc</kbd>) to hide it.

## Settings

| Setting | Options | Default |
| --- | --- | --- |
| Dismiss | Fade after delay · Stay until toggled | Fade |
| Fade delay | 2 / 3 / 5 / 8 / 15 / 30 s | 5 s |
| Theme | Glass · Midnight · Paper · Dusk · Matcha | Glass |
| Position | Center · Bottom · Top | Center |
| Size | Small · Medium · Large | Medium |
| Opacity | 100 / 90 / 80 / 65 % | 100 % |
| Modifier layers | Live while held · Key corners · Off | Live |
| Keyboard shape | Auto · ANSI · ISO | Auto |
| QWERTY ghost labels / Finger colours / Home row | on/off | on |
| Typing pad | on/off (off = glance-only, never takes focus) | on |
| Keep ready | 1 hour · 10 min · Always · Off | 1 hour |
| Click-through | on/off (glance-only mode; off = click overlay to dismiss) | on |

## How it works

```
Raycast hotkey ──▶ show-layout.ts (no-view command)
                       │  spawns / SIGTERMs (toggle)
                       ▼
              keyglance-overlay (Swift, AppKit + SwiftUI)
                 • TISCopyCurrentKeyboardLayoutInputSource + UCKeyTranslate → labels per layer
                 • NSPanel: borderless, non-activating, all Spaces, behind-window blur
                 • polls NSEvent.modifierFlags for live layers (no permissions needed)
```

### Performance

| | Before | Now |
| --- | --- | --- |
| Press → fully visible (helper already loaded) | ~300 ms (new process every time) | **~95 ms** (mostly the 110 ms fade) |
| Press → fully visible (cold start) | ~290–325 ms | ~215 ms glance · ~300 ms with typing pad |
| CPU while hidden | — (process quit) | 0% (no timers run while hidden) |

After hiding, the helper stays loaded for the **Keep Ready** period (default 1 hour, ~70–110 MB) and the Raycast
command wakes it with a signal instead of launching a new process. Set Keep Ready to *Off* to quit on every hide.
Run any build with `KEYGLANCE_TRACE=1` to print a startup timing breakdown.

The helper also has a few developer flags:

```bash
swift/.build/release/keyglance-overlay --list-layouts
swift/.build/release/keyglance-overlay --config '{"theme":"paper","layoutId":"com.apple.keylayout.Dvorak"}' --snapshot out.png
npm run screenshots   # regenerate everything in media/ and the icon
```

## Roadmap

- [x] Typing pad with live key highlighting and WPM
- [ ] Practice drills: target words/sentences with per-key accuracy
- [ ] Live key highlight in the glance overlay while typing in other apps (opt-in, needs Input Monitoring)
- [ ] Auto-show briefly when the input source changes
- [ ] "Compare Layouts" command to preview any installed layout
- [ ] JIS layout drawing
- [ ] Raycast Store submission

## License

MIT
