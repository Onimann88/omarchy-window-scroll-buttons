// RAM-only still-image worker for a visible window. Loaded inside its existing
// mapped corner surface, wholly outside that surface's visible area.
import QtQuick
import Quickshell.Wayland

Item {
  id: worker
  property var toplevel: null
  property var savePreview: null
  property var currentSource: null
  property bool busy: false
  property bool grabbing: false
  property int generation: 0

  function finish() {
    generation++
    busy = false
    grabbing = false
    currentSource = null
    timeout.stop()
  }

  function requestFrame() {
    if (busy || !toplevel || !savePreview) return
    var source = toplevel.wayland || toplevel.handle || null
    if (!source) return
    busy = true
    grabbing = false
    generation++
    timeout.restart()
    // Quickshell requests one frame automatically on creation of the context.
    currentSource = source
  }

  function grabFrame() {
    if (!busy || grabbing || !capture.hasContent || !toplevel || !savePreview) return
    var token = generation
    var window = toplevel
    var w = Math.max(1, Math.round(capture.width))
    var h = Math.max(1, Math.round(capture.height))
    grabbing = true
    // grabToImage renders into a bounded in-memory image, not a file.
    var accepted = capture.grabToImage(function(result) {
      if (token !== worker.generation || !worker.busy) return
      try {
        if (result && result.url && worker.toplevel === window && worker.savePreview)
          worker.savePreview(window, result)
      } finally {
        worker.finish()
      }
    }, Qt.size(w, h))
    if (!accepted) finish()
  }

  ScreencopyView {
    id: capture
    captureSource: worker.currentSource
    constraintSize: Qt.size(480, 360)
    live: false
    paintCursor: false
    // Remain a renderable item for grabToImage; parent Loader is off-surface.
    onHasContentChanged: if (hasContent) Qt.callLater(worker.grabFrame)
    onStopped: worker.finish()
  }

  // First request after the corner surface becomes available, then occasional
  // refreshes only while visible. No persistent live stream.
  Timer {
    interval: 180
    running: worker.toplevel !== null && worker.savePreview !== null
    repeat: false
    onTriggered: worker.requestFrame()
  }

  Timer {
    interval: 3000
    running: worker.toplevel !== null && worker.savePreview !== null
    repeat: true
    onTriggered: worker.requestFrame()
  }

  Timer {
    id: timeout
    interval: 1500
    repeat: false
    onTriggered: worker.finish()
  }
}
