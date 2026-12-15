import Quickshell
import QtQuick
import qs

// Icono del dock: click = lanzar/enfocar · click derecho/medio = anclar/desanclar.
// Caller: Dock.qml Repeater. No secrets.
Item {
  id: root
  property var item: ({})
  property bool vertical: false
  property int size: DockService.iconSize

  signal activated()

  width: size
  height: size

  readonly property var entry: DockService.entryFor(item.id)
  readonly property string iconName: entry?.icon || item.cls || item.id || "application-x-executable"
  readonly property string iconSource: {
    const n = String(iconName || "")
    if (n.startsWith("file:")) return n
    if (n.startsWith("/")) return "file://" + n
    return Quickshell.iconPath(n, true) || ""
  }

  Rectangle {
    anchors.fill: parent
    radius: 12
    color: area.containsMouse ? Theme.hover : "transparent"
    Behavior on color { ColorAnimation { duration: Theme.animFast } }
  }

  Image {
    id: ico
    anchors.centerIn: parent
    width: root.size - 8
    height: width
    source: root.iconSource
    sourceSize.width: width * 2
    sourceSize.height: height * 2
    fillMode: Image.PreserveAspectFit
    smooth: true
    asynchronous: true
  }
  Text {
    visible: ico.status !== Image.Ready
    anchors.centerIn: parent
    text: Theme.sym("apps")
    color: Theme.foreground
    font.family: Theme.iconFont
    font.pixelSize: root.size - 14
  }

  Rectangle {
    visible: root.item.running
    anchors {
      horizontalCenter: root.vertical ? undefined : parent.horizontalCenter
      verticalCenter: root.vertical ? parent.verticalCenter : undefined
      bottom: root.vertical ? undefined : parent.bottom
      right: root.vertical ? parent.right : undefined
      bottomMargin: 2
      rightMargin: 2
    }
    width: root.item.pinned ? 5 : 4
    height: width
    radius: width / 2
    color: Theme.accent
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    preventStealing: true
    onClicked: mouse => {
      if (mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton) {
        DockService.togglePin(root.item.id)
        return
      }
      root.activated()
    }
  }
}
