// Window Scroll Buttons — independent, on-demand window preview grid.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons

PanelWindow {
  id: overview

  required property var targetScreen
  required property var entries
  required property int rightInset
  required property var dismiss
  required property var selectWindow
  required property var requestCloseWindow

  screen: targetScreen
  visible: targetScreen !== null
  anchors { left: true; right: true; top: true; bottom: true }
  exclusiveZone: 0
  WlrLayershell.namespace: "omarchy-window-scroll-overview"
  WlrLayershell.layer: WlrLayer.Overlay
  // Mouse-only: leave keyboard focus and the selected app alone until selection.
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  color: Qt.rgba(Color.background.r, Color.background.g, Color.background.b, 1)

  // Find the arrangement with the largest common preview height, preserving
  // each window's aspect ratio. Center incomplete rows instead of leaving holes.
  function layoutTiles(entries, availableWidth, availableHeight) {
    var n = entries.length
    if (!n || availableWidth <= 0 || availableHeight <= 0) return []
    var ratios = entries.map(function(e) {
      var aspect = Number(e.aspect)
      return isFinite(aspect) && aspect > 0 ? Math.max(0.1, Math.min(10, aspect)) : 1.5
    })
    var gap = Math.max(2, Math.min(18, Math.floor(Math.min(availableWidth, availableHeight) / (n * 2))))
    var pad = 3
    var bestCols = 1
    var bestHeight = 0
    for (var cols = 1; cols <= n; cols++) {
      var rows = Math.ceil(n / cols)
      var h = (availableHeight - (rows - 1) * gap - rows * pad * 2) / rows
      for (var start = 0; start < n; start += cols) {
        var count = Math.min(cols, n - start)
        var sum = 0
        for (var j = 0; j < count; j++) sum += ratios[start + j]
        h = Math.min(h, (availableWidth - (count - 1) * gap - count * pad * 2) / sum)
      }
      if (h > bestHeight) { bestHeight = h; bestCols = cols }
    }
    var innerHeight = Math.max(1, Math.floor(bestHeight))
    var cardHeight = innerHeight + pad * 2
    var rowCount = Math.ceil(n / bestCols)
    var y = (availableHeight - rowCount * cardHeight - (rowCount - 1) * gap) / 2
    var tiles = []
    for (var start = 0; start < n; start += bestCols) {
      var count = Math.min(bestCols, n - start)
      var rowWidth = (count - 1) * gap
      for (var j = 0; j < count; j++) rowWidth += Math.floor(innerHeight * ratios[start + j]) + pad * 2
      var x = (availableWidth - rowWidth) / 2
      for (var j = 0; j < count; j++) {
        var cardWidth = Math.floor(innerHeight * ratios[start + j]) + pad * 2
        tiles.push({ x: x, y: y, width: cardWidth, height: cardHeight })
        x += cardWidth + gap
      }
      y += cardHeight + gap
    }
    return tiles
  }

  Item {
    id: contents
    anchors.fill: parent

    // Clicking an empty area or right-clicking anywhere cancels the overview.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: overview.dismiss()
    }

    Item {
      id: gallery
      anchors.fill: parent
      anchors.margins: 24
      anchors.bottomMargin: 38
      readonly property var tiles: overview.layoutTiles(overview.entries, width, height)

      Repeater {
        model: overview.entries

        Rectangle {
          id: card
          required property var modelData
          required property int index
          readonly property var tileGeometry: gallery.tiles[index] || ({x: 0, y: 0, width: 1, height: 1})
          x: tileGeometry.x
          y: tileGeometry.y
          width: tileGeometry.width
          height: tileGeometry.height
          radius: 5
          color: Qt.rgba(Color.background.r, Color.background.g, Color.background.b, 1)
          border.width: 2
          border.color: pointer.containsMouse || closePointer.containsMouse || modelData.selected ? Color.accent : Color.muted
          clip: true

          Item {
            id: previewArea
            anchors.fill: parent
            anchors.margins: 3
            clip: true

            // No title bar: use the app/title only when a capture is unavailable.
            Text {
              anchors.centerIn: parent
              width: Math.max(1, parent.width - 16)
              visible: !preview.hasContent && cachedImage.status !== Image.Ready
              color: Color.muted
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
              text: card.modelData.app || card.modelData.title
              font.pixelSize: 14
            }

            Image {
              id: cachedImage
              anchors.fill: parent
              source: card.modelData.cachedPreview ? card.modelData.cachedPreview.url : ""
              fillMode: Image.PreserveAspectFit
              cache: false
              visible: !preview.hasContent && status === Image.Ready
            }

            ScreencopyView {
              id: preview
              anchors.centerIn: parent
              constraintSize: Qt.size(Math.max(1, parent.width), Math.max(1, parent.height))
              captureSource: {
                var w = card.modelData.toplevel
                // Hyprland 0.57.2 never completes a window capture fully offscreen.
                // Use the last cached frame rather than requesting an impossible capture.
                return card.modelData.onScreen && w ? (w.wayland || w.handle || null) : null
              }
              live: false
              paintCursor: false
              visible: hasContent
              // Setting captureSource automatically requests the first frame.
            }
          }

          MouseArea {
            id: pointer
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
              if (mouse.button === Qt.RightButton) overview.dismiss()
              else overview.selectWindow(card.modelData.address)
            }
          }

          Rectangle {
            id: closeButton
            z: 2
            width: Math.min(28, Math.max(16, card.width - 8), Math.max(16, card.height - 8))
            height: width
            radius: width / 2
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 5
            color: closePointer.containsMouse || closePointer.pressed
              ? Color.accent : Qt.rgba(Color.background.r, Color.background.g, Color.background.b, 1)
            border.width: 1
            border.color: Color.accent
            Text {
              anchors.centerIn: parent
              text: "×"
              font.pixelSize: parent.width * 0.72
              font.bold: true
              color: closePointer.containsMouse || closePointer.pressed ? Color.background : Color.foreground
            }
            MouseArea {
              id: closePointer
              anchors.fill: parent
              acceptedButtons: Qt.LeftButton
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: overview.requestCloseWindow(card.modelData.address)
            }
          }
        }
      }
    }

    // The usual grip is underneath this overlay. Mirror its position so another
    // right click closes the overview immediately; the overlay never retile apps.
    Rectangle {
      width: 96
      height: 18
      radius: 9
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.rightMargin: overview.rightInset
      anchors.bottomMargin: 2
      color: Color.background
      border.width: 1
      border.color: Color.accent
      Text {
        anchors.centerIn: parent
        text: "‹  ···  ›"
        color: Color.foreground
        font.pixelSize: 13
        font.bold: true
      }
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: overview.dismiss()
      }
    }
  }
}
