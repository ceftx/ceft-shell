pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Utilidad de entorno: el backend de Mic-to-Up vive con la sesión, no con la ventana Tauri.
// Callers: shell.qml (lo instancia), MicPage.qml y QuickPage.qml (lo pintan).
// No hay otro módulo en el shell que hable con mictoup-backend.
// Schema que lee y escribe:
//   GET/POST http://127.0.0.1:47631/api/{state,start,stop,kick,config}?token=
//   estado: running, whisper, error, hostname, port, ips, pair, pairPng, bufferMs, setDefault,
//           session{name,ip,seconds}, level, fillMs, outMs, latencyMs, lossPct, packets, underruns, resyncs
//   prefs ~/.config/ceft-shell/mictoup.json { whisper, running, bufferMs, setDefault, earOpen }
//   token $XDG_RUNTIME_DIR/ceft-mictoup.token
// User: "integrar o hacer el modulo que tenemos de mic-to-up en el propio interfaz? como una utilidad del entorno? porque tengo un error y es que no me conecta juevamente"
Singleton {
  id: root

  readonly property string bin: Quickshell.env("HOME") + "/.local/lib/mic-to-up/mictoup-backend"
  readonly property int apiPort: 47631
  readonly property string prefPath: Quickshell.env("HOME") + "/.config/ceft-shell/mictoup.json"

  property string token: ""
  property bool apiUp: false
  property string spawnError: ""

  property bool running: false
  property bool wantRunning: false
  property bool whisperEnabled: true
  property string error: ""
  property string hostname: ""
  property int port: 48100
  property var ips: []
  property string pair: ""
  property string pairPng: ""
  property var links: []
  property int bufferMs: 40
  property bool setDefault: false
  property var session: null
  property real level: 0
  property bool voiceOn: false
  property string voicePhase: ""
  property string voicePhrase: ""
  property string voiceDetail: ""
  property real voiceLevel: 0
  property var voiceLines: []
  property int voiceSttMs: 0
  property int voiceAudioMs: 0
  property bool earOpen: true
  property real fillMs: 0
  property real outMs: 0
  property real latencyMs: 0
  property real lossPct: 0
  property int packets: 0
  property int underruns: 0
  property int resyncs: 0

  property bool synced: false
  property bool booted: false
  property var inflight: null
  property var postXhr: null

  readonly property bool live: session !== null
  readonly property string statusText: {
    if (spawnError !== "") return spawnError
    if (!apiUp) return "Arrancando el receptor…"
    if (error !== "") return error
    if (!running) return "Receptor apagado"
    if (live) return session.name + " · " + session.ip
    return "Esperando al teléfono"
  }

  function url(path) {
    return "http://127.0.0.1:" + apiPort + "/api/" + path + "?token=" + encodeURIComponent(token)
  }

  function boot() {
    if (booted) return
    booted = true
    tok.running = true
  }

  function launch() {
    if (token === "" || eng.running) return
    spawnError = ""
    const cmd = [bin, "-api", "127.0.0.1:" + apiPort, "-token", token, "-no-autostart", "-buffer", String(bufferMs)]
    if (setDefault) cmd.push("-set-default")
    if (!whisperEnabled) cmd.push("-no-whisper")
    eng.command = cmd
    eng.running = true
  }

  function applyState(s) {
    running = !!s.running
    error = s.error || ""
    hostname = s.hostname || ""
    port = s.port || 48100
    ips = s.ips || []
    pair = s.pair || ""
    pairPng = s.pairPng || ""
    links = s.links || []
    bufferMs = s.bufferMs || bufferMs
    setDefault = !!s.setDefault
    if (s.whisper !== undefined) whisperEnabled = !!s.whisper
    session = s.session || null
    level = s.level || 0
    const v = s.voice || {}
    voiceOn = !!v.on
    voicePhase = v.phase || ""
    voicePhrase = v.phrase || ""
    voiceDetail = v.detail || ""
    voiceLevel = v.level || 0
    voiceLines = v.lines || []
    voiceSttMs = v.sttMs || 0
    voiceAudioMs = v.audioMs || 0
    fillMs = s.fillMs || 0
    outMs = s.outMs || 0
    latencyMs = s.latencyMs || 0
    lossPct = s.lossPct || 0
    packets = s.packets || 0
    underruns = s.underruns || 0
    resyncs = s.resyncs || 0
    apiUp = true
    spawnError = ""
    if (!synced) {
      synced = true
      if (wantRunning && !s.running) post("start")
    }
  }

  function poll() {
    if (token === "" || inflight) return
    const xhr = new XMLHttpRequest()
    inflight = xhr
    xhr.open("GET", url("state"))
    xhr.onreadystatechange = () => {
      if (xhr.readyState !== XMLHttpRequest.DONE) return
      root.inflight = null
      if (xhr.status !== 200) {
        root.apiUp = false
        return
      }
      try { root.applyState(JSON.parse(xhr.responseText)) } catch (e) { root.apiUp = false }
    }
    xhr.send()
  }

  function post(path, body) {
    if (token === "") return
    const xhr = new XMLHttpRequest()
    postXhr = xhr
    xhr.open("POST", url(path))
    xhr.setRequestHeader("Content-Type", "application/json")
    xhr.onreadystatechange = () => {
      if (xhr.readyState !== XMLHttpRequest.DONE) return
      if (xhr.status >= 200 && xhr.status < 300 && xhr.responseText) {
        try { root.applyState(JSON.parse(xhr.responseText)) } catch (e) {}
      } else if (xhr.status >= 400) {
        root.error = (xhr.responseText || "no se pudo hablar con el receptor").trim()
      }
    }
    xhr.send(body ? JSON.stringify(body) : "")
  }

  function save() {
    prefFile.setText(JSON.stringify({ whisper: whisperEnabled, running: wantRunning, bufferMs: bufferMs, setDefault: setDefault, earOpen: earOpen }) + "\n")
  }

  function setWhisperEnabled(v) {
    whisperEnabled = v
    if (!v) voiceOn = false
    save()
    if (!apiUp) {
      launch()
      return
    }
    post("config", { whisper: v })
  }

  function setRunning(v) {
    wantRunning = v
    save()
    if (!apiUp) {
      launch()
      return
    }
    post(v ? "start" : "stop")
  }

  function setBuffer(ms) {
    bufferMs = ms
    save()
    post("config", { bufferMs: ms })
  }

  function setEarOpen(v) {
    earOpen = v
    save()
  }

  function setDefaultMic(v) {
    setDefault = v
    save()
    post("config", { setDefault: v })
  }

  function kick() { post("kick") }

  FileView {
    id: prefFile
    path: root.prefPath
    blockLoading: false
    onLoaded: {
      try {
        const v = JSON.parse(text())
        if (v && (v.whisper === false || (v.whisper === undefined && v.enabled === false))) root.whisperEnabled = false
        if (v && v.running === true) root.wantRunning = true
        if (v && v.bufferMs) root.bufferMs = v.bufferMs
        if (v && v.setDefault === true) root.setDefault = true
        if (v && v.earOpen === false) root.earOpen = false
      } catch (e) {}
      root.boot()
    }
    onLoadFailed: root.boot()
  }

  Process {
    id: tok
    command: ["sh", "-c", "f=\"${XDG_RUNTIME_DIR:-/tmp}/ceft-mictoup.token\"; [ -s \"$f\" ] || (umask 077; head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \\n' > \"$f\"); cat \"$f\""]
    stdout: SplitParser {
      onRead: line => {
        const t = line.trim()
        if (t === "") return
        root.token = t
        root.launch()
      }
    }
  }

  Process {
    id: eng
    stdout: SplitParser { onRead: line => { if (line.indexOf("MTU_API") >= 0) root.apiUp = true } }
    stderr: SplitParser { onRead: line => { if (line.indexOf("error") >= 0) root.spawnError = line.trim() } }
    onExited: (code) => {
      root.apiUp = false
      root.synced = false
      root.running = false
      root.session = null
      root.voiceOn = false
      if (code !== 0) root.spawnError = "el receptor se cerró (" + code + ")"
      retry.start()
    }
  }

  Timer {
    interval: 500
    running: root.token !== ""
    repeat: true
    triggeredOnStart: true
    onTriggered: root.poll()
  }
  Timer { id: retry; interval: 2000; onTriggered: root.launch() }

  IpcHandler {
    target: "mictoup"
    function start(): void { root.setRunning(true) }
    function stop(): void { root.setRunning(false) }
    function startWhisper(): void { root.setWhisperEnabled(true) }
    function stopWhisper(): void { root.setWhisperEnabled(false) }
    function toggleWhisper(): void { root.setWhisperEnabled(!root.whisperEnabled) }
    function kick(): void { root.kick() }
  }
}
