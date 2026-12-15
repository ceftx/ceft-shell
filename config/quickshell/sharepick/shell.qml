import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick

// Selector de compartir (monitor / ventana / espacio / región) para el portal de Hyprland.
// Caller: bin/ceft-share-picker ejecuta `qs -p` este directorio. No lo instancia shell.qml.
// No existe otro picker en el repo (el del sistema es /usr/bin/hyprland-share-picker).
// Escribe CEFT_SHARE_RESULT: [SELECTION][r]/screen:|window:|workspace-id:|region:
// Lee XDPH_WINDOW_SHARING_LIST, theme.json y hyprctl workspaces. No toca secretos.
// User: "podemos hacer nuestra propia implementacion de esta pantalla del sistema? con quick shell?"
ShellRoot {
  id: root
  property var theme: ({})
  readonly property color bg: theme.background || "#1a1b26"
  readonly property color fg: theme.foreground || "#a9b1d6"
  readonly property color accent: theme.accent || "#7aa2f7"
  readonly property color surface: theme.surface || "#24283b"
  readonly property bool allowToken: Quickshell.env("CEFT_SHARE_ALLOW_TOKEN") === "1"
  property bool remember: true
  property string tab: "screen"
  property int index: 0
  property var windows: []
  property var spaces: []

  FileView {
    path: Quickshell.env("HOME") + "/.config/ceft-shell/theme.json"
    onLoaded: { try { root.theme = JSON.parse(text()) } catch (e) {} }
  }
  FileView {
    id: resultFile
    path: Quickshell.env("CEFT_SHARE_RESULT")
  }

  function parseWindows(raw) {
    const out = []
    if (!raw) return out
    for (const chunk of String(raw).split("[HA>]")) {
      if (chunk.trim() === "") continue
      const hc = chunk.split("[HC>]")
      const id = (hc[0] || "").trim()
      const rest = hc[1] || ""
      const ht = rest.split("[HT>]")
      const klass = ht[0] || ""
      const title = (ht[1] || "").split("[HE>]")[0] || klass || id
      if (id !== "") out.push({ id: id, title: title, klass: klass })
    }
    return out
  }

  readonly property var rows: {
    if (tab === "window")
      return windows.map(w => ({ id: w.id, label: (w.klass ? w.klass + "  ·  " : "") + w.title, kind: "window" }))
    if (tab === "space")
      return spaces.map(w => ({ id: String(w.id), label: w.name || ("Espacio " + w.id), kind: "workspace-id" }))
    if (tab === "region")
      return [{ id: "region", label: "Elegir un área de la pantalla", kind: "region" }]
    return Quickshell.screens.map(s => ({ id: s.name, label: s.name + "  ·  " + s.width + "×" + s.height, kind: "screen" }))
  }

  function finish(kind, value) {
    if (!value) { Qt.quit(); return }
    const token = (allowToken && remember) ? "r" : ""
    resultFile.setText("[SELECTION]" + token + "/" + kind + ":" + value + "\n")
    quitTimer.start()
  }
  function accept() {
    const row = rows[Math.min(index, Math.max(0, rows.length - 1))]
    if (!row) { Qt.quit(); return }
    if (row.kind === "region") { card.visible = false; regionProc.running = true; return }
    finish(row.kind, row.id)
  }

  Component.onCompleted: root.windows = parseWindows(Quickshell.env("XDPH_WINDOW_SHARING_LIST"))
  Process {
    command: ["hyprctl", "workspaces", "-j"]
    running: true
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const list = JSON.parse(text)
          root.spaces = list.filter(w => w.id > 0).sort((a, b) => a.id - b.id)
        } catch (e) {}
      }
    }
  }
  Process {
    id: regionProc
    command: ["slurp", "-f", "%o@%x,%y,%w,%h"]
    stdout: StdioCollector {
      onStreamFinished: {
        const s = text.trim()
        if (s !== "") root.finish("region", s)
        else card.visible = true
      }
    }
  }
  Timer { id: quitTimer; interval: 60; onTriggered: Qt.quit() }

  PanelWindow {
    id: card
    color: "transparent"
    exclusiveZone: -1
    implicitWidth: 560
    implicitHeight: box.implicitHeight
    WlrLayershell.namespace: "quickshell-sharepick"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    anchors { top: true; bottom: true; left: true; right: true }
    margins {
      top: Math.max(0, (screen.height - box.implicitHeight) / 2)
      bottom: Math.max(0, (screen.height - box.implicitHeight) / 2)
      left: Math.max(0, (screen.width - 560) / 2)
      right: Math.max(0, (screen.width - 560) / 2)
    }

    Rectangle {
      id: box
      anchors.fill: parent
      radius: 16
      color: root.bg
      border.width: 1
      border.color: Qt.alpha(root.fg, 0.14)
      implicitHeight: body.implicitHeight + 28

      Column {
        id: body
        anchors { fill: parent; margins: 14 }
        spacing: 12

        Text { text: "Compartir"; color: root.fg; font.pixelSize: 18; font.bold: true }
        Text {
          text: "Un clic comparte. Con «Recordar», esta app no vuelve a pedir la pantalla."
          color: Qt.alpha(root.fg, 0.7)
          font.pixelSize: 12
          width: parent.width
          wrapMode: Text.WordWrap
        }

        Row {
          spacing: 6
          Repeater {
            model: [
              { id: "screen", l: "Monitor" },
              { id: "window", l: "Ventana" },
              { id: "space", l: "Espacio" },
              { id: "region", l: "Región" }
            ]
            Rectangle {
              required property var modelData
              width: tabLabel.implicitWidth + 22
              height: 30
              radius: 15
              color: root.tab === modelData.id ? root.accent : Qt.alpha(root.fg, 0.08)
              Text {
                id: tabLabel
                anchors.centerIn: parent
                text: modelData.l
                color: root.tab === modelData.id ? root.bg : root.fg
                font.pixelSize: 13
                font.bold: root.tab === modelData.id
              }
              MouseArea {
                anchors.fill: parent
                onClicked: { root.tab = modelData.id; root.index = 0 }
              }
            }
          }
        }

        Column {
          width: parent.width
          spacing: 4
          Text {
            visible: root.rows.length === 0
            text: root.tab === "window" ? "No hay ventanas para compartir." : "Nada para mostrar."
            color: Qt.alpha(root.fg, 0.6)
            font.pixelSize: 13
          }
          Repeater {
            model: root.rows
            Rectangle {
              required property var modelData
              required property int index
              width: parent.width
              height: 40
              radius: 10
              color: index === root.index ? root.accent : (hit.containsMouse ? Qt.alpha(root.fg, 0.08) : root.surface)
              Text {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 12 }
                text: modelData.label
                color: index === root.index ? root.bg : root.fg
                font.pixelSize: 13
                elide: Text.ElideRight
              }
              MouseArea {
                id: hit
                anchors.fill: parent
                hoverEnabled: true
                onEntered: root.index = index
                onClicked: { root.index = index; root.accept() }
              }
            }
          }
        }

        Row {
          spacing: 8
          Rectangle {
            visible: root.allowToken
            width: 18; height: 18; radius: 4
            anchors.verticalCenter: parent.verticalCenter
            color: root.remember ? root.accent : "transparent"
            border.width: 1
            border.color: root.remember ? root.accent : Qt.alpha(root.fg, 0.4)
            MouseArea { anchors.fill: parent; onClicked: root.remember = !root.remember }
          }
          Text {
            visible: root.allowToken
            text: "Recordar para esta aplicación"
            color: root.fg
            font.pixelSize: 13
            anchors.verticalCenter: parent.verticalCenter
          }
          Item { width: Math.max(0, 532 - rememberLabel.implicitWidth - 220); height: 1 }
          Rectangle {
            width: cancelT.implicitWidth + 22
            height: 32
            radius: 16
            color: Qt.alpha(root.fg, 0.08)
            Text { id: cancelT; anchors.centerIn: parent; text: "Cancelar"; color: root.fg; font.pixelSize: 13 }
            MouseArea { anchors.fill: parent; onClicked: Qt.quit() }
          }
          Rectangle {
            width: shareT.implicitWidth + 22
            height: 32
            radius: 16
            color: root.accent
            Text { id: shareT; anchors.centerIn: parent; text: "Compartir"; color: root.bg; font.pixelSize: 13; font.bold: true }
            MouseArea { anchors.fill: parent; onClicked: root.accept() }
          }
        }
        Text { id: rememberLabel; visible: false; text: "Recordar para esta aplicación" }
      }
    }

    Keys.onEscapePressed: Qt.quit()
    Keys.onReturnPressed: root.accept()
    Keys.onEnterPressed: root.accept()
    Keys.onUpPressed: root.index = Math.max(0, root.index - 1)
    Keys.onDownPressed: root.index = Math.min(Math.max(0, root.rows.length - 1), root.index + 1)
  }
}
