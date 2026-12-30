# Local test and release checklist

## Local installation (before GitHub publication)
On an Omarchy machine, clone the development branch into a fresh directory, or extract the draft archive:

```bash
git clone --branch development https://github.com/Onimann88/omarchy-window-scroll-buttons.git
cd omarchy-window-scroll-buttons
```

From the project directory:

```bash
omarchy plugin validate .
```

If validation reports an error, stop. The following creates a separate local plugin folder, without overwriting the working original.

```bash
target="$HOME/.config/omarchy/plugins/io.github.onimann88.window-scroll-buttons"
if [ -e "$target" ]; then
  echo "Target already exists; stop and inspect it first."
else
  mkdir -p "$target" &&
  cp manifest.json Service.qml WindowOverview.qml WindowPreviewCache.qml LICENSE README.md "$target/" &&
  omarchy restart shell &&
  omarchy plugin disable axel.window-close-buttons &&
  omarchy plugin enable io.github.onimann88.window-scroll-buttons &&
  omarchy restart shell
fi
```

If activation fails, disable the new plugin, enable the original, and restart the shell. Skip the original-disable command when testing on a system where the original is not installed. A local hand-made folder must be removed through Omarchy before installing the Git-managed version with the same ID.

```bash
omarchy plugin disable io.github.onimann88.window-scroll-buttons
omarchy plugin enable axel.window-close-buttons
omarchy restart shell
```

Your existing personal Groupbar configuration is left unchanged.

## Smoke-test checklist

