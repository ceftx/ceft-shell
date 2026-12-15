import Quickshell
import Quickshell.Services.Mpris
import QtQuick
import qs
import qs.desktop
import qs.services

// Cápsula central tipo Dynamic Island: reloj + actividades; se expande para glance/OSD/notif.
Item {
  id: root
  required property var barWindow
  property bool vertical: false
  property bool bare: false  // true dentro de banda capsule/centro: sin cápsula propia

  readonly property var players: Mpris.players.values
  readonly property var player: {
    for (let i = 0; i < players.length; i++) if (players[i].isPlaying) return players[i]
    return players.length > 0 ? players[0] : null
  }
  readonly property bool hasMedia: IslandState.showActivities && player !== null && (player.trackTitle !== "" || player.isPlaying)
  readonly property bool hasPrivacy: IslandState.showActivities && Privacy.any
  // No usar `layer`: es propiedad final de Item (GPU).
  readonly property string islandLayer: IslandState.layer

  readonly property real restW: Math.max(118, timeRow.implicitWidth + (hasMedia || hasPrivacy ? 52 : 16))
  readonly property real expandW: islandLayer === "osd" ? 220 : islandLayer === "notification" ? 280 : 260
  readonly property real restH: Theme.barH - 12
  readonly property real expandH: islandLayer === "notification" ? 72 : 56

  implicitWidth: vertical ? Math.min(Theme.barW - 12, 40) : (IslandState.expanded ? expandW : restW)
  implicitHeight: vertical ? (vCol.implicitHeight) : (IslandState.expanded ? expandH : restH)
  Behavior on implicitWidth { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
  Behavior on implicitHeight { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }

  readonly property bool hasTz: Theme.clockTimezone !== ""
  readonly property bool showDual: !vertical && Theme.clockDual && hasTz
  readonly property string primaryTz: showDual ? "" : Theme.clockTimezone
  readonly property bool notch: !bare && !vertical && BarConfig.islandAttached
  readonly property real pillR: Math.min(Math.max(width, 1), Math.max(height, 1)) / 2
  TzClock { id: primary; timezone: root.primaryTz }
  TzClock { id: secondary; timezone: showDual ? Theme.clockTimezone : ""; visible: showDual }

  Rectangle {
    id: capsule
    anchors.fill: parent
    color: "transparent"
    radius: 0
    border.width: 0

    Rectangle {
      anchors.fill: parent
      z: -1
      visible: !root.bare
      // Capa propia: el borde curvo del tamaño anterior no queda cortando el fondo.
      layer.enabled: !root.bare
      layer.smooth: true
      color: Theme.islandBg
      topLeftRadius: root.notch && !BarConfig.isBottom ? 0 : root.pillR
      topRightRadius: root.notch && !BarConfig.isBottom ? 0 : root.pillR
      bottomLeftRadius: root.notch && BarConfig.isBottom ? 0 : root.pillR
      bottomRightRadius: root.notch && BarConfig.isBottom ? 0 : root.pillR
      border.width: root.notch ? 0 : Theme.borderWidth
      border.color: Theme.islandEdge
    }

    Row {
      id: timeRow
      visible: !root.vertical && root.islandLayer === "rest"
      anchors.centerIn: parent
      spacing: 10
      Row {
        spacing: 6
        Text {
          text: primary.timeText
          color: Theme.foreground
          font.family: Theme.font; font.pixelSize: Theme.fontBase + 1; font.bold: true
          anchors.verticalCenter: parent.verticalCenter
        }
        Text {
          visible: root.showDual
          text: secondary.timeText
          color: Theme.barText
          font.family: Theme.font; font.pixelSize: Theme.fontBase; font.weight: Font.DemiBold
          anchors.verticalCenter: parent.verticalCenter
        }
      }
      Text {
        visible: root.hasMedia
        text: Theme.sym(root.player && root.player.isPlaying ? "music_note" : "pause")
        color: Theme.accent
        font.family: Theme.iconFont; font.pixelSize: 18
        anchors.verticalCenter: parent.verticalCenter
      }
      Row {
        visible: root.hasPrivacy
        spacing: 2
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
          model: [
            { on: Privacy.mic, ic: "mic" },
            { on: Privacy.camera, ic: "videocam" },
            { on: Privacy.screen, ic: "screen_share" }
          ]
          Text {
            required property var modelData
            visible: modelData.on
            text: Theme.sym(modelData.ic)
            color: Theme.active
            font.family: Theme.iconFont; font.pixelSize: 15
          }
        }
      }
    }

    Column {
      id: vCol
      visible: root.vertical && root.islandLayer === "rest"
      anchors.centerIn: parent
      spacing: 2
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: primary.hh
        color: Theme.foreground
        font.family: Theme.font; font.pixelSize: Theme.fontBase + 1; font.bold: true
      }
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: primary.mm
        color: Theme.foreground
        font.family: Theme.font; font.pixelSize: Theme.fontBase + 1; font.bold: true
      }
      Text {
        visible: root.hasMedia || root.hasPrivacy
        anchors.horizontalCenter: parent.horizontalCenter
        text: Theme.sym(root.hasMedia ? "music_note" : "shield")
        color: Theme.accent
        font.family: Theme.iconFont; font.pixelSize: 14
      }
    }

    Column {
      visible: !root.vertical && root.islandLayer === "summary"
      anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 16 }
      spacing: 2
      Text {
        width: parent.width
        text: root.hasMedia
          ? ([root.player.trackTitle || "Sin título", root.player.trackArtist].filter(s => s).join(" · "))
          : (root.hasPrivacy ? "Privacidad en uso" : primary.timeText)
        elide: Text.ElideRight
        color: Theme.foreground
        font.family: Theme.fontSans; font.pixelSize: Theme.fontBase; font.weight: Font.DemiBold
      }
      Text {
        visible: root.hasMedia || root.hasPrivacy
        width: parent.width
        text: root.hasMedia
          ? (root.player.isPlaying ? "Reproduciendo · click pausa" : "En pausa · click play")
          : [Privacy.mic && "mic", Privacy.camera && "cámara", Privacy.screen && "pantalla"].filter(Boolean).join(" · ")
        elide: Text.ElideRight
        color: Theme.barText
        font.family: Theme.fontSans; font.pixelSize: Theme.fontSmall
      }
    }

    Row {
      visible: !root.vertical && root.islandLayer === "osd"
      anchors.centerIn: parent
      spacing: 12
      Text {
        text: Theme.sym(
          IslandState.osdKind === "brightness" ? "brightness_6"
            : IslandState.osdKind === "mic" ? (IslandState.osdMuted ? "mic_off" : "mic")
            : (IslandState.osdMuted ? "volume_off" : IslandState.osdValue > 0.66 ? "volume_up" : IslandState.osdValue > 0 ? "volume_down" : "volume_mute")
        )
        color: IslandState.osdMuted ? Theme.active : Theme.accent
        font.family: Theme.iconFont; font.pixelSize: 22
        anchors.verticalCenter: parent.verticalCenter
      }
      Rectangle {
        width: 120; height: 6; radius: 3
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.alpha(Theme.foreground, 0.15)
        Rectangle {
          width: parent.width * Math.min(1, Math.max(0, IslandState.osdValue))
          height: parent.height; radius: 3
          color: IslandState.osdMuted ? Theme.active : Theme.accent
        }
      }
      Text {
        text: Math.round(Math.min(1.5, Math.max(0, IslandState.osdValue)) * 100) + "%"
        color: Theme.foreground
        font.family: Theme.font; font.pixelSize: Theme.fontBase; font.bold: true
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    Column {
      visible: !root.vertical && root.islandLayer === "notification"
      anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 16 }
      spacing: 2
      Text {
        width: parent.width
        text: (IslandState.notifApp ? IslandState.notifApp + " · " : "") + IslandState.notifSummary
        elide: Text.ElideRight
        color: Theme.foreground
        font.family: Theme.fontSans; font.pixelSize: Theme.fontBase; font.weight: Font.DemiBold
      }
      Text {
        visible: IslandState.notifBody !== ""
        width: parent.width
        text: IslandState.notifBody
        elide: Text.ElideRight
        color: Theme.barText
        font.family: Theme.fontSans; font.pixelSize: Theme.fontSmall
      }
    }
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onEntered: glanceDelay.restart()
    onExited: { glanceDelay.stop(); IslandState.summary = false }
    onClicked: mouse => {
      if (root.islandLayer === "notification") {
        Notifs.focusById(IslandState.notifId)
        IslandState.clearNotif()
        return
      }
      if (mouse.button === Qt.RightButton) { PopupState.toggle("calendar"); return }
      if (root.hasMedia && root.player && root.player.canTogglePlaying) root.player.togglePlaying()
      else PopupState.toggle("calendar")
    }
  }
  Timer {
    id: glanceDelay
    interval: 480
    onTriggered: if (!root.vertical && area.containsMouse && root.islandLayer === "rest" && (root.hasMedia || root.hasPrivacy)) IslandState.summary = true
  }

  CalendarPopup { barWindow: root.barWindow; anchorItem: capsule }
}
