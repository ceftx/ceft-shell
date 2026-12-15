import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import qs

// Dock flotante: cápsula en el borde con apps ancladas + abiertas.
// Con apps en el entorno visible: se colapsa (exclusiveZone 0 → apps a todo el alto).
// Entorno vacío: el dock queda fijo, aunque haya apps en otros escritorios.
// Caller: shell.qml Variants. Schema: dock.json. User: apps full height / dock fijo vacío.
Scope {
  id: root
  property var screen: null
  readonly property string screenName: screen?.name ?? ""
  // El dock de esta pantalla mira solo el entorno que está mostrando.
  readonly property var hyprMon: Hyprland.monitors.values.find(m => m.name === screenName) ?? null
  readonly property int activeWs: hyprMon && hyprMon.activeWorkspace ? hyprMon.activeWorkspace.id : -1
  readonly property bool workspaceBusy: {
    const list = Hyprland.toplevels.values
    const ws = activeWs
    if (ws <= 0 || !list) return false
    for (let i = 0; i < list.length; i++) {
      const o = list[i].lastIpcObject
      if (!o || o.mapped === false) continue
      if (DockService.workspaceId(o) === ws) return true
    }
    return false
  }
  readonly property bool shouldHide: DockService.autohide && workspaceBusy

  // Recrear la superficie al cambiar shouldHide: Hyprland a veces no suelta `reserved`
  // si solo se cambia exclusiveZone de N → 0 en la misma layer surface.
  Loader {
    id: loader
    active: DockService.enabled
    property string key: [
      DockService.enabled ? "on" : "off",
      root.shouldHide ? "hide" : "show",
      DockService.edge,
      DockService.autohide ? "auto" : "pin"
    ].join(":")
    onKeyChanged: {
      if (!DockService.enabled) { active = false; return }
      active = false
      Qt.callLater(() => { loader.active = DockService.enabled })
    }
    sourceComponent: dockComp
  }

  Component {
    id: dockComp
    PanelWindow {
      id: win
      screen: root.screen
      visible: true
      color: "transparent"
      exclusiveZone: root.shouldHide ? 0 : (DockService.margin + DockService.thickness)
      WlrLayershell.namespace: "quickshell-dock"
      WlrLayershell.layer: WlrLayer.Top

      anchors {
        left: DockService.edge !== "right"
        right: DockService.edge !== "left"
        top: DockService.edge !== "bottom"
        bottom: true
      }

      readonly property var box: DockService.box(width, height)
      readonly property bool vertical: DockService.vertical
      readonly property int stripPx: 4
      readonly property bool hideMode: root.shouldHide

      property bool peeked: false
      readonly property bool out: !hideMode || peeked
      property real slide: out ? 0 : 1
      Behavior on slide { NumberAnimation { duration: Theme.animSlow; easing.type: Easing.OutCubic } }

      readonly property real hideX: DockService.edge === "left" ? -(DockService.thickness + DockService.margin)
        : DockService.edge === "right" ? (DockService.thickness + DockService.margin) : 0
      readonly property real hideY: DockService.edge === "bottom" ? (DockService.thickness + DockService.margin) : 0

      readonly property bool collapsed: hideMode && !out
      implicitWidth: vertical
        ? (collapsed ? stripPx : DockService.thickness + DockService.margin * 2)
        : 0
      implicitHeight: vertical
        ? 0
        : (collapsed ? stripPx : DockService.thickness + DockService.margin * 2)

      // La máscara es toda la ventana del dock (4 px colapsada, banda al asomarse),
      // así el puntero en el borde no pierde el hover cuando crece la cápsula.
      Item {
        id: sensors
        anchors.fill: parent
        HoverHandler {
          id: bandHover
          onHoveredChanged: {
            if (hovered) { win.peeked = true; retract.stop() }
            else retract.restart()
          }
        }
      }
      mask: Region { item: sensors }

      Timer {
        id: retract
        interval: 450
        onTriggered: if (!bandHover.hovered && !capHover.hovered) win.peeked = false
      }

      Rectangle {
        id: capsule
        x: win.box.x + win.slide * win.hideX
        y: win.box.y + win.slide * win.hideY
        width: Math.max(win.box.w, DockService.pad * 2 + DockService.iconSize)
        height: Math.max(win.box.h, DockService.pad * 2 + DockService.iconSize)
        radius: Math.min(width, height) / 2
        color: Theme.islandBg
        border.width: Theme.borderWidth
        border.color: Theme.islandEdge

        HoverHandler {
          id: capHover
          onHoveredChanged: {
            if (hovered) { win.peeked = true; retract.stop() }
            else retract.restart()
          }
        }

        Grid {
          anchors.centerIn: parent
          columns: win.vertical ? 1 : 100
          rows: win.vertical ? 100 : 1
          columnSpacing: DockService.gap
          rowSpacing: DockService.gap

          Item {
            visible: DockService.hasLauncher
            width: DockService.iconSize
            height: DockService.iconSize
            Rectangle {
              anchors.fill: parent
              radius: 12
              color: lma.containsMouse ? Theme.hover : "transparent"
            }
            Text {
              anchors.centerIn: parent
              text: Theme.sym("apps")
              color: Theme.accent
              font.family: Theme.iconFont
              font.pixelSize: DockService.iconSize - 14
            }
            MouseArea {
              id: lma
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              preventStealing: true
              onClicked: Quickshell.execDetached(["sh", "-c", "qs ipc call launcher toggle"])
            }
          }

          Repeater {
            model: DockService.items
            DockItem {
              required property var modelData
              item: modelData
              vertical: win.vertical
              size: DockService.iconSize
              onActivated: DockService.activate(modelData)
            }
          }
        }
      }
    }
  }
}