- [ ] Both controls appear only when hovering near the right edge, below the top-right corner, with matching theme colors. The two circle centers align with the window's right edge unless clamped at the monitor edge. The close circle is above the size circle; the hover region starts 64 logical pixels below the top edge by default. In Dolphin, the hamburger menu and original title-bar controls must remain clickable. Test maximized, fullscreen, floating, small/partly offscreen windows and different display scales. Try `buttonOffset` 40 and 100. Verify clicking outside either circle does not trigger actions.
- [ ] Square is centered; clicking the square does not close the window.
- [ ] Two tiled windows: expand the active window; moving the mouse across a visible neighboring sliver or its corner controls must not change focus or scroll. Click the neighbor once to focus it without activating its content, then switch back.
- [ ] Three columns, both outer columns expanded, middle normal: click the middle from either outer column. Both outer columns must remain visible and the middle must stay at its normal width. Restore an expanded middle column and verify the same behavior.
- [ ] Three or more normal-width columns: click either of two fully visible small windows repeatedly; no movement or individual centering. Click a partially visible next window and confirm native fit moves it into view. Test a mixed pair of small windows next to a wide window.
- [ ] Test `clickToFocus: false` after a Hyprland reload and shell restart; verify that native mouse focus preferences remain unchanged.
- [ ] Four or more horizontal columns: with the third column at normal width, open a fourth window. Focus the third from either side; no forced centering or pixel moves for a fitting small pair, even if an outer neighbor is hidden. Repeat with five columns and with a wide neighbor; use the grip to reach hidden windows. Confirm the first/last column placement and widths do not change unexpectedly.
- [ ] Drag grip (bottom right, inset by one drag step): verify the grip is invisible at rest, appears on hover, stays visible during a drag and hides after leaving. Check that the top bar, window close buttons and bottom dock remain usable; confirm at least one rightward step is possible even from the grip's right edge. Then, on a horizontal scrolling workspace with at least two tiled windows, hold the left button and drag left/right across several thresholds, including outside the grip. Confirm dragging left focuses the window to the left and dragging right focuses the one to the right. Confirm sequential focus, reverse direction, no wrap at ends, no cursor warp, no extra steps after release, and no movement on a click or stationary hold. Test a rapid drag/release, cancellation and another workspace; normal application text selection and file dragging must remain unchanged. Hide the grip with dragToScroll: false and test fullscreen and non-scrolling layouts.
- [ ] Right-click the grip with five or more windows (including offscreen windows and floating windows). Verify the overview contains every mapped window on the current workspace, displays available still previews in closed aspect-ratio frames (no redundant captions), keeps title fallbacks for unavailable captures, centers incomplete rows, and leaves original column widths unchanged. Click × on a preview without focusing another card, keep the overview open, and verify only that window closes and the remaining cards reflow. Confirm a refused or delayed close does not remove a card prematurely. Close the last window to dismiss the overview. Right-click again or click the background to cancel without switching. Left-click an offscreen preview to focus it, reopen, test a stale/closed window, and verify normal scrolling and hover behavior afterward. No captured files should appear on disk. Disable overviewEnabled and confirm the usual left-button drag remains available.
- [ ] RAM preview cache: with seven windows, allow each to be visible for at least one second, then scroll to the opposite end and open the overview. Previously visible offscreen windows should show cached stills, not just titles. Scroll back, change an app, wait for refresh and repeat. Check close removes the cached entry, restart clears RAM, previewCacheEnabled false disables background capture, and no files/pointer interference occur. Test rapid scrolling, failed capture, and slow windows; title fallback is acceptable if no frame was ever captured.
- [ ] Toggle back to 49% normal column width.
- [ ] Restore the rightmost expanded column: its right edge should remain at the same normal screen margin, revealing more of its left neighbor while the restored window retains focus. Repeat with two and three columns, and ensure the pointer does not warp. Test restoring the first and middle columns as before.
- [ ] Three horizontal columns: expand each; verify the first aligns left at 95%, the middle is centered at 90%, and the last aligns right at 95%. Switch between them using mouse and keyboard; allow for normal gaps. Confirm outer margins match the standard workspace border and the focused window does not change when re-aligning.
- [ ] Close the middle/outer window and switch focus; an already-expanded column adjusts to its new position. Open another window and check that normal-width columns are not resized on focus.
- [ ] Try `focusMode` values `fit`, `center`, and `adaptive` and `configureMouseFocus: false`. Verify stacked/vertical columns do not unexpectedly steal focus; check multiple monitors.
- [ ] Closing a specific window never closes a different one.
- [ ] Fullscreen and floating windows continue to behave as documented.
- [ ] Small windows, multiple monitors and display scaling do not show unwanted offscreen corner controls.
- [ ] Disable plugin, restart shell, restore original plugin.
- [ ] Optional JSON preferences: try 0.90 / 0.50, invalid JSON, and no preference file.
- [ ] Check the shell log for errors after every test.
- [ ] Run native `omarchy plugin validate .` and `qmllint -I "$OMARCHY_PATH/shell" Service.qml` if the installation supplies qmllint and the import path.

## Automated preview-cache logic test

Run `node tests/preview-cache.test.js` from the checkout. This checks extracted QML JavaScript against simulated window and capture state, including cache retention, eviction, address reuse, late callbacks, timeout recovery and preview tile geometry. It does not replace a real Quickshell/Hyprland capture test.

Run `node tests/button-stack.test.js` to check the revised geometry with simulated window/screen sizes and offsets. These tests do not replace the live Dolphin hover test.

## Release steps (not performed yet)

1. Run the above on both tested machines; record Omarchy, Hyprland, and Quickshell versions.
2. Replace the illustrative preview.png with a sanitized real screenshot if available. Do not include private browser tabs, files, account data, or other identifying information.
3. The GitHub fork has been created at https://github.com/Onimann88/omarchy-window-scroll-buttons. Preserve the original history and LICENSE.
4. Review the development branch changes, run the tests and merge into main only after approval.
5. Test installation from the public repo and tag a release only after successful live verification.
6. Optionally submit the public GitHub repository to https://plugins.omarchy.org/publish.html for marketplace review.

The original plugin was fetched as version 1.0.4. This candidate keeps its MIT license unchanged. The packaged version is not yet a verified release.
