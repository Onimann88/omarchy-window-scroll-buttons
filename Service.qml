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
  property string focusMode: "adaptive"
  property real expandedWidth: 0.90
  property real normalWidth: 0.49
  property bool configureMouseFocus: true
  property bool clickToFocus: true
  property bool dragToScroll: true
  property int dragStep: 90
  property bool overviewEnabled: true
  property bool overviewOpen: false
  property bool previewCacheEnabled: true
  // Distance from the top of the window to the top of the hover region.
  property int buttonOffset: 64
  property var previewCache: ({})
  readonly property int previewCacheLimit: 32

  function readPreferences(raw) {
    var config = {}
    try {
      config = JSON.parse(raw || "{}")
      if (!config || typeof config !== "object" || Array.isArray(config)) config = {}
    } catch (e) {
      console.warn("Window Scroll Buttons: invalid preferences; using defaults")
    }
    service.focusMode = ["adaptive", "center", "fit"].indexOf(config.focusMode) >= 0
      ? config.focusMode : "adaptive"
    var defaultWidth = service.focusMode === "fit" ? 0.96 : 0.90
    var large = config.expandedWidth
    var small = config.normalWidth
    service.expandedWidth = typeof large === "number" && isFinite(large)
      && large >= 0.6 && large <= 0.98 ? large : defaultWidth
    service.normalWidth = typeof small === "number" && isFinite(small)
      && small >= 0.1 && small < service.expandedWidth - 0.05 ? small : 0.49
    service.configureMouseFocus = config.configureMouseFocus !== false
    service.clickToFocus = config.clickToFocus !== false
    service.dragToScroll = config.dragToScroll !== false
    service.overviewEnabled = config.overviewEnabled !== false
    service.previewCacheEnabled = config.previewCacheEnabled !== false
    var offset = config.buttonOffset
    service.buttonOffset = typeof offset === "number" && isFinite(offset)
      && offset >= 0 && offset <= 240 ? Math.round(offset) : 64
    if (!service.previewCacheEnabled || !service.overviewEnabled) service.previewCache = ({})
    var step = config.dragStep
    service.dragStep = typeof step === "number" && isFinite(step) && step >= 40 && step <= 240 ? Math.round(step) : 90
    service.applyClickFocus()
  }

  // Native input policy: pointer travel alone never selects a window.
  // The initial click selects it without activating a control underneath.
  // This is a runtime compositor option, not a change to personal files.
  function applyClickFocus() {
    if (!service.configureMouseFocus || !service.clickToFocus) return
    var code = 'hl.config({input={follow_mouse=0, swallow_focus_click=true}})'
    if (service.focusMode === "adaptive") code += '; hl.config({scrolling={focus_fit_method=1}})'
    Quickshell.execDetached(["hyprctl", "eval", code])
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
  // The invisible hit/hover box for each button has to be big enough to hold the fully
  // offset circle without clipping it against the panel's own edge.
  readonly property int hitSize: 2 * (service.circleRadius + service.circleInset) + 8
  // Minimum distance between the circle and the screen edge when a window
  // has no gap to the screen (fullscreen, or flush with the edge).
  readonly property int screenEdgeMargin: 4

  // Keep the entire hover region below the title/toolbar whenever space
  // allows. The two circles share one narrow right-edge panel. For very short
  // windows, reduce the offset before allowing the panel to leave the screen.
  function buttonStackGeometry(info, screen) {
    var sw = screen.width
    var sh = screen.height
    var top = Math.round(info.at[1] - screen.y)
    var bottom = Math.round(top + info.size[1])
    var visibleTop = service.clamp(top, 0, sh)
    var visibleBottom = service.clamp(bottom, 0, sh)
    var visibleHeight = Math.max(0, visibleBottom - visibleTop)
    var showMax = info.size[0] >= service.circleSize
      && visibleHeight >= service.hitSize + service.buttonStep
    var panelWidth = service.hitSize
    var panelHeight = service.hitSize + (showMax ? service.buttonStep : 0)
    var reach = service.circleRadius + service.screenEdgeMargin
    var centerX = service.clamp(Math.round(info.at[0] + info.size[0] - screen.x - service.circleInset),
      reach, Math.max(reach, sw - reach))
    var left = service.clamp(centerX - panelWidth / 2, 0, Math.max(0, sw - panelWidth))
    var desiredTop = top + service.buttonOffset
    var panelTop = service.clamp(desiredTop, visibleTop, Math.max(visibleTop, visibleBottom - panelHeight))
    panelTop = service.clamp(panelTop, 0, Math.max(0, sh - panelHeight))
    return {showMax: showMax, width: panelWidth, height: panelHeight,
      left: Math.round(left), top: Math.round(panelTop),
      centerX: centerX, centerY: Math.round(panelTop + service.hitSize / 2)}
  }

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
  // Use native scrolling column indices, including off-screen columns.
  // Keep the native fit policy (0.57.2 re-centers pixel moves in center mode).
  // Center the current column explicitly; fit clamps the leading edge to
  // zero. The trailing edge still needs an offset towards the tape end.
  // Avoid pixel moves for stacked columns or non-horizontal layouts.
  function adaptiveLua() {
    return [
      'local large = ' + service.expandedWidth.toFixed(3),
      'local edge = (1 + large) / 2',
      'local useFit = ' + (service.configureMouseFocus ? 'true' : 'false'),
      'local cutoff = ' + ((service.expandedWidth + service.normalWidth) / 2).toFixed(3),
      'local function adapt(w, force)',
      '  if not w or w.floating or w.fullscreen > 0 then return end',
      '  local ws = w.workspace',
      '  if not ws or ws.special or ws.tiled_layout ~= "scrolling" or ws.has_fullscreen then return end',
      '  local l = w.layout',
      '  local col = l and l.column',
      '  if not col or type(col.index) ~= "number" or type(col.width) ~= "number" then return end',
      '  local expanded = force or math.abs(col.width-large)<=0.006 or math.abs(col.width-edge)<=0.006',
      '  local before, after, horizontal = false, false, true',
      '  local neighborWide, smallPair = false, false',
      '  local mon = w.monitor',
      '  for _, other in ipairs(ws:get_windows()) do',
      '    local ol = other.layout',
      '    local oc = ol and ol.column',
      '    if other.mapped and oc and type(oc.index) == "number" and oc.index ~= col.index then',
      '      if oc.index < col.index then before = true else after = true end',
      '      if math.abs(oc.index-col.index)==1 and type(oc.width)=="number" and not other.hidden then',
      '        if oc.width>cutoff then neighborWide=true',
      '        elseif col.width<=cutoff and col.width+oc.width<=1.001 then smallPair=true end',
      '      end',
      '      local dx = math.abs(other.at.x + other.size.x/2 - w.at.x - w.size.x/2)',
      '      local dy = math.abs(other.at.y + other.size.y/2 - w.at.y - w.size.y/2)',
      '      if dx < dy then horizontal = false end',
      '    end',
      '  end',
      '  if not expanded then',
      // Native fit already leaves a fully visible small column alone.
      // Never reposition or refocus a small pair just to expose a peek.
      '    if smallPair and horizontal then return end',
      '    if before and after and horizontal and neighborWide and col.width<=cutoff then',
      '      hl.dispatch(hl.dsp.layout("center"))',
      '    end',
      '    return',
      '  end',
      '  local outer = (before ~= after) and horizontal and mon and #col.windows == 1',
      '  local width = outer and edge or large',
      '  if useFit then hl.config({scrolling={focus_fit_method=1}}) end',
      '  if math.abs(col.width-width) > 0.0005 then',
      '    hl.dispatch(hl.dsp.layout("colresize " .. width))',
      '  end',
      '  hl.dispatch(hl.dsp.layout("center"))',
      '  if outer and before and useFit then',
      '    local usable = mon.mode.width - mon.reserved.left - mon.reserved.right',
      '    local shift = math.floor(usable * (1-width)/2 + 0.5)',
      '    if shift > 0 then',
      '      hl.dispatch(hl.dsp.layout("move +" .. shift))',
      '    end',
      '  end',
      'end',
      // Preserve the actual right edge when explicitly restoring the last
      // horizontal column. Pixel moves can select the column at the center
      // of the monitor; immediately restore the clicked window using fit,
      // with cursor warps temporarily suppressed and the previous setting restored.
      'local function restore(w, width)',
      '  local ws = w.workspace',
      '  local l = w.layout',
      '  local col = l and l.column',
      '  local mon = w.monitor',
      '  local right = w.at.x + w.size.x',
      '  local anchor = useFit and ws and mon and col and type(col.index)=="number" and #col.windows==1',
      '  local hasLeft = false',
      '  if anchor then',
      '    for _, other in ipairs(ws:get_windows()) do',
      '      local ol = other.layout',
      '      local oc = ol and ol.column',
      '      if other.mapped and oc and type(oc.index)=="number" and oc.index~=col.index then',
      '        local dx = (w.at.x+w.size.x/2)-(other.at.x+other.size.x/2)',
      '        local dy = math.abs((w.at.y+w.size.y/2)-(other.at.y+other.size.y/2))',
      '        if oc.index>col.index or dx<=dy then anchor=false else hasLeft=true end',
      '      end',
      '    end',
      '    local monitorRight = mon.position.x + mon.mode.width - mon.reserved.right',
      '    if right>monitorRight+2 or right<monitorRight-mon.mode.width*0.1 then anchor=false end',
      '  end',
      '  hl.dispatch(hl.dsp.layout("colresize " .. width))',
      '  if not anchor or not hasLeft then adapt(w,false); return end',
      '  local shift = math.floor(right-w.at.x-w.size.x+0.5)',
      '  if shift<2 then return end',
      '  local oldWarps = hl.get_config("cursor.no_warps")',
      '  if type(oldWarps)~="boolean" then return end',
      '  hl.config({cursor={no_warps=true}})',
      '  local ok, err = pcall(function()',
      '    hl.dispatch(hl.dsp.layout("move +" .. shift))',
      '    local active=hl.get_active_window()',
      '    if not active or active.address~=w.address then hl.dispatch(hl.dsp.focus({window=w})) end',
      '  end)',
      '  hl.config({cursor={no_warps=oldWarps}})',
      '  if not ok then error(err) end',
      'end'
    ].join("\n") + "\n"
  }

  // Re-align wide columns; center a narrow middle column only if no fitting
  // small neighbor exists. Native fit handles small pairs without pixel moves.
  // Check the focused address in the compositor to reject stale requests.
  Timer {
    id: adaptiveFocusTimer
    interval: 120
    repeat: false
    onTriggered: {
      if (service.overviewOpen || service.dragOwner !== null || service.focusMode !== "adaptive" || !service.configureMouseFocus) return
      var active = Hyprland.activeToplevel
      var addr = active ? service.normalizedAddress(active.address) : null
      if (!addr) return
      var code = service.adaptiveLua()
        + 'local w = hl.get_active_window(); if w and w.address == "' + addr + '" then adapt(w, false) end'
      Quickshell.execDetached(["hyprctl", "eval", code])
    }
  }

  Connections {
    target: Hyprland
    function onActiveToplevelChanged() {
      if (!service.overviewOpen && service.dragOwner === null && service.focusMode === "adaptive" && service.configureMouseFocus)
        adaptiveFocusTimer.restart()
    }
    function onRawEvent(event) {
      if (event.name === "closewindow") {
        service.forgetPreview(event.data)
        if (service.overviewOpen) { service.removeOverviewEntry(event.data); return }
      }
      // A new column can change which neighbors exist without changing focus.
      if (!service.overviewOpen && service.dragOwner === null && event.name === "openwindow" && service.focusMode === "adaptive" && service.configureMouseFocus)
        adaptiveFocusTimer.restart()
    }
  }

  function toggleColWidth(addr, fullscreen, ratio) {
    var normalized = service.normalizedAddress(addr)
    if (!normalized) return

    var cutoff = (service.expandedWidth + service.normalWidth) / 2
    var width = ratio > cutoff ? service.normalWidth : service.expandedWidth

    var code =
      (service.focusMode === "adaptive" ? service.adaptiveLua() : "") +
      (service.configureMouseFocus && service.clickToFocus
        ? 'hl.config({input={follow_mouse=0, swallow_focus_click=true}}); ' : '') +
      'local w = hl.get_window("address:' + normalized + '"); ' +
      'if not w then return end; ' +
      'if w.fullscreen > 0 then ' +
        'hl.dispatch(hl.dsp.window.fullscreen({window=w, mode="' +
        (fullscreen ? "fullscreen" : "maximized") +
        '", action="unset"})); return; end; ' +
      'if w.floating or not w.workspace or w.workspace.special or not w.workspace.id or w.workspace.id <= 0 then ' +
        'hl.dispatch(hl.dsp.window.fullscreen({window=w, mode="maximized", action="toggle"})); return; end; ' +
      'local ws = w.workspace; local wasScrolling = ws.tiled_layout == "scrolling"; ' +
      'local width = "' + width.toFixed(3) + '"; ' +
      (service.configureMouseFocus
        ? 'hl.config({scrolling={follow_focus=1, focus_fit_method=' + (service.focusMode === "center" ? '0' : '1') + ', follow_min_visible=1.0}}); '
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
      'local l = active.layout; if wasScrolling and l and l.column and type(l.column.width) == "number" then ' +
      'if l.column.width > ' + cutoff.toFixed(3) + ' then width = "' + service.normalWidth.toFixed(3) + '" else width = "' + service.expandedWidth.toFixed(3) + '" end; end; ' +
      (service.focusMode === "adaptive"
        ? 'if tonumber(width) > ' + cutoff.toFixed(3) + ' then adapt(active, true); else restore(active, width); end;'
        : 'hl.dispatch(hl.dsp.layout("colresize " .. width));')

    Quickshell.execDetached(["hyprctl", "eval", code])
  }

  function closeWindow(addr) {
    var normalized = service.normalizedAddress(addr)
    if (!normalized) return
    Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.close({ window = \"address:" + normalized + "\" })"])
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

  // Drag navigation owns only the small fixed layer surface, never app input.
  // Move one physical horizontal column per threshold; no wrap, no inertia.
  // Keep a single subprocess in flight and discard any unconsumed distance
  // immediately on release/cancel. The source workspace is checked in Lua.
  property var dragOwner: null
  property int dragWorkspaceId: 0
  property real dragLastX: 0
  property real dragPending: 0

  function dragGripAvailable(screen) {
    if (!service.dragToScroll || !service.configureMouseFocus || !service.clickToFocus) return false
    var active = Hyprland.activeToplevel
    if (!active || !active.workspace || !active.monitor || !screen
      || active.monitor.name !== screen.name || active.workspace.hasFullscreen) return false
    var info = active.lastIpcObject
    if (!info || info.floating || info.fullscreen > 0 || info.fullscreenHandler !== "scrolling"
      || !Number.isInteger(active.workspace.id) || active.workspace.id <= 0) return false
    var count = 0
    var windows = Hyprland.toplevels.values
    for (var i = 0; i < windows.length; i++) {
      var other = windows[i]
      var oi = other.lastIpcObject
      if (other.workspace && other.workspace.id === active.workspace.id && oi
        && oi.mapped !== false && oi.hidden !== true && !oi.floating && ++count >= 2) return true
    }
    return false
  }

  function dragStepLua(workspaceId, direction) {
    if (!Number.isInteger(workspaceId) || workspaceId <= 0 || (direction !== -1 && direction !== 1)) return ""
    return (service.focusMode === "adaptive" ? service.adaptiveLua() : "") + [
      'local w=hl.get_active_window()',
      'if not w or w.floating or w.fullscreen>0 then return end',
      'local ws=w.workspace',
      'if not ws or ws.id~=' + workspaceId + ' or ws.special or ws.has_fullscreen or ws.tiled_layout~="scrolling" then return end',
      'local l=w.layout; local col=l and l.column',
      'if not col or type(col.index)~="number" then return end',
      'local direction=' + direction,
      'local target, bestY',
      'for _, other in ipairs(ws:get_windows()) do',
      '  local ol=other.layout; local oc=ol and ol.column',
      '  if other.mapped and not other.hidden and not other.floating and oc and type(oc.index)=="number" and math.abs(oc.index-col.index)==1 then',
      '    local dx=other.at.x+other.size.x/2-w.at.x-w.size.x/2',
      '    local dy=math.abs(other.at.y+other.size.y/2-w.at.y-w.size.y/2)',
      '    if dx*direction>dy and (not bestY or dy<bestY) then target=other; bestY=dy end',
      '  end',
      'end',
      'if not target then return end',
      'local oldWarps=hl.get_config("cursor.no_warps")',
      'if type(oldWarps)~="boolean" then return end',
      'hl.config({cursor={no_warps=true}})',
      'local ok,err=pcall(function()',
      '  hl.dispatch(hl.dsp.focus({window=target}))',
      '  local active=hl.get_active_window()',
      '  if not active or active.address~=target.address then return end',
      '  hl.dispatch(hl.dsp.layout("fit_into_view"))',
      (service.focusMode === "adaptive" ? '  adapt(active,false)' : ''),
      'end)',
      'hl.config({cursor={no_warps=oldWarps}})',
      'if not ok then error(err) end'
    ].join("\n")
  }

  function beginDrag(owner, x) {
    if (service.dragOwner !== null || dragStepProc.running || !service.dragGripAvailable(owner.screen)) return
    var active = Hyprland.activeToplevel
    service.dragWorkspaceId = active.workspace.id
    service.dragLastX = x
    service.dragPending = 0
    service.dragOwner = owner
    adaptiveFocusTimer.stop()
  }

  function updateDrag(owner, x) {
    if (service.dragOwner !== owner) return
    var delta = x - service.dragLastX
    service.dragLastX = x
    service.dragPending = service.clamp(service.dragPending + delta, -4 * service.dragStep, 4 * service.dragStep)
    service.drainDrag()
  }

  function endDrag(owner) {
    if (service.dragOwner !== owner) return
    service.dragOwner = null
    service.dragPending = 0
    service.dragWorkspaceId = 0
  }

  function drainDrag() {
    if (service.dragOwner === null || dragStepProc.running || Math.abs(service.dragPending) < service.dragStep) return
    var active = Hyprland.activeToplevel
    if (!active || !active.workspace || active.workspace.id !== service.dragWorkspaceId) {
      service.endDrag(service.dragOwner)
      return
    }
    var direction = service.dragPending > 0 ? 1 : -1
    service.dragPending -= direction * service.dragStep
    var code = service.dragStepLua(service.dragWorkspaceId, direction)
    if (!code) return
    dragStepProc.command = ["hyprctl", "eval", code]
    dragStepProc.running = true
  }

  Process {
    id: dragStepProc
    onExited: (exitCode, exitStatus) => {
      if (exitCode !== 0) {
        if (service.dragOwner !== null) service.endDrag(service.dragOwner)
        return
      }
      Qt.callLater(service.drainDrag)
    }
  }

  // Overview is a separate, lazily loaded layer surface. No columns are
  // resized and no focus is dispatched until a preview is explicitly selected.
  // A bounded RAM-only cache of Qt ItemGrabResult objects. Their URLs are
  // in-process image keys, not filenames. The result must remain referenced.
  function rememberPreview(w, result) {
    if (!service.previewCacheEnabled || !service.overviewEnabled || !w || !result || !result.url || !String(result.url).length) return
    var addr = service.normalizedAddress(w.address)
    if (!addr || !w.lastIpcObject || w.lastIpcObject.mapped === false) return
    var windows = Hyprland.toplevels.values
    var present = false
    var next = ({})
    // Discard entries for windows that disappeared even if a close event was missed.
    for (var i = 0; i < windows.length; i++) {
      var current = windows[i]
      if (current === w) present = true
      var key = current ? service.normalizedAddress(current.address) : null
      var entry = key ? service.previewCache[key] : null
      if (entry && entry.toplevel === current) next[key] = entry
    }
    if (!present) return
    next[addr] = { toplevel: w, result: result, time: Date.now() }
    var keys = Object.keys(next).sort(function(a,b) { return next[a].time - next[b].time })
    while (keys.length > service.previewCacheLimit) delete next[keys.shift()]
    service.previewCache = next
  }

  function forgetPreview(address) {
    var addr = service.normalizedAddress(address)
    if (!addr || !service.previewCache[addr]) return
    var next = Object.assign({}, service.previewCache)
    delete next[addr]
    service.previewCache = next
  }

  function cachedPreview(w) {
    var addr = w ? service.normalizedAddress(w.address) : null
    var entry = addr ? service.previewCache[addr] : null
    // Do not reuse stale images if Hyprland recycles a window address.
    return service.previewCacheEnabled && entry && entry.toplevel === w ? entry.result : null
  }

  function windowOnScreen(w) {
    var info = w ? w.lastIpcObject : null
    var screen = w ? service.screenForMonitor(w.monitor) : null
    if (!info || !screen || info.hidden === true || info.mapped === false || !info.at || !info.size
      || info.at.length !== 2 || info.size.length !== 2) return false
    return info.at[0] + info.size[0] > screen.x && info.at[0] < screen.x + screen.width
      && info.at[1] + info.size[1] > screen.y && info.at[1] < screen.y + screen.height
  }

  function overviewEntries(workspaceId) {
    var entries = []
    var windows = Hyprland.toplevels.values
    var active = Hyprland.activeToplevel
    var activeAddr = active ? service.normalizedAddress(active.address) : null
    for (var i = 0; i < windows.length; i++) {
      var w = windows[i]
      if (!w || !w.workspace || w.workspace.id !== workspaceId) continue
      var addr = service.normalizedAddress(w.address)
      var info = w.lastIpcObject || {}
      if (!addr || info.mapped === false) continue
      var at = info.at
      var size = info.size
      var width = size && size.length === 2 ? Number(size[0]) : 0
      var height = size && size.length === 2 ? Number(size[1]) : 0
      var aspect = isFinite(width) && isFinite(height) && width > 0 && height > 0 ? width / height : 1.5
      entries.push({
        address: addr, title: w.title || info.title || info.class || "Window",
        app: info.class || "", toplevel: w, aspect: aspect,
        onScreen: service.windowOnScreen(w), cachedPreview: service.cachedPreview(w),
        x: at && at.length === 2 ? Number(at[0]) : 0,
        y: at && at.length === 2 ? Number(at[1]) : 0,
        selected: addr === activeAddr
      })
    }
    entries.sort(function(a,b) { return a.x-b.x || a.y-b.y || a.address.localeCompare(b.address) })
    return entries
  }

  function toggleOverview(screen) {
    if (service.overviewOpen) { service.closeOverview(); return }
    if (!service.overviewEnabled || service.dragOwner !== null || dragStepProc.running || !screen) return
    var active = Hyprland.activeToplevel
    if (!active || !active.workspace || !active.monitor || active.monitor.name !== screen.name) return
    var wsId = active.workspace.id
    if (!Number.isInteger(wsId) || wsId <= 0) return
    var entries = service.overviewEntries(wsId)
    if (!entries.length) return
    service.overviewOpen = true
    adaptiveFocusTimer.stop()
    overviewLoader.setSource(Qt.resolvedUrl("WindowOverview.qml"), {
      targetScreen: screen,
      entries: entries,
      rightInset: service.dragStep + 4,
      dismiss: function() { service.closeOverview() },
      selectWindow: function(address) { service.activateOverviewWindow(address, wsId) },
      requestCloseWindow: function(address) { service.closeOverviewWindow(address, wsId) }
    })
  }

  function closeOverview() {
    service.overviewOpen = false
    overviewLoader.source = ""
  }

  function activateOverviewWindow(address, workspaceId) {
    var addr = service.normalizedAddress(address)
    service.closeOverview()
    if (!addr || !Number.isInteger(workspaceId) || workspaceId <= 0) return
    // Re-resolve the address in the compositor; a closed/stale card is a no-op.
    var code = [
      'local w=hl.get_window("address:' + addr + '")',
      'if not w or not w.mapped or not w.workspace or w.workspace.id~=' + workspaceId + ' then return end',
      'hl.dispatch(hl.dsp.focus({window=w}))',
      'local a=hl.get_active_window()',
      'if a and a.address==w.address and not a.floating and a.fullscreen==0 and a.workspace.tiled_layout=="scrolling" then',
      '  hl.dispatch(hl.dsp.layout("fit_into_view"))',
      'end'
    ].join("\n")
    Quickshell.execDetached(["hyprctl", "eval", code])
  }

  // Graceful close: exact address and workspace only. Keep the overview open
  // until Hyprland confirms the window actually closed (an app can refuse).
  function closeOverviewWindow(address, workspaceId) {
    var addr = service.normalizedAddress(address)
    if (!service.overviewOpen || !addr || !Number.isInteger(workspaceId) || workspaceId <= 0) return
    var code = [
      'local w=hl.get_window("address:' + addr + '")',
      'if not w or not w.mapped or not w.workspace or w.workspace.id~=' + workspaceId + ' then return end',
      'hl.dispatch(hl.dsp.window.close({window="address:' + addr + '"}))'
    ].join("\n")
    Quickshell.execDetached(["hyprctl", "eval", code])
  }

  function removeOverviewEntry(address) {
    var addr = service.normalizedAddress(address)
    var panel = overviewLoader.item
    if (!service.overviewOpen || !addr || !panel) return
    var remaining = panel.entries.filter(function(entry) { return entry.address !== addr })
    if (remaining.length === panel.entries.length) return
    if (!remaining.length) { service.closeOverview(); return }
    panel.entries = remaining
  }

  Loader {
    id: overviewLoader
    // Missing or incompatible overview QML must not break normal navigation.
    onStatusChanged: {
      if (status === Loader.Error) {
        console.warn("Window Scroll Buttons: could not load window overview")
        Qt.callLater(service.closeOverview)
      }
    }
  }

  // Fixed to the screen, so coordinates do not change as windows scroll.
  // No reserved space, no keyboard focus and no global mouse binding.
  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: dragGrip
      required property var modelData
      screen: modelData
      visible: !service.overviewOpen && (service.dragOwner === dragGrip || service.dragGripAvailable(modelData))
      anchors { bottom: true; right: true }
      margins.bottom: 2
      // Leave one full rightward drag step even when pressed at the right edge.
      margins.right: service.dragStep + 4
      implicitWidth: 96
      implicitHeight: 18
      color: "transparent"
      // Respect existing reserved areas, but reserve none ourselves.
      exclusiveZone: 0
      WlrLayershell.namespace: "omarchy-window-scroll-grip"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        // Keep the hit surface mapped, but reveal only while hovering or dragging.
        opacity: dragMouse.containsMouse || dragMouse.pressed ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 100 } }
        color: Color.background
        border.color: dragMouse.containsMouse || dragMouse.pressed ? service.circleColor : service.inactiveBorderColor
        border.width: 1

        Text {
          anchors.centerIn: parent
          text: "‹  ···  ›"
          font.pixelSize: 13
          font.bold: true
          color: dragMouse.pressed ? service.circleColor : Color.foreground
        }
      }

      MouseArea {
        id: dragMouse
        anchors.fill: parent
        acceptedButtons: service.overviewEnabled ? (Qt.LeftButton | Qt.RightButton) : Qt.LeftButton
        hoverEnabled: true
        preventStealing: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: mouse => { if (mouse.button === Qt.LeftButton) service.beginDrag(dragGrip, mouse.x) }
        onPositionChanged: mouse => {
          if (pressed) service.updateDrag(dragGrip, mouse.x)
        }
        onReleased: mouse => { if (mouse.button === Qt.LeftButton) service.endDrag(dragGrip) }
        onClicked: mouse => { if (mouse.button === Qt.RightButton) service.toggleOverview(dragGrip.screen) }
        onCanceled: service.endDrag(dragGrip)
      }
      Component.onDestruction: service.endDrag(dragGrip)
    }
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

      // Keep screen-local placement independent of the window actions and
      // cache worker. The fallback is only used while this panel is hidden.
      readonly property var buttonGeometry: showable
        ? service.buttonStackGeometry(info, targetScreen)
        : ({showMax: false, width: service.hitSize, height: service.hitSize,
            left: 0, top: 0, centerX: 0, centerY: 0})
      readonly property bool showMaxButton: buttonGeometry.showMax
      readonly property int screenWidth: targetScreen ? targetScreen.width : 0
      readonly property int circleCenterX: buttonGeometry.centerX
      readonly property int circleCenterY: buttonGeometry.centerY
      readonly property int panelLeft: buttonGeometry.left
      readonly property int panelTop: buttonGeometry.top

      implicitWidth: buttonGeometry.width
      implicitHeight: buttonGeometry.height

      anchors { left: true; top: true }
      margins.left: showable ? panelLeft : 0
      margins.top: showable ? panelTop : 0

      // Capture only when this window's existing corner surface is mapped.
      // The worker is positioned wholly outside that small surface. It adds
      // no layer, no mouse region, and performs no focus/layout dispatch.
      Loader {
        id: previewWorker
        x: -650
        y: -650
        width: 480
        height: 360
        active: service.previewCacheEnabled && service.overviewEnabled && !service.overviewOpen
          && cornerWindow.visible && cornerWindow.showable && cornerWindow.modelData !== null
          && cornerWindow.modelData.workspace !== null && cornerWindow.modelData.workspace.active === true && !cornerWindow.coveredByFullscreen
        source: active ? Qt.resolvedUrl("WindowPreviewCache.qml") : ""
        onLoaded: {
          item.toplevel = cornerWindow.modelData
          item.savePreview = function(w, result) { service.rememberPreview(w, result) }
        }
      }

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
        x: cornerWindow.circleCenterX - cornerWindow.panelLeft - service.circleRadius
        y: cornerWindow.circleCenterY - cornerWindow.panelTop - service.circleRadius + service.buttonStep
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
