# Window Scroll Buttons

A mouse-first Omarchy shell plugin. Hover over the top-right corner of a window to reveal two small, theme-aware circular controls.

![Illustrated preview (not a screenshot)](preview.png)

- **□**: Expand a tiled window adaptively: 90% in the middle, 95% at either end of a horizontal scrolling tape; click again to return to the normal 49% column width.
- **×**: Close the selected window.
- Click the visible part of a neighboring window to bring it into view, without entering true fullscreen. Pointer movement alone does not switch windows by default.
- Adjacent small columns that fit together take priority: clicking either one preserves the pair, and selecting a partially visible next window brings its pair into view. If no pair fits, adaptive mode centers a narrow middle column with hidden or wide neighbors.
- **Drag to scroll:** hold the left mouse button on the small top-center grip and pull left/right to navigate successive columns. Release to stop. Normal app gestures remain unchanged.
- Floating windows use Hyprland's normal maximize/restore behavior.
- No separate package, native plugin, or root privileges required.

## Project status

**0.1.0 – development preview, not a stable release.** The original customization was reported working on two Omarchy systems by Onimann88 (Intel and AMD); the base packaged version has been tested on the HP Envy. Adaptive mode is a new development candidate and still needs live testing. Target environment: Omarchy 4.6.x and Hyprland 0.57.2. Other versions, monitor arrangements, and edge cases are not claimed as supported yet.

## Installation

Once the tested version has been merged into the default branch, review its source, then disable the original close-buttons plugin if installed and add this one:

```bash
omarchy plugin disable axel.window-close-buttons
omarchy plugin add https://github.com/Onimann88/omarchy-window-scroll-buttons.git --enable
```

Skip the first line if the original plugin is not installed. Do not enable both plugins simultaneously. Do not run the add command against the default branch until the development version has been merged; the default branch currently contains Axel's original plugin.

For the pre-release local test from the development branch, see [TESTING.md](TESTING.md).

## Preferences (optional)

Defaults work without any configuration. To customize them without modifying the Git checkout, create this optional user-owned file:

```bash
mkdir -p ~/.config/omarchy
cp -n config.example.json ~/.config/omarchy/window-scroll-buttons.json
```

Example:

```json
{
  "focusMode": "adaptive",
  "expandedWidth": 0.90,
  "normalWidth": 0.49,
  "configureMouseFocus": true,
  "clickToFocus": true,
  "dragToScroll": true,
  "dragStep": 90
}
```

| Key | Default | Description |
|---|---:|---|
| focusMode | adaptive | `adaptive`: center middle columns and align outer columns; `center`: center all; `fit`: preserve the original one-sided fitting behavior |
| expandedWidth | 0.90 (0.96 in fit mode) | Large column width, 0.60–0.98; adaptive outer width is halfway between this value and 1.0 |
| normalWidth | 0.49 | Restored column width, at least 0.10 and at least 0.05 below expandedWidth |
| configureMouseFocus | true | Apply runtime input and scrolling focus settings; allow adaptive re-alignment on focus changes |
| clickToFocus | true | Apply Hyprland click-to-focus at plugin startup and on width toggles (requires configureMouseFocus); the first click on an unfocused window changes focus without activating content |

| dragToScroll | true | Show the top-center navigation grip on a scrolling workspace with multiple tiled windows; requires clickToFocus and configureMouseFocus |
| dragStep | 90 | Logical pixels of horizontal drag per column, 40–240 |

Restart the shell after editing: `omarchy restart shell`. Invalid or missing settings fall back to defaults. Preferences are read-only to the plugin.

### Optional: hide Hyprland group bars

The plugin does not change your personal configuration on disk. If you also want to hide group titlebars, optionally add the following to your own `~/.config/hypr/looknfeel.lua`:

```lua
hl.config({
  group = {
    groupbar = {
      enabled = false,
    },
  },
})
```

Then run `hyprctl reload`. This hides real group tabs too; grouping itself is not disabled. To keep multi-window group tabs, try `disable_when_only = true` instead. Neither change is required to use this plugin.

## Behavior and limitations

- The first expand on a non-scrolling tiled workspace changes that workspace to the scrolling layout; the normal-width button stays in scrolling mode. Other workspaces are not switched.
- The normal-width action is a fixed configurable fraction, not restoration of the previous arbitrary window geometry. In adaptive mode, restoring the rightmost horizontal column keeps its previous right edge when it was near the monitor's right edge; the preceding column becomes more visible. This requires the native fit policy and a single window in that column.
- Adaptive mode uses the native scrolling column index and width. On Hyprland 0.57.2, it uses the native fit focus policy, explicitly centers the current column, and offsets only the trailing column by half of the remaining viewport. The native fit policy clamps the leading edge and also avoids centering normal-width windows. Wide columns matching the configured expanded or adaptive edge width re-align on focus changes; ordinary columns are not resized. On horizontal layouts, two single-window small columns whose widths sum to at most 100% and whose actual geometry fits the viewport are preferred over individual centering. The pair with the most visible adjacent partner is retained; when necessary the tape shifts while preserving focus and width. When space permits, hints of both existing outer neighbors are maintained; at the first and last pair only the available side is shown (target up to 2% of usable width per side). The adaptive request is serialized and repeated focus events on the same window are ignored until the topology changes. If no pair fits, the earlier centering rule for a narrow middle column with a wide or insufficiently visible neighbor still applies. Vertical and stacked columns fall back to centering rather than changing focus. With configureMouseFocus disabled, it does not change the native focus policy or apply the trailing-edge offset. The edge offset is approximate when monitor reservations or gaps differ; actual visible edge space depends on screen geometry, gaps, layout, and neighboring columns. With only one column, Hyprland may use the full screen width.
- The optional mouse-focus behavior sets runtime scrolling options and, by default, global `input.follow_mouse=0` / `input.swallow_focus_click=true`. This affects all workspaces until a Hyprland config reload; no personal config files are written. To opt out, set `clickToFocus` to false and reload Hyprland before restarting the shell. The corner controls themselves no longer focus windows on hover. A workspace rule is set at runtime and may be reset by a reload.
- Drag navigation is stepwise, not inertial. The grip is a fixed, non-reserving layer surface below the top bar, leaving the bottom dock unobstructed. Pull left to focus the next column to the right, and right to focus the one on the left. No wrapping at either end; a click without dragging does nothing. Release discards pending steps; a dispatched step can finish its normal animation. Horizontal columns only; no global mouse bindings or additional packages.
- The width control acts on a scrolling column, so windows sharing a column may change width together.
- Floating or special-workspace windows use standard maximize/restore instead.
- Plugins run with the privileges of your user account. Review code before enabling any third-party plugin.

## Uninstall

```bash
omarchy plugin remove io.github.onimann88.window-scroll-buttons
```

If you want the old plugin back, enable it separately if still installed:

```bash
omarchy plugin enable axel.window-close-buttons
omarchy restart shell
```

Use Omarchy's workspace layout switch to return to Dwindle if desired. Reload Hyprland to reset runtime settings. Optional user-owned preferences or groupbar overrides need to be removed manually if you no longer want them.

## Credits and license

This independent project builds on [Window Close Buttons](https://github.com/axelfontaine/omarchy-window-close-buttons) by **Axel Fontaine**. The original theme-aware corner overlay and close behavior remain central to this implementation.

Scrolling expansion, width controls and documentation are maintained by **Onimann88**. Developed with AI assistance, guided and tested locally by Onimann88.

MIT — see [LICENSE](LICENSE). The original copyright and permission notice are preserved verbatim. This is an unofficial community project, not affiliated with or endorsed by Omarchy or Axel Fontaine.
