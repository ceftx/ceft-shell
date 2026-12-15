import Quickshell
import Quickshell.Io
import QtQuick

// Hora/fecha en una zona IANA. timezone vacío = hora local del sistema (SystemClock).
// Remoto: Process una vez por minuto (como ClockCard); si clockSeconds, avanza en local entre fetches.
Item {
  id: root
  property string timezone: ""
  property string dateFormat: Theme.dateFormat

  readonly property bool remote: timezone !== ""
  readonly property string shortLabel: {
    if (!timezone) return "Local"
    const p = String(timezone).split("/")
    return p[p.length - 1].replace(/_/g, " ")
  }

  property int hour: 0
  property int minute: 0
  property int second: 0
  property date wallDate: new Date()
  property bool ready: false

  readonly property string hh: {
    Theme.clock24h
    if (Theme.clock24h) return pad(hour)
    let h12 = hour % 12
    if (h12 === 0) h12 = 12
    return String(h12)
  }
  readonly property string mm: pad(minute)
  readonly property string timeText: {
    Theme.clock24h; Theme.clockSeconds
    if (remote && !ready) return "--:--"
    return formatTime(hour, minute, second)
  }
  readonly property string dateText: {
    dateFormat; Theme.dayNames; Theme.monthNames
    return ready ? Theme.formatDate(wallDate, dateFormat) : ""
  }

  function pad(n) { return (n < 10 ? "0" : "") + n }
  function formatTime(h, m, s) {
    if (Theme.clock24h)
      return pad(h) + ":" + pad(m) + (Theme.clockSeconds ? ":" + pad(s) : "")
    const ap = h >= 12 ? "PM" : "AM"
    let h12 = h % 12
    if (h12 === 0) h12 = 12
    return h12 + ":" + pad(m) + (Theme.clockSeconds ? ":" + pad(s) : "") + " " + ap
  }
  function apply(h, m, s, y, mo, d) {
    hour = h; minute = m; second = s
    wallDate = new Date(y, mo - 1, d, h, m, s)
    ready = true
  }
  function fromLocal() {
    const d = sys.date
    apply(d.getHours(), d.getMinutes(), d.getSeconds(), d.getFullYear(), d.getMonth() + 1, d.getDate())
  }
  function refresh() {
    proc.running = false
    if (!remote) fromLocal()
    else proc.running = true
  }

  SystemClock {
    id: sys
    precision: Theme.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes
  }
  // Local: tick al segundo/minuto. Remoto: Process solo al cambiar de minuto.
  readonly property int tick: {
    const d = sys.date
    if (remote)
      return d.getHours() * 60 + d.getMinutes()
    return Theme.clockSeconds
      ? d.getHours() * 3600 + d.getMinutes() * 60 + d.getSeconds()
      : d.getHours() * 60 + d.getMinutes()
  }
  onTickChanged: refresh()
  onTimezoneChanged: refresh()
  Component.onCompleted: refresh()

  // Entre fetches remotos, avanzar segundos en UI si el formato los pide
  Timer {
    interval: 1000
    running: root.remote && Theme.clockSeconds && root.ready
    repeat: true
    onTriggered: {
      let s = root.second + 1, m = root.minute, h = root.hour
      if (s >= 60) { s = 0; m++ }
      if (m >= 60) { m = 0; h = (h + 1) % 24 }
      root.second = s; root.minute = m; root.hour = h
    }
  }

  Process {
    id: proc
    // `env TZ=… date` evita el fallo de sh -c/$1 (TZ vacío → UTC, p. ej. 14:42 en vez de 10:42 Caracas)
    command: root.timezone !== ""
      ? ["env", "TZ=" + root.timezone, "date", "+%H %M %S %Y %m %d"]
      : ["true"]
    stdout: StdioCollector {
      onStreamFinished: {
        if (!root.remote) return
        const p = text.trim().split(/\s+/)
        if (p.length < 6) return
        root.apply(+p[0], +p[1], +p[2], +p[3], +p[4], +p[5])
      }
    }
  }
}
