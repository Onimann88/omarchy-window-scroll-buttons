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
    var step = config.dragStep
    service.dragStep = typeof step === "number" && isFinite(step) && step >= 40 && step <= 240 ? Math.round(step) : 90
    service.applyClickFocus()
  }

  // Native input policy: pointer travel alone never selects a window.
  // The initial click selects it without activating a control underneath.
  // This is a runtime compositor option, not a change to personal files.
  function applyClickFocus() {
    if (!service.configureMouseFocus || !service.clickToFocus) return
    Quickshell.execDetached(["hyprctl", "eval", 'hl.config({input={follow_mouse=0, swallow_focus_click=true}})'])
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
      // Move the tape without leaving the selected window or warping the pointer.
      'local function moveKeepingFocus(w, delta)',
      '  delta=math.floor(delta+0.5)',
      '  if math.abs(delta)<4 then return end',
      '  local oldWarps=hl.get_config("cursor.no_warps")',
      '  if type(oldWarps)~="boolean" then return end',
      '  local oldFollow=hl.get_config("scrolling.follow_focus")',
      '  local temporary={cursor={no_warps=true}}',
      '  local previous={cursor={no_warps=oldWarps}}',
      '  if type(oldFollow)=="number" then temporary.scrolling={follow_focus=0}; previous.scrolling={follow_focus=oldFollow} end',
      '  hl.config(temporary)',
      '  local ok,err=pcall(function()',
      '    hl.dispatch(hl.dsp.layout("move " .. (delta>0 and "+" or "") .. delta))',
      '    local active=hl.get_active_window()',
      '    if not active or active.address~=w.address then hl.dispatch(hl.dsp.focus({window=w})) end',
      '  end)',
      '  hl.config(previous)',
      '  if not ok then error(err) end',
      'end',
      // Prefer a two-small-column viewport to centering each small window.
      // Choose the most visible immediate peer, using current goal geometry.
      // When a pair already fits and has useful peeks at its existing ends, leave it alone.
      'local function keepPair(w, col, columns, viewLeft, viewRight)',
      '  if not useFit or not viewLeft or col.width>cutoff or #col.windows~=1 then return false end',
      '  local usable=viewRight-viewLeft',
      '  local partner, score',
      '  for _, other in ipairs(columns) do',
      '    local oc=other.layout.column',
      '    if not other.hidden and math.abs(oc.index-col.index)==1 and type(oc.width)=="number" and oc.width<=cutoff and col.width+oc.width<=1.001 and #oc.windows==1 then',
      '      local span=math.max(w.at.x+w.size.x,other.at.x+other.size.x)-math.min(w.at.x,other.at.x)',
      '      if span<=usable then',
      '        local visible=math.max(0,math.min(other.at.x+other.size.x,viewRight)-math.max(other.at.x,viewLeft))',
      '        local fraction=visible/math.max(1,other.size.x)',
      '        if not score or fraction>score+0.001 or (math.abs(fraction-score)<=0.001 and other.at.x<w.at.x) then partner=other; score=fraction end',
      '      end',
      '    end',
      '  end',
      '  if not partner then return false end',
      '  local first,last=w,partner',
      '  if first.at.x>last.at.x then first,last=last,first end',
      '  local left=first.at.x; local right=last.at.x+last.size.x',
      '  local span=right-left',
      '  local gap=math.max(0,last.at.x-first.at.x-first.size.x)',
      '  local margin=math.min(math.max(2,gap+2),math.max(0,(usable-span)/2))',
      '  local prevLeft,nextRight',
      '  for _, other in ipairs(columns) do',
      '    if other~=partner and not other.hidden then',
      '      local oi=other.layout.column.index',
      '      if math.abs(oi-first.layout.column.index)==1 and other.at.x+other.size.x<=left+2 then',
      '        if not prevLeft or other.at.x+other.size.x>prevLeft.at.x+prevLeft.size.x then prevLeft=other end',
      '      end',
      '      if math.abs(oi-last.layout.column.index)==1 and other.at.x>=right-2 then',
      '        if not nextRight or other.at.x<nextRight.at.x then nextRight=other end',
      '      end',
      '    end',
      '  end',
      '  local fullyVisible=left>=viewLeft-2 and right<=viewRight+2',
      '  local free=math.max(0,usable-span)',
      '  local desiredLeft',
      '  if prevLeft and nextRight then',
      '    local lg=math.max(0,left-prevLeft.at.x-prevLeft.size.x)',
      '    local rg=math.max(0,nextRight.at.x-right)',
      '    local available=math.max(0,free-lg-rg)',
      '    local target=math.min(usable*0.02,available/2,prevLeft.size.x,nextRight.size.x)',
      '    local lv=prevLeft.at.x+prevLeft.size.x-viewLeft',
      '    local rv=viewRight-nextRight.at.x',
      '    if fullyVisible and (target<2 or (lv>=target-2 and rv>=target-2)) then return true end',
      '    desiredLeft=viewLeft+math.max(0,math.min(free,(free+lg-rg)/2))',
      '  elseif nextRight then',
      '    local rg=math.max(0,nextRight.at.x-right)',
      '    local target=math.min(usable*0.02,nextRight.size.x,math.max(0,free-margin-rg))',
      '    if fullyVisible then',
      '      local delta=math.min(target-(viewRight-nextRight.at.x),left-viewLeft-margin)',
      '      if delta>=4 then moveKeepingFocus(w,delta) end',
      '      return true',
      '    end',
      '    desiredLeft=viewLeft+margin',
      '  elseif prevLeft then',
      '    local lg=math.max(0,left-prevLeft.at.x-prevLeft.size.x)',
      '    local target=math.min(usable*0.02,prevLeft.size.x,math.max(0,free-margin-lg))',
      '    if fullyVisible then',
      '      local delta=math.min(target-(prevLeft.at.x+prevLeft.size.x-viewLeft),viewRight-right-margin)',
      '      if delta>=4 then moveKeepingFocus(w,-delta) end',
      '      return true',
      '    end',
      '    desiredLeft=viewRight-margin-span',
      '  else',
      '    if fullyVisible then return true end',
      '    desiredLeft=viewLeft+free/2',
      '  end',
      '  moveKeepingFocus(w,left-desiredLeft)',
      '  return true',
      'end',
      'local function adapt(w, force)',
      '  if not w or w.floating or w.fullscreen > 0 then return end',
      '  local ws = w.workspace',
      '  if not ws or ws.special or ws.tiled_layout ~= "scrolling" or ws.has_fullscreen then return end',
      '  local l = w.layout',
      '  local col = l and l.column',
      '  if not col or type(col.index) ~= "number" or type(col.width) ~= "number" then return end',
      '  local expanded = force or math.abs(col.width-large)<=0.006 or math.abs(col.width-edge)<=0.006',
      '  local before, after, horizontal = false, false, true',
      '  local neighborWide = false',
      '  local columns = {}',
      '  local mon = w.monitor',
      '  local leftVisible, rightVisible = false, false',
      '  local viewLeft, viewRight, peek',
      '  if mon and mon.position and mon.mode and mon.reserved then',
      '    viewLeft = mon.position.x + mon.reserved.left',
      '    viewRight = mon.position.x + mon.mode.width - mon.reserved.right',
      '    peek = math.max(1, (viewRight-viewLeft)*0.03)',
      '  end',
      '  for _, other in ipairs(ws:get_windows()) do',
      '    local ol = other.layout',
      '    local oc = ol and ol.column',
      '    if other.mapped and oc and type(oc.index) == "number" and oc.index ~= col.index then',
      '      columns[#columns+1]=other',
      '      if oc.index < col.index then before = true else after = true end',
      '      if math.abs(oc.index-col.index)==1 then',
      '        if type(oc.width)=="number" and oc.width>cutoff then neighborWide = true end',
      '        if peek then',
      '          local visible = math.min(other.at.x+other.size.x,viewRight)-math.max(other.at.x,viewLeft)',
      '          if visible>=math.min(peek,other.size.x) then',
      '            if oc.index<col.index then leftVisible=true else rightVisible=true end',
      '          end',
      '        end',
      '      end',
      '      local dx = math.abs(other.at.x + other.size.x/2 - w.at.x - w.size.x/2)',
      '      local dy = math.abs(other.at.y + other.size.y/2 - w.at.y - w.size.y/2)',
      '      if dx < dy then horizontal = false end',
      '    end',
      '  end',
      '  if not expanded then',
      '    if horizontal and keepPair(w,col,columns,viewLeft,viewRight) then return end',
      '    local missingPeek = peek and (not leftVisible or not rightVisible)',
      '    if before and after and horizontal and (neighborWide or missingPeek) and col.width<=cutoff then',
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

  // Debounce real focus/topology changes. Native pixel moves can emit two
  // focus changes (center column, then selected window). Do not recursively
  // re-align the same final window or start competing compositor requests.
  property string adaptiveLastAddress: ""
  property bool adaptiveTopologyDirty: false
  property bool adaptiveSettling: false

  function scheduleAdaptive(topology) {
    if (service.focusMode !== "adaptive" || !service.configureMouseFocus) return
    if (topology) service.adaptiveTopologyDirty = true
    if (service.dragOwner !== null) return
    adaptiveFocusTimer.restart()
  }

  function runAdaptiveFocus() {
    if (service.dragOwner !== null || service.focusMode !== "adaptive" || !service.configureMouseFocus) return
    if (adaptiveProc.running) {
      adaptiveFocusTimer.restart()
      return
    }
    var active = Hyprland.activeToplevel
    var addr = active ? service.normalizedAddress(active.address) : null
    if (!addr) { service.adaptiveLastAddress = ""; service.adaptiveSettling = false; return }
    if (service.adaptiveSettling) {
      service.adaptiveSettling = false
      service.adaptiveLastAddress = addr
      if (!service.adaptiveTopologyDirty) return
    }
    if (!service.adaptiveTopologyDirty && addr === service.adaptiveLastAddress) return
    service.adaptiveLastAddress = addr
    service.adaptiveTopologyDirty = false
    var code = service.adaptiveLua()
      + 'local w = hl.get_active_window(); if w and w.address == "' + addr + '" then adapt(w, false) end'
    adaptiveProc.command = ["hyprctl", "eval", code]
    adaptiveProc.running = true
  }

  Process {
    id: adaptiveProc
    // A delayed check collapses focus events generated by the request itself.
    onExited: (exitCode, exitStatus) => {
      service.adaptiveSettling = true
      if (service.dragOwner === null) adaptiveFocusTimer.restart()
    }
  }

  Timer {
    id: adaptiveFocusTimer
    interval: 120
    repeat: false
    onTriggered: service.runAdaptiveFocus()
  }

  Connections {
    target: Hyprland
    function onActiveToplevelChanged() { service.scheduleAdaptive(false) }
    function onRawEvent(event) {
      // Creation/removal can change neighbors without changing focus.
      if (event.name === "openwindow" || event.name === "closewindow") service.scheduleAdaptive(true)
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
    if (service.dragOwner !== null || dragStepProc.running || adaptiveProc.running || !service.dragGripAvailable(owner.screen)) return
    var active = Hyprland.activeToplevel
    service.dragWorkspaceId = active.workspace.id
    service.dragLastX = x
    service.dragPending = 0
    service.dragOwner = owner
    adaptiveFocusTimer.stop()
    service.adaptiveSettling = false
  }

  function updateDrag(owner, x) {
    if (service.dragOwner !== owner) return
    var delta = service.dragLastX - x
    service.dragLastX = x
    service.dragPending = service.clamp(service.dragPending + delta, -4 * service.dragStep, 4 * service.dragStep)
    service.drainDrag()
  }

  function endDrag(owner) {
    if (service.dragOwner !== owner) return
    service.dragOwner = null
    service.dragPending = 0
    service.dragWorkspaceId = 0
    var active = Hyprland.activeToplevel
    service.adaptiveLastAddress = active ? (service.normalizedAddress(active.address) || "") : ""
    if (service.adaptiveTopologyDirty) service.scheduleAdaptive(true)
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

  // Fixed to the screen, so coordinates do not change as windows scroll.
  // No reserved space, no keyboard focus and no global mouse binding.
  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: dragGrip
      required property var modelData
      screen: modelData
      visible: service.dragOwner === dragGrip || service.dragGripAvailable(modelData)
      anchors { top: true }
      margins.top: 2
      implicitWidth: 96
      implicitHeight: 18
      color: "transparent"
      // Respect the existing top bar's reserved area, but reserve none ourselves.
      exclusiveZone: 0
      WlrLayershell.namespace: "omarchy-window-scroll-grip"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      Rectangle {
        anchors.fill: parent
        radius: height / 2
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
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        preventStealing: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: mouse => service.beginDrag(dragGrip, mouse.x)
        onPositionChanged: mouse => {
          if (pressed) service.updateDrag(dragGrip, mouse.x)
        }
        onReleased: service.endDrag(dragGrip)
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
