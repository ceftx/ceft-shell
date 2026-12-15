import QtQuick
import QtQuick.Layouts
import qs
import qs.desktop

// Página del centro de control. Caller: ControlCenter.qml pageLoader source "MicPage.qml".
// No hay otra página que muestre el receptor. Lee el singleton MicToUp (sin escribir JSON ella).
// User: "integrar o hacer el modulo que tenemos de mic-to-up en el propio interfaz? como una utilidad del entorno?"
CCPage {
  id: page
  title: "Micrófono"
  subtitle: "El teléfono como micrófono del PC, por Wi-Fi. Sigue vivo aunque cierres ventanas."
  property bool showLocalIp: false

  function localIp() {
    const rows = MicToUp.links || []
    for (let i = 0; i < rows.length; i++) {
      const l = rows[i]
      if (l && l.kind === "lan" && l.ip) return l.ip
    }
    const ips = MicToUp.ips || []
    for (let i = 0; i < ips.length; i++) {
      const ip = String(ips[i])
      if (ip.indexOf("192.168.") === 0 || ip.indexOf("10.") === 0) return ip
    }
    return ""
  }
  function maskIp(ip) {
    if (!ip) return "—"
    return ip.split(".").map(() => "•••").join(".")
  }

  function clock(s) {
    const n = Math.max(0, s | 0)
    const m = Math.floor(n / 60)
    const sec = n % 60
    return (m < 10 ? "0" : "") + m + ":" + (sec < 10 ? "0" : "") + sec
  }

  CCGroup {
    title: "Receptor"
    icon: "mic"
    subtitle: MicToUp.statusText

    CCRow {
      label: "Reconocimiento de voz (Whisper)"
      desc: "Solo apaga Whisper para liberar CPU. Ceft y el micrófono del teléfono siguen encendidos."
      icon: "hearing"
      CCSwitch {
        checked: MicToUp.whisperEnabled
        onToggled: v => MicToUp.setWhisperEnabled(v)
      }
    }
    CCRow {
      label: "Recibir audio del teléfono"
      desc: "Crea el micrófono Mic-to-Up. El móvil lo encuentra solo en la misma Wi-Fi."
      icon: "podcasts"
      CCSwitch {
        checked: MicToUp.wantRunning
        enabled: MicToUp.apiUp || MicToUp.token !== ""
        onToggled: v => MicToUp.setRunning(v)
      }
    }
    CCRow {
      label: MicToUp.live ? MicToUp.session.name : (MicToUp.running ? "Esperando teléfono" : "Sin sesión")
      desc: MicToUp.live
        ? MicToUp.session.ip + " · " + page.clock(MicToUp.session.seconds)
        : "Abre Ceft en el móvil y toca este PC."
      icon: MicToUp.live ? "smartphone" : "wifi_find"
      last: !MicToUp.live
      CCButton {
        visible: MicToUp.live
        compact: true
        icon: "link_off"
        label: "Soltar"
        onClicked: MicToUp.kick()
      }
    }
    Item {
      visible: MicToUp.running
      Layout.fillWidth: true
      implicitHeight: visible ? 36 : 0
      Rectangle {
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 18; rightMargin: 18 }
        height: 8
        radius: 4
        color: Qt.alpha(Theme.foreground, 0.10)
        Rectangle {
          width: parent.width * Math.max(0.02, Math.min(1, MicToUp.level))
          height: parent.height
          radius: 4
          color: MicToUp.live ? Theme.accent : Qt.alpha(Theme.foreground, 0.25)
        }
      }
    }
  }

  CCGroup {
    title: "En el PC"
    icon: "speed"
    subtitle: MicToUp.live ? ("≈ " + Math.round(MicToUp.latencyMs) + " ms") : "Sin audio todavía"

    CCRow {
      label: "Latencia"
      desc: "Búfer " + Math.round(MicToUp.fillMs) + " ms · salida " + Math.round(MicToUp.outMs) + " ms"
      icon: "timer"
    }
    CCRow {
      label: "Paquetes"
      desc: "Pérdida " + MicToUp.lossPct.toFixed(1) + "% · cortes " + MicToUp.underruns + " · resync " + MicToUp.resyncs
      icon: "analytics"
      last: true
    }
  }

  CCGroup {
    title: "Ajustes"
    icon: "tune"

    CCRow {
      label: "Búfer anti-jitter"
      desc: "Menos es menos latencia. Más aguanta una Wi-Fi mala."
      icon: "graphic_eq"
      controlWidth: 280
      CCSlider {
        from: 15
        to: 150
        step: 5
        value: MicToUp.bufferMs
        unit: "ms"
        onCommitted: v => MicToUp.setBuffer(v)
      }
    }
    CCRow {
      label: "Micrófono por defecto"
      desc: "Las apps usan Mic-to-Up sin elegirlo a mano. Al apagar el receptor vuelve el anterior."
      icon: "settings_voice"
      CCSwitch { checked: MicToUp.setDefault; onToggled: v => MicToUp.setDefaultMic(v) }
    }
    CCRow {
      label: "Mostrar el oído"
      desc: "El cuadro con lo que transcribe. Ocultarlo no apaga el micrófono."
      icon: "hearing"
      last: true
      CCSwitch { checked: MicToUp.earOpen; onToggled: v => MicToUp.setEarOpen(v) }
    }
  }

  CCGroup {
    title: "Vincular el teléfono"
    icon: "qr_code_2"
    subtitle: MicToUp.pair !== ""
      ? "Escanea con Ceft. Vincula el micrófono, los programas y los entornos."
      : "Espera un momento a que el receptor publique el QR."

    Rectangle {
      visible: MicToUp.pairPng !== ""
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: 212
      Layout.preferredHeight: 212
      Layout.topMargin: 4
      Layout.bottomMargin: 8
      radius: 16
      color: "white"
      Image {
        anchors.centerIn: parent
        width: 188
        height: 188
        source: MicToUp.pair === "" ? "" : ("file://" + MicToUp.pairPng + "#" + encodeURIComponent(MicToUp.pair))
        sourceSize: Qt.size(376, 376)
        fillMode: Image.PreserveAspectFit
        cache: false
        asynchronous: true
      }
    }

    Text {
      Layout.fillWidth: true
      Layout.leftMargin: 18
      Layout.rightMargin: 18
      Layout.bottomMargin: 14
      text: MicToUp.running ? "Puerto " + MicToUp.port : "Enciende el receptor para publicar el QR."
      color: DeskTheme.textFaint
      font.family: Theme.fontMono
      font.pixelSize: 13
      wrapMode: Text.WordWrap
    }
  }

  CCGroup {
    title: "Redes"
    icon: "vpn_key"
    subtitle: "Tailscale y WireGuard. Ceft sigue al PC por la ruta que esté viva."

    RowLayout {
      Layout.fillWidth: true
      Layout.leftMargin: 18
      Layout.rightMargin: 14
      Layout.topMargin: 12
      Layout.bottomMargin: 4
      ColumnLayout {
        Layout.fillWidth: true
        spacing: 2
        Text {
          text: "IP local"
          color: Theme.foreground
          font.family: Theme.fontSans
          font.pixelSize: 14
          font.weight: Font.Medium
        }
        Text {
          text: page.showLocalIp ? (page.localIp() || "—") : page.maskIp(page.localIp())
          color: DeskTheme.textFaint
          font.family: Theme.fontMono
          font.pixelSize: 13
        }
      }
      Item {
        Layout.preferredWidth: 36
        Layout.preferredHeight: 36
        Icon {
          anchors.centerIn: parent
          name: page.showLocalIp ? "visibility_off" : "visibility"
          font.pixelSize: 20
          color: eye.containsMouse ? Theme.accent : DeskTheme.textMuted
        }
        MouseArea {
          id: eye
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: page.showLocalIp = !page.showLocalIp
        }
      }
    }

    Text {
      Layout.fillWidth: true
      Layout.leftMargin: 18
      Layout.rightMargin: 18
      Layout.bottomMargin: 14
      text: {
        const rows = (MicToUp.links || []).filter(l => l && (l.kind === "tailscale" || l.kind === "wireguard"))
        if (!rows.length) return "Todavía no hay datos del receptor."
        return rows.map(l => {
          const title = l.kind === "tailscale" ? "Tailscale" : "WireGuard"
          const who = l.name ? title + " · " + l.name : title
          const st = l.up ? (l.detail || "activo") : "apagado"
          return who + "\n" + (l.ip || "sin IP") + "  ·  " + st
        }).join("\n\n")
      }
      color: Theme.foreground
      font.family: Theme.fontSans
      font.pixelSize: 14
      lineHeight: 1.35
      wrapMode: Text.WordWrap
    }
  }
}
