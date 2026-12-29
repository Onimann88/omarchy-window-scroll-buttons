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

  screen: targetScreen
  visible: targetScreen !== null
  anchors { left: true; right: true; top: true; bottom: true }
  exclusiveZone: 0
  WlrLayershell.namespace: "omarchy-window-scroll-overview"
  WlrLayershell.layer: WlrLayer.Overlay
  // Mouse-only: leave keyboard focus and the selected app alone until selection.
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  color: Qt.rgba(Color.background.r, Color.background.g, Color.background.b, 0.96)

  Item {
    id: contents
    anchors.fill: parent

    // Clicking an empty area or right-clicking anywhere cancels the overview.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: overview.dismiss()
    }

    Text {
      id: heading
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: parent.top
      anchors.topMargin: 18
      color: Color.foreground
      font.pixelSize: 20
      font.bold: true
      text: "Window overview"
    }

    Item {
      id: gallery
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: heading.bottom
      anchors.bottom: parent.bottom
      anchors.margins: 24
      anchors.bottomMargin: 38

      readonly property int count: overview.entries.length
      readonly property int columnCount: Math.max(1, Math.min(count,
        Math.ceil(Math.sqrt(count * Math.max(1, width) / Math.max(1, height) / 1.65))))
      readonly property int rowCount: Math.max(1, Math.ceil(count / columnCount))
      readonly property int gap: 12
      readonly property real cardWidth: Math.max(1, Math.min(540, (width - (columnCount - 1) * gap) / columnCount))
      readonly property real cardHeight: Math.max(1, Math.min(360, (height - (rowCount - 1) * gap) / rowCount))

      Grid {
        anchors.centerIn: parent
        columns: gallery.columnCount
        spacing: gallery.gap

        Repeater {
          model: overview.entries

          Rectangle {
            id: card
            required property var modelData
            width: gallery.cardWidth
            height: gallery.cardHeight
            radius: 8
            color: Color.background
            border.width: 2
            border.color: pointer.containsMouse || modelData.selected ? Color.accent : Color.muted
            clip: true

            Item {
              id: previewArea
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.bottom: titleBar.top
              anchors.margins: 6
              clip: true

              Text {
                anchors.centerIn: parent
                width: Math.max(1, parent.width - 16)
                visible: !preview.hasContent
                color: Color.muted
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: card.modelData.app || card.modelData.title
                font.pixelSize: 14
              }

              ScreencopyView {
                id: preview
                anchors.centerIn: parent
                constraintSize: Qt.size(Math.max(1, parent.width), Math.max(1, parent.height))
                captureSource: {
                  var w = card.modelData.toplevel
                  return w ? (w.wayland || w.handle || null) : null
                }
                live: false
                paintCursor: false
                visible: hasContent
                // Only capture while the overview exists. Nothing is written to disk.
                Component.onCompleted: if (captureSource) captureFrame()
              }
            }

            Rectangle {
              id: titleBar
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              height: Math.min(32, Math.max(16, card.height / 4))
              color: Color.background
              Text {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: Text.AlignVCenter
                text: card.modelData.title
                elide: Text.ElideRight
                color: Color.foreground
                font.pixelSize: 13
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
