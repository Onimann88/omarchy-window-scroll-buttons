// Window Scroll Buttons — derived from Axel Fontaine's Window Close Buttons (MIT).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons

Item {
  id: service

  // Injected by omarchy-shell (the first-party service loader).
  property var shell: null

  // Personal preferences are read only; missing/invalid values use defaults.
  property real expandedWidth: 0.96
  property real normalWidth: 0.49
  property bool configureMouseFocus: true

  function readPreferences(raw) {
    var config = {}
    try {
      config = JSON.parse(raw || "{}")
      if (!config || typeof config !== "object" || Array.isArray(config)) config = {}
    } catch (e) {
      console.warn("Window Scroll Buttons: invalid preferences; using defaults")
    }
    var large = config.expandedWidth
    var small = config.normalWidth
    service.expandedWidth = typeof large === "number" && isFinite(large)
      && large >= 0.6 && large <= 0.98 ? large : 0.96
    service.normalWidth = typeof small === "number" && isFinite(small)
      && small >= 0.1 && small < service.expandedWidth - 0.05 ? small : 0.49
    service.configureMouseFocus = config.configureMouseFocus !== false
  }

  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/window-scroll-buttons.json"
    printErrors: false
    onLoaded: service.readPreferences(text())
    onLoadFailed: service.readPreferences("{}")
  }

  // "general:gaps_in" is Hyprland's own name for the space between tiled
  // windows, fetched the same way Commons/Style.qml fetches gaps_out. That
  // config value is a per-window inset (each of the two neighboring windows
  // is pulled back by gaps_in), so the actual empty channel between two
  // window borders is 2x that. cornerGapRadius is 1px smaller than that
  // channel — the largest circle that couldn't clip a neighboring window if
  // it were centered on the corner.
  property int gapsIn: 5
  readonly property int cornerGapRadius: Math.max(1, service.gapsIn * 2 - 1)
  // Displayed circle is 150% of cornerGapRadius, shifted inward (see
  // circleInset) so 2/3 of its diameter lands inside the window and 1/3
  // stays in the gap — at these particular ratios that keeps the gap-side
  // protrusion at exactly cornerGapRadius, same as an unshifted circle would.
  readonly property int circleRadius: Math.round(service.cornerGapRadius * 1.5)
  readonly property int circleSize: service.circleRadius * 2
  readonly property int buttonStep: service.circleSize + 4
  // Distance the circle's center is pulled in from the window corner, along
  // both axes (a circle centered exactly on the corner splits 50/50).
  readonly property int circleInset: Math.round(service.circleRadius / 3)
  // The invisible hit/hover box has to be big enough to hold the fully
  // offset circle without clipping it against the panel's own edge.
  readonly property int hitSize: 2 * (service.circleRadius + service.circleInset) + 8
  // Minimum distance between the circle and the screen edge when a window
  // has no gap to the screen (fullscreen, or flush with the edge).
  readonly property int screenEdgeMargin: 4

  Process {
    id: gapsInProc
    command: ["hyprctl", "-j", "getoption", "general:gaps_in"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var json = JSON.parse(text || "{}")
          var parts = String(json.css || "").match(/-?\d+(?:\.\d+)?/g) || []
          var n = parts.length > 0 ? Number(parts[0]) : Number(json.int)
          if (isFinite(n) && n >= 0) service.gapsIn = n
        } catch (e) {
          // hyprctl missing / Hyprland not running — leave the previous value.
        }
      }
    }
  }
  // "general:border_size" is the theme's active-window border width — the
  // circle's own outline is drawn at the same width for visual consistency.
  property int borderSize: 2

  Process {
    id: borderSizeProc
    command: ["hyprctl", "-j", "getoption", "general:border_size"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var json = JSON.parse(text || "{}")
          var n = Number(json.int)
          if (isFinite(n) && n >= 0) service.borderSize = n
        } catch (e) {
          // hyprctl missing / Hyprland not running — leave the previous value.
        }
      }
    }
  }
  // shell.toml has no inactive-window counterpart to its active-border
  // token, so this reads Hyprland's own live config directly instead.
  // getoption reports colors as a gradient string ("aarrggbb aarrggbb...
  // Ndeg"); only the first stop is used, same simplification flatColor
  // applies to the active-border token elsewhere in this file.
  property color inactiveBorderColor: Color.muted

  function firstGradientStopColor(raw) {
    var tokens = String(raw || "").trim().split(/\s+/)
    for (var i = 0; i < tokens.length; i++) {
      if (/^[0-9a-fA-F]{8}$/.test(tokens[i])) return "#" + tokens[i]
    }
    return null
  }

  Process {
    id: inactiveBorderProc
    command: ["hyprctl", "-j", "getoption", "general:col.inactive_border"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var json = JSON.parse(text || "{}")
          var color = service.firstGradientStopColor(json.gradient)
          if (color) service.inactiveBorderColor = color
        } catch (e) {
          // hyprctl missing / Hyprland not running — leave the previous value.
        }
      }
    }
  }
  Component.onCompleted: {
    gapsInProc.running = true
    borderSizeProc.running = true
    inactiveBorderProc.running = true
  }

  // "hyprland.active-border" is the theme's own token for this exact
  // purpose (shell.toml: "stay aligned with the current Hyprland
  // active-border gradient"); flatColor collapses a gradient string down
  // to its first stop, since a single Rectangle can't render an angle.
  // Both re-evaluate live on theme switch because Color.shellValues is
  // reassigned wholesale rather than mutated.
  readonly property color circleColor: Color.flatColor(Color.pick("hyprland.active-border", Color.accent), Color.accent)
  readonly property color glyphColor: Color.flatColor(Color.pick("hyprland.active-border-foreground", Color.foreground), Color.foreground)

  function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v))
  }

  function mixColor(a, b, t) {
    return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
  }

  // HyprlandToplevel.address comes back as bare hex ("56538020a4f0"), unlike
  // lastIpcObject.address which is "0x"-prefixed — normalize before matching
  // or handing it to hyprctl.
  function normalizedAddress(addr) {
    if (typeof addr !== "string") return null
    var hex = addr.indexOf("0x") === 0 ? addr.slice(2) : addr
    return /^[0-9a-fA-F]+$/.test(hex) ? "0x" + hex : null
  }

  // Omarchy's Hyprland build routes `hyprctl dispatch <args>` through a Lua
  // eval (`hl.dispatch(<args>)`), so the classic "closewindow address:0x.."
  // string is not valid here — dispatchers are Lua calls under hl.dsp.*.
  //
  // The target MUST go in the "window" key as a classic "address:0x.."
  // selector. Hyprland only reads "window" (see pushWindowUpval in
  // LuaBindingsInternal.cpp); any other key such as "address" is silently
  // ignored, and with no selector Actions::closeWindow falls back to the
  // *focused* window. That would close the wrong window whenever the
  // clicked one isn't focused (e.g. the hover-focus dispatch hasn't landed
  // yet). A selector that matches nothing (window already gone) resolves to
  // null and is a no-op, so a stale address never falls back to focus.
  // Never call this without a valid address: bail out instead.
  // Target the clicked window, not whichever window happened to be focused.
  // Tiled windows get a wide scrolling column; floating and special-workspace
  // windows retain the ordinary Hyprland maximize behavior.
  function toggleColWidth(addr, fullscreen, ratio) {
    var normalized = service.normalizedAddress(addr)
    if (!normalized) return

    var cutoff = (service.expandedWidth + service.normalWidth) / 2
    var width = ratio > cutoff ? service.normalWidth : service.expandedWidth

    var code =
      'local w = hl.get_window("address:' + normalized + '"); ' +
      'if not w then return end; ' +
      'if w.fullscreen > 0 then ' +
        'hl.dispatch(hl.dsp.window.fullscreen({window=w, mode="' +
        (fullscreen ? "fullscreen" : "maximized") +
        '", action="unset"})); return; end; ' +
      'if w.floating or not w.workspace or w.workspace.id <= 0 then ' +
        'hl.dispatch(hl.dsp.window.fullscreen({window=w, mode="maximized", action="toggle"})); return; end; ' +
      'local ws = w.workspace; ' +
      'local width = "' + width.toFixed(3) + '"; ' +
      (service.configureMouseFocus
        ? 'hl.config({scrolling={follow_focus=1, focus_fit_method=1, follow_min_visible=1.0}}); '
        : '') +
      'if ws.tiled_layout ~= "scrolling" then ' +
        'hl.workspace_rule({workspace=tostring(ws.id), layout="scrolling"}); ' +
        'width = "' + service.expandedWidth.toFixed(3) + '"; end; ' +
      'local active = hl.get_active_window(); ' +
      'if not active or active.address ~= w.address then ' +
        'hl.dispatch(hl.dsp.focus({window=w})); end; ' +
      'active = hl.get_active_window(); ' +
      'if not active or active.address ~= w.address then return end; ' +
      'if active.workspace.tiled_layout ~= "scrolling" then return end; ' +
      'hl.dispatch(hl.dsp.layout("colresize " .. width));'

    Quickshell.execDetached(["hyprctl", "eval", code])
  }

  function closeWindow(addr) {
    var normalized = service.normalizedAddress(addr)
    if (!normalized) return
    Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.close({ window = \"address:" + normalized + "\" })"])
  }

  // hl.dsp.focus's "address" key isn't recognized (verified against this
  // install: hl.focus only accepts direction/monitor/window/urgent_or_last/
  // last) — the working form reuses classic Hyprland's "address:0x.."
  // window-selector syntax under the "window" key instead.
  //
  // Focusing this way normally warps the system cursor to the window's
  // center, which is wrong for a hover-triggered focus: the pointer is
  // already exactly where the user put it. Restoring the cursor's position
  // afterwards can't reliably beat that warp (it isn't synchronous with the
  // dispatch reply), so instead cursor:no_warps is toggled on for just the
  // dispatch's duration — config changes apply immediately, so there's no
  // warp to undo in the first place. The captured original value is
  // restored after (rather than hardcoding false) so this is a no-op for
  // anyone who already runs with no_warps set.
  function focusWindow(addr) {
    var normalized = service.normalizedAddress(addr)
    if (!normalized) return
    var script = "addr=\"$1\"; "
      + "orig=false; hyprctl -j getoption cursor:no_warps | grep -q '\"bool\": true' && orig=true; "
      + "hyprctl eval 'hl.config({ cursor = { no_warps = true } })' >/dev/null; "
      + "hyprctl dispatch \"hl.dsp.focus({ window = \\\"address:$addr\\\" })\"; "
      + "hyprctl eval \"hl.config({ cursor = { no_warps = $orig } })\" >/dev/null"
    Quickshell.execDetached(["bash", "-lc", script, "bash", normalized])
  }

  function screenForMonitor(monitor) {
    if (!monitor || !monitor.name) return null
    var screens = Quickshell.screens
    for (var i = 0; i < screens.length; i++) {
      if (screens[i].name === monitor.name) return screens[i]
    }
    return null
  }

  // Quickshell's Hyprland module keeps toplevel geometry current from IPC
  // events, but Hyprland has no discrete "resize finished" event to key a
  // refresh off of, so a light poll keeps corners glued to their window
  // through an edge-drag resize. This is an IPC round-trip, not a
  // subprocess spawn, so it's cheap enough to run continuously.
  Timer {
    interval: 400
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: Hyprland.refreshToplevels()
  }

  Variants {
    model: Hyprland.toplevels.values

    PanelWindow {
      id: cornerWindow
      required property var modelData

      readonly property var info: modelData ? modelData.lastIpcObject : null
      readonly property var targetScreen: service.screenForMonitor(modelData ? modelData.monitor : null)
      // Pinned windows stay on screen across a workspace switch even though
      // their own workspace is no longer the active one.
      readonly property bool onActiveWorkspace: modelData !== null && modelData.workspace !== null
        && (modelData.workspace.active === true || (info !== null && info.pinned === true))
      readonly property bool isActiveWindow: modelData !== null && Hyprland.activeToplevel !== null
        && Hyprland.activeToplevel.address === modelData.address
      // A maximized/fullscreen window covers the rest of its workspace, so
      // the windows behind it must not keep their (layer-shell) corner
      // zones: hovering one would focus the hidden window, which with
      // misc:on_focus_under_fullscreen then takes over the maximized state.
      // workspace.hasFullscreen is live, while info.fullscreen only updates
      // on the next IPC refresh, so the active window is also treated as the
      // covering one.
      readonly property bool coveredByFullscreen: modelData !== null && modelData.workspace !== null
        && modelData.workspace.hasFullscreen === true
        && !isActiveWindow && !(info !== null && info.fullscreen > 0)
      // info's "at"/"size" arrive as QVariantList, which marshals into QML as
      // an array-like object (indexable, has .length) rather than a real JS
      // Array, so Array.isArray() on it is always false — check shape instead.
      readonly property bool showable: onActiveWorkspace && !coveredByFullscreen
        && info !== null && info.mapped !== false && info.hidden !== true
        && info.at && info.at.length === 2 && info.size && info.size.length === 2
        && targetScreen !== null
        && info.at[0] + info.size[0] > targetScreen.x
        && info.at[0] + info.size[0] <= targetScreen.x + targetScreen.width + 2
        && info.at[1] + info.size[1] > targetScreen.y
        && info.at[1] < targetScreen.y + targetScreen.height
      // Pressing on the circle and dragging off before releasing leaves
      // HoverHandler.hovered stuck at its pre-drag value — Qt only
      // re-evaluates hover on the next real pointer move, not on release —
      // so the circle would otherwise stay visible until the mouse moves
      // again. Sets true from the close TapHandler's own grab (which keeps
      // tracking the pointer through the drag regardless of bounds) and
      // clears as soon as a fresh hover cycle starts.
      property bool forceHidden: false

      screen: targetScreen
      visible: showable
      color: "transparent"

      WlrLayershell.namespace: "omarchy-window-scroll-buttons"
      // Top, not Overlay: still above every window (including a maximized
      // one), but below the shell's own Overlay surfaces such as notification
      // toasts, so a toast covering a window's corner keeps the hover and
      // clicks instead of revealing (and focusing) the close button under it.
      //
      // Exception: Hyprland draws a true-fullscreen window (fullscreen mode
      // bit 2, as opposed to maximized = 1) above the Top layer, which would
      // hide its close button entirely — so that one window's corner moves
      // up to Overlay for as long as it stays fullscreen.
      readonly property bool trueFullscreen: info !== null && (info.fullscreen & 2) !== 0
      WlrLayershell.layer: trueFullscreen ? WlrLayer.Overlay : WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      exclusionMode: ExclusionMode.Ignore

      readonly property bool showMaxButton: showable
        && info.size[0] >= service.buttonStep + service.circleSize
        && circleCenterX >= circleReach + service.buttonStep

      readonly property int buttonPanelWidth: service.hitSize
        + (showMaxButton ? service.buttonStep : 0)

      implicitWidth: buttonPanelWidth
      implicitHeight: service.hitSize

      // Where the circle's center wants to be, in screen-local coordinates:
      // the window's top-right corner, pulled into the window by
      // circleInset (so part of it normally sits in the gap). With no gap
      // around the window — fullscreen/maximized, or a window flush with the
      // screen edge — that would put part of the circle off screen, so the
      // center is clamped to keep the whole circle on screen, at least
      // screenEdgeMargin away from the edge. The hit box is clamped
      // separately so the layer surface itself never extends past the
      // screen either; the circle is then placed inside it at whatever
      // offset the two clamps leave (centered + inset, exactly as before,
      // when nothing clamps).
      readonly property int screenWidth: targetScreen ? targetScreen.width : 0
      readonly property int screenHeight: targetScreen ? targetScreen.height : 0
      readonly property int circleReach: service.circleRadius + service.screenEdgeMargin
      readonly property int circleCenterX: showable
        ? service.clamp(Math.round(info.at[0] + info.size[0] - targetScreen.x - service.circleInset),
            circleReach, screenWidth - circleReach)
        : 0
      readonly property int circleCenterY: showable
        ? service.clamp(Math.round(info.at[1] - targetScreen.y + service.circleInset),
            circleReach, screenHeight - circleReach)
        : 0
      readonly property int panelLeft: service.clamp(
        circleCenterX - service.hitSize / 2
          - (showMaxButton ? service.buttonStep : 0),
        0, Math.max(0, screenWidth - buttonPanelWidth))
      readonly property int panelTop: service.clamp(circleCenterY - service.hitSize / 2, 0, screenHeight - service.hitSize)

      anchors { left: true; top: true }
      margins.left: showable ? panelLeft : 0
      margins.top: showable ? panelTop : 0

      HoverHandler {
        id: hover
        onHoveredChanged: if (hovered) cornerWindow.forceHidden = false
      }

      Rectangle {
        id: circle
        // Centered on the (inset, on-screen-clamped) point computed above,
        // relative to wherever the hit box itself ended up.
        x: cornerWindow.circleCenterX - cornerWindow.panelLeft - service.circleRadius
        y: cornerWindow.circleCenterY - cornerWindow.panelTop - service.circleRadius
        width: service.circleSize
        height: service.circleSize
        radius: width / 2
        // closeTap's own point stays accurate through a drag even once the
        // pointer leaves the circle (same reasoning as forceHidden above),
        // so it's what decides the pressed state rather than innerHover.
        readonly property bool pressedInside: closeTap.pressed
          && closeTap.point.position.x >= 0 && closeTap.point.position.y >= 0
          && closeTap.point.position.x <= width && closeTap.point.position.y <= height
        readonly property color pressedFillColor: service.mixColor(service.circleColor, Color.background, 0.5)
        readonly property color hoverFillColor: service.mixColor(pressedFillColor, Color.background, 0.5)
        // Idle (revealed but not precisely targeted) shows the theme's own
        // background fill, same as everything else in the shell; hovering
        // the circle dims it toward hoverFillColor, and holding the button
        // down over it goes to the stronger pressedFillColor, leaving the
        // glyph's own color untouched throughout.
        color: pressedInside ? pressedFillColor : (innerHover.hovered ? hoverFillColor : Color.background)
        border.color: cornerWindow.isActiveWindow ? service.circleColor : service.inactiveBorderColor
        border.width: service.borderSize
        opacity: (hover.hovered && !cornerWindow.forceHidden) ? 1 : 0
        scale: hover.hovered ? 1 : 0.7

        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
        Behavior on color { ColorAnimation { duration: 80 } }

        HoverHandler {
          id: innerHover
          cursorShape: Qt.PointingHandCursor
          onHoveredChanged: {
            if (!hovered || !cornerWindow.modelData) return
            var addr = cornerWindow.modelData.address
            if (Hyprland.activeToplevel && Hyprland.activeToplevel.address === addr) return
            service.focusWindow(addr)
          }
        }

        // Scoped to the circle itself (not the wider hit box the outer
        // HoverHandler above uses just to reveal it) so a click landing in
        // the hit box but outside the visible button doesn't close anything.
        TapHandler {
          id: closeTap
          acceptedButtons: Qt.LeftButton
          // Close on release, and only if the release still lands on the
          // circle — pressing down then dragging off before letting go
          // shouldn't close anything.
          gesturePolicy: TapHandler.ReleaseWithinBounds
          onTapped: service.closeWindow(cornerWindow.modelData.address)
          // ReleaseWithinBounds keeps this grab (and point tracking) through
          // the whole drag even once the pointer leaves the circle, so its
          // own release position is reliable ground truth for "did the
          // pointer end up outside the corner window entirely" — unlike
          // hover.hovered, which goes stale during the same drag.
          onPressedChanged: {
            if (pressed) return
            var absX = circle.x + closeTap.point.position.x
            var absY = circle.y + closeTap.point.position.y
            if (absX < 0 || absY < 0 || absX > cornerWindow.width || absY > cornerWindow.height) {
              cornerWindow.forceHidden = true
            }
          }
        }

        Text {
          anchors.centerIn: parent
          text: "✕"
          color: service.glyphColor
          font.pixelSize: parent.width * 0.6
          font.bold: true
        }
      }

      Rectangle {
        id: maxCircle
        visible: cornerWindow.showMaxButton
        // Centered on the (inset, on-screen-clamped) point computed above,
        // relative to wherever the hit box itself ended up.
        x: cornerWindow.circleCenterX - cornerWindow.panelLeft - service.circleRadius - service.buttonStep
        y: cornerWindow.circleCenterY - cornerWindow.panelTop - service.circleRadius
        width: service.circleSize
        height: service.circleSize
        radius: width / 2
        // maxTap's own point stays accurate through a drag even once the
        // pointer leaves the maxCircle (same reasoning as forceHidden above),
        // so it's what decides the pressed state rather than maxHover.
        readonly property bool pressedInside: maxTap.pressed
          && maxTap.point.position.x >= 0 && maxTap.point.position.y >= 0
          && maxTap.point.position.x <= width && maxTap.point.position.y <= height
        readonly property color pressedFillColor: service.mixColor(service.circleColor, Color.background, 0.5)
        readonly property color hoverFillColor: service.mixColor(pressedFillColor, Color.background, 0.5)
        // Idle (revealed but not precisely targeted) shows the theme's own
        // background fill, same as everything else in the shell; hovering
        // the maxCircle dims it toward hoverFillColor, and holding the button
        // down over it goes to the stronger pressedFillColor, leaving the
        // glyph's own color untouched throughout.
        color: pressedInside ? pressedFillColor : (maxHover.hovered ? hoverFillColor : Color.background)
        border.color: cornerWindow.isActiveWindow ? service.circleColor : service.inactiveBorderColor
        border.width: service.borderSize
        opacity: (hover.hovered && !cornerWindow.forceHidden) ? 1 : 0
        scale: hover.hovered ? 1 : 0.7

        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
        Behavior on color { ColorAnimation { duration: 80 } }

        HoverHandler {
          id: maxHover
          cursorShape: Qt.PointingHandCursor
          onHoveredChanged: {
            if (!hovered || !cornerWindow.modelData) return
            var addr = cornerWindow.modelData.address
            if (Hyprland.activeToplevel && Hyprland.activeToplevel.address === addr) return
            service.focusWindow(addr)
          }
        }

        // Scoped to the maxCircle itself (not the wider hit box the outer
        // HoverHandler above uses just to reveal it) so a click landing in
        // the hit box but outside the visible button doesn't resize anything.
        TapHandler {
          id: maxTap
          acceptedButtons: Qt.LeftButton
          // Resize on release, and only if the release still lands on the
          // maxCircle — pressing down then dragging off before letting go
          // shouldn't resize anything.
          gesturePolicy: TapHandler.ReleaseWithinBounds
          onTapped: service.toggleColWidth(
              cornerWindow.modelData.address,
              cornerWindow.trueFullscreen,
              cornerWindow.info.size[0] /
                Math.max(1, cornerWindow.screenWidth)
            )
          // ReleaseWithinBounds keeps this grab (and point tracking) through
          // the whole drag even once the pointer leaves the maxCircle, so its
          // own release position is reliable ground truth for "did the
          // pointer end up outside the corner window entirely" — unlike
          // hover.hovered, which goes stale during the same drag.
          onPressedChanged: {
            if (pressed) return
            var absX = maxCircle.x + maxTap.point.position.x
            var absY = maxCircle.y + maxTap.point.position.y
            if (absX < 0 || absY < 0 || absX > cornerWindow.width || absY > cornerWindow.height) {
              cornerWindow.forceHidden = true
            }
          }
        }

        Rectangle {
          anchors.centerIn: parent
          width: Math.round(parent.width * 0.42)
          height: width
          color: "transparent"
          border.color: service.glyphColor
          border.width: Math.max(1, service.borderSize)
          radius: 1
        }
      }
    }
  }
}
