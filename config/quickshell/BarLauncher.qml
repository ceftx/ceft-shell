import Quickshell
import QtQuick

// Módulo "launcher": logo de Arch circular; click abre el launcher propio.
Item {
  property bool vertical: false
  implicitWidth: Theme.barH - 12
  implicitHeight: Theme.barH - 12

  HoverHandler { id: logoHover }

  Rectangle {
    anchors.fill: parent
    radius: width / 2
    color: logoHover.hovered ? Theme.hover : Theme.islandBg
    border.width: 1
    border.color: logoHover.hovered ? Theme.accent : Theme.islandEdge
    Behavior on color { ColorAnimation { duration: Theme.animFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
  }
  BarText {
    anchors.centerIn: parent
    text: ""   // logo Arch
    font.family: Theme.font
    font.pixelSize: 17
    color: Theme.accent
    pill: false
  }
  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: Quickshell.execDetached(["sh", "-c", "qs ipc call launcher toggle"])
  }
}
