import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts

// Cuadro flotante, encima de cualquier ventana. No reserva espacio del escritorio.
// shell.qml lo instancia. Lee MicToUp.voice* del estado del backend.
Scope {
  id: root
  readonly property bool on: MicToUp.whisperEnabled && MicToUp.voiceOn && MicToUp.earOpen
  readonly property string timing: {
    const s = MicToUp.voiceSttMs
    if (!s) return ""
    const a = (MicToUp.voiceAudioMs / 1000).toFixed(1)
    const t = (s / 1000).toFixed(1)
    return a + " s de audio · " + t + " s en transcribir"
  }
  property real shown: on ? 1 : 0
  Behavior on shown { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
  readonly property var targetScreen: Quickshell.screens.find(s => Hyprland.focusedMonitor && s.name === Hyprland.focusedMonitor.name) ?? Quickshell.screens[0]
  property real tick: 0
  readonly property string title: MicToUp.voicePhase === "oyendo" ? "Escuchando" : (MicToUp.voicePhase === "oido" ? "Oído" : (MicToUp.voicePhase === "listo" ? "Listo" : "Haciendo"))

  Timer {
    interval: 40
    running: root.on || root.shown > 0.02
    repeat: true
    onTriggered: root.tick += 0.28
  }

  PanelWindow {
    id: win
    screen: root.targetScreen
    visible: root.shown > 0.02
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    margins.bottom: BarConfig.isBottom ? Theme.barH + 28 : 28
    exclusiveZone: -1
    implicitWidth: card.width
    implicitHeight: card.height + 24
    color: "transparent"
    mask: Region { item: card }
    WlrLayershell.namespace: "quickshell-voice"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
      id: card
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      width: 420
      implicitHeight: col.implicitHeight + 28
      height: implicitHeight
      radius: 22
      color: Theme.glassPopup
      border.width: Theme.borderWidth
      border.color: Theme.glassEdge
      opacity: root.shown
      scale: 0.96 + 0.04 * root.shown
      transform: Translate { y: (1 - root.shown) * 16 }

      ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16
        spacing: 8

        RowLayout {
          Layout.fillWidth: true
          spacing: 8
          Rectangle { width: 8; height: 8; radius: 4; color: Theme.accent }
          Text {
            text: root.title
            color: Theme.foreground
            font.family: Theme.fontSans
            font.pixelSize: 15
            font.weight: Font.DemiBold
          }
          Item { Layout.fillWidth: true }
          Rectangle {
            Layout.preferredWidth: hideLabel.implicitWidth + 16
            Layout.preferredHeight: 24
            radius: 12
            color: hideArea.containsMouse ? Theme.hover : Qt.alpha(Theme.foreground, 0.08)
            Text {
              id: hideLabel
              anchors.centerIn: parent
              text: "Ocultar"
              color: Theme.foreground
              font.family: Theme.fontSans
              font.pixelSize: 12
              font.weight: Font.DemiBold
            }
            MouseArea {
              id: hideArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: MicToUp.setEarOpen(false)
            }
          }
        }

        Text {
          visible: MicToUp.voicePhrase !== "" && MicToUp.voicePhase !== "oido"
          text: "“" + MicToUp.voicePhrase + "”"
          color: Qt.alpha(Theme.foreground, 0.7)
          font.family: Theme.fontSans
          font.pixelSize: 13
          wrapMode: Text.WordWrap
          Layout.fillWidth: true
        }

        ColumnLayout {
          Layout.fillWidth: true
          visible: MicToUp.voiceLines.length > 0
          spacing: 3
          Repeater {
            model: MicToUp.voiceLines
            delegate: Text {
              required property string modelData
              Layout.fillWidth: true
              text: modelData
              color: Qt.alpha(Theme.foreground, 0.78)
              font.family: Theme.fontSans
              font.pixelSize: 13
              wrapMode: Text.WordWrap
            }
          }
        }

        Row {
          Layout.fillWidth: true
          Layout.preferredHeight: 28
          spacing: 3
          Repeater {
            model: 28
            Rectangle {
              required property int index
              width: 6
              radius: 3
              color: Theme.accent
              property real amp: {
                const wave = Math.abs(Math.sin(root.tick + index * 0.4))
                const base = MicToUp.voicePhase === "oyendo" ? MicToUp.voiceLevel : Math.max(0.22, MicToUp.voiceLevel)
                return 4 + 22 * base * (0.3 + 0.7 * wave)
              }
              height: amp
              y: (28 - height) / 2
            }
          }
        }

        Text {
          text: MicToUp.voiceDetail
          color: Theme.foreground
          font.family: Theme.fontSans
          font.pixelSize: 14
          wrapMode: Text.WordWrap
          Layout.fillWidth: true
        }

        Text {
          visible: root.timing !== ""
          text: root.timing
          color: Qt.alpha(Theme.foreground, 0.55)
          font.family: Theme.fontSans
          font.pixelSize: 12
          Layout.fillWidth: true
        }
      }
    }
  }
}
