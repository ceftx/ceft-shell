import QtQuick
import QtQuick.Layouts
import qs
import qs.desktop
import qs.taskmgr

// Página Red: UFW, WireGuard y Tailscale. El estado lo da ceft-net (sudo -n tras `ceft-shell net setup`).
CCPage {
  id: page
  title: "Red"
  subtitle: "Firewall, túneles y el tráfico de cada interfaz"

  property var net: null
  property bool loaded: false
  property string rawErr: ""
  property string notice: ""
  property string armed: ""
  property int armedRule: -1
  property string busy: ""
  property string proto: "tcp"
  property var hist: ({})
  property var snap: ({})
  property bool pollQueued: false

  readonly property bool canAct: !!(net && net.root === true && !actRun.running)
  readonly property bool needsSetup: !!(loaded && net && net.root !== true)
  readonly property var ufw: (net && net.ufw) ? net.ufw : null
  readonly property var wg: (net && net.wg) ? net.wg : null
  readonly property var ts: (net && net.ts) ? net.ts : null

  function shq(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }
  function push(arr, v) {
    const a = (arr || []).concat([v])
    return a.length > 60 ? a.slice(a.length - 60) : a
  }
  function fmtB(b) {
    b = Math.abs(b || 0)
    const u = ["B", "KB", "MB", "GB", "TB"]
    let i = 0
    while (b >= 1024 && i < 4) { b /= 1024; i++ }
    const n = i === 0 || b >= 100 ? Math.round(b) : (b >= 10 ? b.toFixed(1) : b.toFixed(2))
    return n + " " + u[i]
  }
  function fmtRate(b) { return fmtB(b) + "/s" }
  function ago(sec) {
    if (sec === null || sec === undefined || sec < 0) return "—"
    sec = Math.floor(sec)
    if (sec < 5) return "ahora"
    if (sec < 60) return "hace " + sec + " s"
    if (sec < 3600) return "hace " + Math.floor(sec / 60) + " min"
    if (sec < 86400) return "hace " + Math.floor(sec / 3600) + " h"
    return "hace " + Math.floor(sec / 86400) + " d"
  }
  function ifaceOk(name) { return /^[A-Za-z0-9_=+.\-]{1,15}$/.test(String(name)) }

  function ingest(d) {
    const now = Date.now()
    const next = {}
    const nextSnap = {}
    for (const iface of (d.perf || [])) {
      const prev = snap[iface.name]
      let rxBps = 0, txBps = 0, have = false
      if (prev) {
        const dt = (now - prev.t) / 1000
        if (dt > 0.4 && dt < 20) {
          rxBps = Math.max(0, ((iface.rx || 0) - prev.rx) / dt)
          txBps = Math.max(0, ((iface.tx || 0) - prev.tx) / dt)
          have = true
        }
      }
      nextSnap[iface.name] = { rx: iface.rx || 0, tx: iface.tx || 0, t: now }
      const h = hist[iface.name] || ({ rx: [], tx: [] })
      next[iface.name] = {
        rx: have ? push(h.rx, rxBps) : (h.rx || []),
        tx: have ? push(h.tx, txBps) : (h.tx || []),
        rxBps: have ? rxBps : (h.rxBps || 0),
        txBps: have ? txBps : (h.txBps || 0)
      }
    }
    hist = next
    snap = nextSnap
    net = d
    loaded = true
  }

  function poll() {
    if (statusRun.running) { pollQueued = true; return }
    pollQueued = false
    const cli = shq(CCStore.cli)
    statusRun.run("src=$(dirname \"$(readlink -f " + cli + ")\")/../system/netsec/ceft-net; "
      + "if [ -x /usr/local/bin/ceft-net ] && sudo -n /usr/local/bin/ceft-net status; then exit 0; fi; "
      + "python3 \"$src\" status")
  }

  function act(key, args) {
    if (actRun.running) return
    if (!(net && net.root === true)) { CCStore.notify("Primero: ceft-shell net setup", true); return }
    busy = key
    armed = ""
    armedRule = -1
    actRun.run("sudo -n " + ["/usr/local/bin/ceft-net"].concat(args).map(shq).join(" "))
  }
  function arm(name) { armed = name; disarm.restart() }

  function setUfw(on) {
    if (!on && armed !== "ufw-off") { arm("ufw-off"); CCStore.notify("Tocá otra vez para apagar el firewall", true); return }
    act("ufw", ["ufw", on ? "on" : "off"])
  }
  function setWg(name, on) {
    if (!ifaceOk(name)) return
    if (!on && armed !== "wg-down:" + name) { arm("wg-down:" + name); CCStore.notify("Tocá otra vez para bajar " + name, true); return }
    act("wg", ["wg", on ? "up" : "down", name])
  }
  function setTs(on) {
    if (!on && armed !== "ts-down") { arm("ts-down"); CCStore.notify("Tocá otra vez para desconectar Tailscale", true); return }
    act("ts", ["ts", on ? "up" : "down"])
  }
  function addRule(action) {
    const port = portField.text.trim()
    if (!/^\d{1,5}$/.test(port) || Number(port) < 1 || Number(port) > 65535) {
      CCStore.notify("Puerto entre 1 y 65535", true); return
    }
    const comment = noteField.text.trim()
    if (comment && !/^[A-Za-z0-9 _./:-]{1,48}$/.test(comment)) {
      CCStore.notify("El comentario solo admite letras, números, espacio y . _ / : -", true); return
    }
    const args = ["ufw", action, port, proto]
    if (comment) args.push(comment)
    act("ufw-rule", args)
  }
  function delRule(n) {
    if (armedRule !== n) { armedRule = n; arm("rule"); return }
    act("ufw-del", ["ufw", "delete", String(n)])
  }

  readonly property var summary: {
    if (!net) return []
    const up = ((wg && wg.ifaces) ? wg.ifaces : []).filter(i => i.up).length
    const tsLabel = !ts || !ts.installed ? "No instalado"
      : ts.online ? "Conectado"
      : (ts.backend === "NeedsLogin" ? "Sin sesión" : "Apagado")
    return [
      { icon: "shield", label: "UFW", value: !ufw || !ufw.installed ? "No instalado" : (ufw.active ? "Activo" : "Apagado"), ok: !!(ufw && ufw.active) },
      { icon: "vpn_key", label: "WireGuard", value: !wg || !wg.installed ? "No instalado" : (up === 1 ? "1 activo" : up + " activos"), ok: up > 0 },
      { icon: "lan", label: "Tailscale", value: tsLabel, ok: !!(ts && ts.online) }
    ]
  }
  readonly property var perfRows: {
    const list = (net && net.perf) ? net.perf : []
    return list.map(iface => {
      const h = hist[iface.name] || ({ rx: [], tx: [], rxBps: 0, txBps: 0 })
      return {
        name: iface.name,
        kind: iface.kind === "wireguard" ? "WireGuard" : "Tailscale",
        rx: h.rx || [], tx: h.tx || [],
        rxBps: h.rxBps || 0, txBps: h.txBps || 0
      }
    })
  }
  readonly property var logOptions: {
    const base = [{ v: "off", l: "Off" }, { v: "low", l: "Bajo" }, { v: "high", l: "Alto" }]
    const cur = ufw ? ufw.logging : ""
    if (cur && cur !== "on" && !base.some(o => o.v === cur)) base.push({ v: cur, l: cur })
    return base
  }
  readonly property var exitItems: {
    const peers = (ts && ts.peers) ? ts.peers : []
    const items = [{ v: "off", l: "Ninguno" }]
    const seen = { off: true }
    for (const p of peers) {
      if (!p.exitOffer && p.ip !== ((ts && ts.exitNode) || "")) continue
      const v = p.ip || p.name
      if (!v || seen[v]) continue
      seen[v] = true
      items.push({ v: v, l: p.name + (p.ip ? " · " + p.ip : "") })
    }
    const cur = (ts && ts.exitNode) || ""
    if (cur && !seen[cur]) items.push({ v: cur, l: cur })
    return items
  }

  Timer {
    interval: 2000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: page.poll()
  }
  Timer { id: disarm; interval: 4000; onTriggered: { page.armed = ""; page.armedRule = -1 } }
  Timer { id: pollSoon; interval: 400; onTriggered: page.poll() }
  CCRun { id: term }
  CCRun {
    id: statusRun
    onFinished: (c, out) => {
      const text = out.trim()
      const i = text.indexOf("{")
      const j = text.lastIndexOf("}")
      if (i >= 0 && j > i) {
        try { page.ingest(JSON.parse(text.slice(i, j + 1))); page.rawErr = "" }
        catch (e) { page.rawErr = "No pude leer el estado"; page.loaded = true }
      } else {
        page.rawErr = text || ("sin respuesta (" + c + ")")
        page.loaded = true
      }
      if (page.pollQueued) page.poll()
    }
  }
  CCRun {
    id: actRun
    onFinished: (c, out) => {
      page.busy = ""
      const text = out.trim()
      page.notice = text.split("\n").slice(-8).join("\n")
      const lines = text.split("\n").filter(l => l.trim() !== "")
      const last = lines.length ? lines[lines.length - 1] : (c === 0 ? "Listo" : "Falló")
      CCStore.notify(last.length > 160 ? last.slice(0, 160) : last, c !== 0)
      pollSoon.restart()
    }
  }

  Rectangle {
    visible: page.needsSetup
    Layout.fillWidth: true
    implicitHeight: setupCol.implicitHeight + 28
    radius: 18
    color: Qt.alpha(Theme.yellow, 0.14)
    border.width: 1
    border.color: Qt.alpha(Theme.yellow, 0.5)
    ColumnLayout {
      id: setupCol
      x: 16; y: 14
      width: parent.width - 32
      spacing: 8
      Text {
        Layout.fillWidth: true
        text: "Para ver las reglas y cambiar UFW, WireGuard o Tailscale hace falta el acceso de root, una sola vez. También queda listo con ceft-shell system."
        wrapMode: Text.WordWrap
        color: Theme.foreground
        font.family: Theme.fontSans
        font.pixelSize: 13
      }
      CCButton {
        icon: "terminal"
        label: "Abrir terminal y activar"
        primary: true
        onClicked: term.run("setsid -f kitty --title ceft-net -e " + CCStore.cli + " net setup >/dev/null 2>&1")
      }
    }
  }

  Text {
    visible: !page.loaded
    text: "Leyendo estado…"
    color: DeskTheme.textMuted
    font.family: Theme.fontSans
    font.pixelSize: 13
  }
  Text {
    visible: page.rawErr !== ""
    Layout.fillWidth: true
    text: page.rawErr
    wrapMode: Text.WordWrap
    color: Theme.yellow
    font.family: Theme.fontSans
    font.pixelSize: 13
  }

  CCGroup {
    title: "Rendimiento"
    icon: "speed"
    subtitle: page.perfRows.length ? "Descarga · subida en verde · unos 2 minutos" : "Aparece cuando hay un túnel WireGuard o Tailscale"
    headerExtra: [
      CCButton { compact: true; icon: "refresh"; busy: statusRun.running; onClicked: page.poll() }
    ]
    RowLayout {
      Layout.fillWidth: true
      Layout.leftMargin: 14
      Layout.rightMargin: 14
      Layout.topMargin: 12
      Layout.bottomMargin: page.perfRows.length ? 0 : 12
      spacing: 8
      Repeater {
        model: page.summary
        Rectangle {
          required property var modelData
          Layout.fillWidth: true
          implicitHeight: 58
          radius: 16
          color: Qt.alpha(Theme.foreground, 0.04)
          RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 10
            Icon { name: modelData.icon; font.pixelSize: 22; color: modelData.ok ? Theme.green : DeskTheme.textMuted; fill: modelData.ok ? 1 : 0 }
            ColumnLayout {
              spacing: 0
              Text { text: modelData.label; color: DeskTheme.textFaint; font.family: Theme.fontSans; font.pixelSize: 11 }
              Text { text: modelData.value; color: Theme.foreground; font.family: Theme.fontSans; font.pixelSize: 14; font.weight: Font.Medium }
            }
          }
        }
      }
    }
    Repeater {
      model: page.perfRows
      ColumnLayout {
        required property var modelData
        Layout.fillWidth: true
        Layout.leftMargin: 14
        Layout.rightMargin: 14
        Layout.bottomMargin: 12
        Layout.topMargin: 10
        spacing: 4
        RowLayout {
          Layout.fillWidth: true
          Text { text: modelData.name; color: Theme.foreground; font.family: Theme.fontSans; font.pixelSize: 15; font.weight: Font.DemiBold }
          Text { text: modelData.kind; color: DeskTheme.textFaint; font.family: Theme.fontSans; font.pixelSize: 12 }
          Item { Layout.fillWidth: true }
          Text {
            text: "↓ " + page.fmtRate(modelData.rxBps) + "    ↑ " + page.fmtRate(modelData.txBps)
            color: Theme.foreground
            font.family: Theme.font
            font.pixelSize: 13
          }
        }
        Spark {
          Layout.fillWidth: true
          Layout.preferredHeight: 78
          values: modelData.rx
          values2: modelData.tx
          max: 0
          color: Theme.accent
          color2: Theme.green
        }
      }
    }
  }

  CCGroup {
    title: "UFW"
    icon: "shield"
    subtitle: {
      if (!page.ufw || !page.ufw.installed) return "Firewall del sistema"
      if (!page.ufw.readable) return page.ufw.active ? "Activo" : "Inactivo"
      const c = page.ufw.counters
      const extra = c ? " · " + page.fmtB(c.bytes) + " en reglas de usuario" : ""
      return (page.ufw.active ? "Activo" : "Inactivo") + " · " + (page.ufw.rules ? page.ufw.rules.length : 0) + " reglas" + extra
    }
    Text {
      visible: page.loaded && page.ufw && page.ufw.installed === false
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.topMargin: 12; Layout.bottomMargin: 12
      text: "Falta ufw. Está en el grupo base: ceft-shell update"
      wrapMode: Text.WordWrap
      color: Theme.yellow
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    CCRow {
      visible: page.ufw && page.ufw.installed
      label: "Firewall"
      desc: page.armed === "ufw-off" ? "Tocá otra vez para apagarlo" : (page.ufw && page.ufw.active ? "Encendido" : "Apagado")
      icon: "shield"
      CCSwitch {
        checked: !!(page.ufw && page.ufw.active)
        enabled: page.canAct
        opacity: enabled ? 1 : 0.45
        onToggled: v => page.setUfw(v)
      }
    }
    CCRow {
      visible: page.ufw && page.ufw.readable
      label: "Entrada"
      desc: "Política por defecto de lo que entra"
      icon: "arrow_downward"
      CCSegmented {
        options: [{ v: "deny", l: "Denegar" }, { v: "allow", l: "Permitir" }, { v: "reject", l: "Rechazar" }]
        value: page.ufw ? page.ufw.defaultIn : ""
        onPicked: v => { if (v !== page.ufw.defaultIn) page.act("ufw-in", ["ufw", "policy", "incoming", v]) }
      }
    }
    CCRow {
      visible: page.ufw && page.ufw.readable
      label: "Salida"
      desc: "Política por defecto de lo que sale"
      icon: "arrow_upward"
      CCSegmented {
        options: [{ v: "allow", l: "Permitir" }, { v: "deny", l: "Denegar" }, { v: "reject", l: "Rechazar" }]
        value: page.ufw ? page.ufw.defaultOut : ""
        onPicked: v => { if (v !== page.ufw.defaultOut) page.act("ufw-out", ["ufw", "policy", "outgoing", v]) }
      }
    }
    CCRow {
      visible: page.ufw && page.ufw.readable
      label: "Registro"
      icon: "description"
      last: !(page.ufw && page.ufw.rules && page.ufw.rules.length)
      CCSegmented {
        options: page.logOptions
        value: page.ufw ? page.ufw.logging : ""
        onPicked: v => { if (v !== page.ufw.logging) page.act("ufw-log", ["ufw", "logging", v]) }
      }
    }
    Text {
      visible: page.ufw && page.ufw.defaultOut === "deny"
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.bottomMargin: 8
      text: "La salida está en denegar. Si eso lo puso el killswitch VPN, cambiarlo abre el tráfico que el killswitch cerraba."
      wrapMode: Text.WordWrap
      color: Theme.yellow
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    Text {
      visible: page.ufw && page.ufw.error
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.bottomMargin: 8
      text: page.ufw ? page.ufw.error : ""
      wrapMode: Text.WordWrap
      color: Theme.yellow
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    Item {
      visible: page.ufw && page.ufw.rules && page.ufw.rules.length > 0
      Layout.fillWidth: true
      implicitHeight: rulesCol.implicitHeight
      Column {
        id: rulesCol
        width: parent.width
        spacing: 0
        Repeater {
          model: (page.ufw && page.ufw.rules) ? page.ufw.rules : []
          Item {
            required property var modelData
            width: rulesCol.width
            height: Math.max(46, ruleText.implicitHeight + 18)
            Rectangle {
              anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 18; rightMargin: 18 }
              height: 1
              color: Theme.hairline
            }
            RowLayout {
              anchors { fill: parent; leftMargin: 18; rightMargin: 12; topMargin: 6 }
              spacing: 10
              Rectangle {
                width: 8; height: 8; radius: 4
                color: modelData.action === "ALLOW" ? Theme.green : (modelData.action === "LIMIT" ? Theme.yellow : Theme.active)
              }
              Text {
                id: ruleText
                Layout.fillWidth: true
                text: modelData.n + "   " + modelData.to + "   " + modelData.action + " " + modelData.dir + "   " + modelData.from
                  + (modelData.comment ? "   ·   " + modelData.comment : "")
                color: Theme.foreground
                font.family: Theme.font
                font.pixelSize: 12
                wrapMode: Text.WordWrap
              }
              CCButton {
                compact: true
                danger: page.armedRule === modelData.n
                label: page.armedRule === modelData.n ? "Confirmar" : "Quitar"
                enabled: page.canAct && !actRun.running
                onClicked: page.delRule(modelData.n)
              }
            }
          }
        }
      }
    }
    ColumnLayout {
      visible: page.ufw && page.ufw.readable
      Layout.fillWidth: true
      Layout.leftMargin: 18
      Layout.rightMargin: 18
      Layout.topMargin: 8
      Layout.bottomMargin: 14
      spacing: 8
      Text {
        text: "Nueva regla"
        color: DeskTheme.textFaint
        font.family: Theme.fontSans
        font.pixelSize: 12
      }
      RowLayout {
        Layout.fillWidth: true
        spacing: 8
        CCField { id: portField; placeholder: "Puerto"; implicitWidth: 100 }
        CCChip { label: "TCP"; selected: page.proto === "tcp"; onClicked: page.proto = "tcp" }
        CCChip { label: "UDP"; selected: page.proto === "udp"; onClicked: page.proto = "udp" }
        CCField { id: noteField; placeholder: "Comentario"; Layout.fillWidth: true }
      }
      RowLayout {
        spacing: 8
        CCButton { icon: "check"; label: "Permitir"; primary: true; enabled: page.canAct; busy: page.busy === "ufw-rule"; onClicked: page.addRule("allow") }
        CCButton { icon: "block"; label: "Bloquear"; danger: true; enabled: page.canAct; onClicked: page.addRule("deny") }
      }
    }
  }

  CCGroup {
    title: "WireGuard"
    icon: "vpn_key"
    subtitle: "Interfaces de /etc/wireguard y las que ya están levantadas"
    Text {
      visible: page.loaded && page.wg && page.wg.installed === false
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.topMargin: 12; Layout.bottomMargin: 12
      text: "Faltan wireguard-tools. Están en el grupo desktop: ceft-shell update"
      wrapMode: Text.WordWrap
      color: Theme.yellow
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    Text {
      visible: page.loaded && page.wg && page.wg.installed && (!page.wg.ifaces || page.wg.ifaces.length === 0)
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.topMargin: 12; Layout.bottomMargin: 12
      text: "No hay interfaces. Un archivo /etc/wireguard/NOMBRE.conf (como root) aparece acá y se puede levantar."
      wrapMode: Text.WordWrap
      color: DeskTheme.textMuted
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    Repeater {
      model: (page.wg && page.wg.ifaces) ? page.wg.ifaces : []
      ColumnLayout {
        required property var modelData
        required property int index
        Layout.fillWidth: true
        spacing: 0
        CCRow {
          label: modelData.name
          icon: "vpn_key"
          last: !(modelData.peers && modelData.peers.length)
          desc: {
            const bits = []
            if (modelData.addrs && modelData.addrs.length) bits.push(modelData.addrs.join(", "))
            else if (modelData.conf) bits.push(modelData.up ? "Activa" : "Lista para levantar")
            else bits.push("Sin /etc/wireguard/" + modelData.name + ".conf")
            if (modelData.port) bits.push("Puerto " + modelData.port)
            if (modelData.pub) bits.push(modelData.pub)
            if (modelData.up) bits.push("↓ " + page.fmtB(modelData.rx) + "  ↑ " + page.fmtB(modelData.tx))
            if (page.armed === "wg-down:" + modelData.name) bits.push("Tocá otra vez para bajarla")
            return bits.join(" · ")
          }
          CCSwitch {
            checked: !!modelData.up
            enabled: page.canAct && (modelData.up || modelData.conf)
            opacity: enabled ? 1 : 0.45
            onToggled: v => page.setWg(modelData.name, v)
          }
        }
        Item {
          visible: modelData.peers && modelData.peers.length > 0
          Layout.fillWidth: true
          implicitHeight: peerCol.implicitHeight
          Column {
            id: peerCol
            width: parent.width
            spacing: 2
            Repeater {
              model: modelData.peers || []
              Item {
                required property var modelData
                width: peerCol.width
                height: peerText.implicitHeight + 14
                Text {
                  id: peerText
                  x: 52
                  y: 2
                  width: Math.max(40, parent.width - 70)
                  text: (modelData.name || modelData.pub || "peer")
                    + "  ·  " + (modelData.endpoint || "sin endpoint")
                    + "  ·  " + ((modelData.allowed && modelData.allowed.length) ? modelData.allowed.join(", ") : "sin redes")
                    + "\n" + (modelData.handshakeAge === null || modelData.handshakeAge === undefined ? "sin handshake" : page.ago(modelData.handshakeAge))
                    + "  ·  ↓ " + page.fmtB(modelData.rx) + "  ↑ " + page.fmtB(modelData.tx)
                    + (modelData.psk ? "  ·  PSK" : "")
                  color: (modelData.handshakeAge !== null && modelData.handshakeAge !== undefined && modelData.handshakeAge < 180) ? Theme.green : DeskTheme.textMuted
                  font.family: Theme.fontSans
                  font.pixelSize: 12
                  wrapMode: Text.WordWrap
                  lineHeight: 1.25
                }
              }
            }
          }
        }
      }
    }
  }

  CCGroup {
    title: "Tailscale"
    icon: "lan"
    subtitle: {
      if (!page.ts || !page.ts.installed) return "Red privada"
      if (page.ts.ips && page.ts.ips.length) return (page.ts.hostname || page.ts.dns || "Este equipo") + " · " + page.ts.ips.join(", ")
      return page.ts.detail || "Sin conectar"
    }
    Text {
      visible: page.loaded && page.ts && page.ts.installed === false
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.topMargin: 12; Layout.bottomMargin: 12
      text: "Falta tailscale. Está en el grupo desktop: ceft-shell update"
      wrapMode: Text.WordWrap
      color: Theme.yellow
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    CCRow {
      visible: page.ts && page.ts.installed && !page.ts.service
      label: "Servicio"
      desc: "tailscaled no está corriendo"
      icon: "settings"
      last: true
      CCButton {
        icon: "play_arrow"
        label: "Iniciar"
        primary: true
        enabled: page.canAct
        busy: page.busy === "ts-svc"
        onClicked: page.act("ts-svc", ["ts", "service", "on"])
      }
    }
    CCRow {
      visible: page.ts && page.ts.installed && page.ts.service
      label: "Conexión"
      desc: page.armed === "ts-down" ? "Tocá otra vez para desconectar" : (page.ts && page.ts.online ? "Conectado" : (page.ts && page.ts.detail ? page.ts.detail : "Desconectado"))
      icon: "lan"
      CCSwitch {
        checked: !!(page.ts && page.ts.online)
        enabled: page.canAct
        opacity: enabled ? 1 : 0.45
        onToggled: v => page.setTs(v)
      }
    }
    CCRow {
      visible: page.ts && page.ts.service && page.ts.ssh !== null && page.ts.ssh !== undefined
      label: "SSH por Tailscale"
      desc: "Permite entrar por SSH a este equipo desde la tailnet"
      icon: "terminal"
      CCSwitch {
        checked: !!page.ts.ssh
        enabled: page.canAct
        opacity: enabled ? 1 : 0.45
        onToggled: v => page.act("ts-ssh", ["ts", "ssh", v ? "on" : "off"])
      }
    }
    CCRow {
      visible: page.ts && page.ts.service && page.ts.acceptRoutes !== null && page.ts.acceptRoutes !== undefined
      label: "Aceptar rutas"
      desc: "Usa las subredes que anuncian otros nodos"
      icon: "alt_route"
      CCSwitch {
        checked: !!page.ts.acceptRoutes
        enabled: page.canAct
        opacity: enabled ? 1 : 0.45
        onToggled: v => page.act("ts-routes", ["ts", "routes", v ? "on" : "off"])
      }
    }
    CCRow {
      visible: page.ts && page.ts.service && page.exitItems.length > 1
      label: "Nodo de salida"
      desc: "El tráfico de internet sale por ese equipo"
      icon: "public"
      last: true
      controlWidth: 280
      CCSelect {
        items: page.exitItems
        value: (page.ts && page.ts.exitNode) ? page.ts.exitNode : "off"
        onPicked: v => {
          const cur = (page.ts && page.ts.exitNode) ? page.ts.exitNode : "off"
          if (String(v) === cur) return
          page.act("ts-exit", ["ts", "exit", String(v)])
        }
      }
    }
    Text {
      visible: page.ts && page.ts.health && page.ts.health.length > 0
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.bottomMargin: 8
      text: page.ts && page.ts.health ? page.ts.health.join("\n") : ""
      wrapMode: Text.WordWrap
      color: Theme.yellow
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    TextEdit {
      visible: page.notice !== "" && page.notice.indexOf("http") >= 0
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.bottomMargin: 8
      Layout.preferredHeight: contentHeight
      readOnly: true
      selectByMouse: true
      text: page.notice
      wrapMode: TextEdit.Wrap
      color: Theme.foreground
      font.family: Theme.font
      font.pixelSize: 12
      selectionColor: Theme.accent
    }
    Item {
      visible: page.ts && page.ts.peers && page.ts.peers.length > 0
      Layout.fillWidth: true
      implicitHeight: peersCol.implicitHeight + 8
      Column {
        id: peersCol
        width: parent.width
        y: 4
        spacing: 0
        Repeater {
          model: (page.ts && page.ts.peers) ? page.ts.peers : []
          Item {
            required property var modelData
            width: peersCol.width
            height: tsText.implicitHeight + 14
            Text {
              id: tsText
              anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 18; rightMargin: 18 }
              text: {
                const p = modelData
                const exit = page.ts && p.ip && p.ip === page.ts.exitNode ? "salida · " : ""
                const path = p.direct ? "directo" : (p.relay ? "relay" : "—")
                return (p.online ? "●  " : "○  ") + exit + p.name + (p.os ? " · " + p.os : "")
                  + "  ·  " + (p.ip || "sin IP") + "  ·  " + path
                  + "\n↓ " + page.fmtB(p.rx) + "  ↑ " + page.fmtB(p.tx)
                  + (p.lastSeen === null || p.lastSeen === undefined ? "" : "  ·  " + page.ago(p.lastSeen))
              }
              color: modelData.online ? Theme.foreground : DeskTheme.textMuted
              font.family: Theme.fontSans
              font.pixelSize: 13
              wrapMode: Text.WordWrap
              lineHeight: 1.25
            }
          }
        }
      }
    }
  }
}
