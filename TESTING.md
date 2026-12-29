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
  cp manifest.json Service.qml LICENSE README.md "$target/" &&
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

- [ ] Both controls appear only on hover, with matching theme colors.
- [ ] Square is centered; clicking the square does not close the window.
- [ ] Two tiled windows: expand the active window; moving the mouse across a visible neighboring sliver or its corner controls must not change focus or scroll. Click the neighbor once to focus it without activating its content, then switch back.
- [ ] Three columns, both outer columns expanded, middle normal: click the middle from either outer column. Both outer columns must remain visible and the middle must stay at its normal width. Restore an expanded middle column and verify the same behavior.
- [ ] Four normal-width columns: start at the left edge, click back and forth between the first two without moving the tape. Click the visible third; the second and third should fit together with a hint of the fourth, if space permits. Click back and forth within that pair; no individual centering. Repeat with the first two small and third expanded: the third still expands into view, and returning to either small window restores their pair.
- [ ] Test `clickToFocus: false` after a Hyprland reload and shell restart; verify that native mouse focus preferences remain unchanged.
- [ ] Four or more horizontal columns: with the third column at normal width, open a fourth window. Focus the third from either side; preserve a visible pair of small columns and show useful hints of the existing outer neighbors when space permits, including five or more columns and both drag directions. When both neighbors are wide, retain centered placement with both visible. Repeat with five columns and with a wide neighbor. Confirm the first/last column placement and widths do not change unexpectedly.
- [ ] Drag grip (top center, below the bar): on a horizontal scrolling workspace with at least two tiled windows, hold the left button and drag left/right across several thresholds, including outside the grip. Confirm sequential focus, reverse direction, no wrap at ends, no cursor warp, no extra steps after release, and no movement on a click or stationary hold. Test a rapid drag/release, cancellation and another workspace; normal application text selection and file dragging must remain unchanged. Hide the grip with dragToScroll: false and test fullscreen and non-scrolling layouts.
- [ ] Open a fifth/sixth window and repeatedly click and drag in both directions. After each action leave the pointer stationary over an app (not the grip) for several seconds; focus must remain stable. Close a window without changing focus and check the new neighbor arrangement. The grip must leave the bottom dock and top-bar controls accessible.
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

## Release steps (not performed yet)

1. Run the above on both tested machines; record Omarchy, Hyprland, and Quickshell versions.
2. Replace the illustrative preview.png with a sanitized real screenshot if available. Do not include private browser tabs, files, account data, or other identifying information.
3. The GitHub fork has been created at https://github.com/Onimann88/omarchy-window-scroll-buttons. Preserve the original history and LICENSE.
4. Review the development branch changes, run the tests and merge into main only after approval.
5. Test installation from the public repo and tag a release only after successful live verification.
6. Optionally submit the public GitHub repository to https://plugins.omarchy.org/publish.html for marketplace review.

The original plugin was fetched as version 1.0.4. This candidate keeps its MIT license unchanged. The packaged version is not yet a verified release.
