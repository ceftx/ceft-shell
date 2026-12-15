pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs

// Estado del dock: pines + apps abiertas, geometría y persistencia en dock.json.
// Callers: Dock.qml, DockItem.qml, DesktopPage. Schema: dock.json {enabled,edge,autohide,showRunning,launcher,pinned[]}.
Singleton {
  id: root

  property var cfg: ({})
  FileView {
    id: file
    path: Quickshell.env("HOME") + "/.config/ceft-shell/dock.json"
    watchChanges: true
    atomicWrites: true
    onFileChanged: reload()
    onLoaded: {
      try {
        const o = JSON.parse(text())
        root.cfg = (o && typeof o === "object" && !Array.isArray(o)) ? o : ({})
      } catch (e) { console.warn("dock.json inválido:", e) }
    }
    onLoadFailed: root.cfg = ({})
  }

  readonly property bool enabled: cfg.enabled !== false
  readonly property string edge: ["bottom", "left", "right"].indexOf(cfg.edge) >= 0 ? cfg.edge : "bottom"
  readonly property bool vertical: edge === "left" || edge === "right"
  // true = ocultar solo cuando hay ventanas abiertas (visible en escritorio vacío); false = siempre visible
  readonly property bool autohide: cfg.autohide !== false
  readonly property bool showRunning: cfg.showRunning !== false
  readonly property bool hasLauncher: cfg.launcher !== false
  readonly property var pinned: Array.isArray(cfg.pinned) ? cfg.pinned : []

  readonly property int iconSize: 42
  readonly property int gap: 8
  readonly property int pad: 12
  readonly property int margin: 10
  readonly property int thickness: iconSize + pad * 2

  function save(next) {
    cfg = next
    file.setText(JSON.stringify(next, null, 2) + "\n")
  }
  function set(key, value) {
    const copy = JSON.parse(JSON.stringify(cfg))
    copy[key] = value
    save(copy)
  }
  function writePinned(list) {
    const copy = JSON.parse(JSON.stringify(cfg))
    copy.pinned = list
    save(copy)
  }
  function isPinned(id) { return id !== "" && pinned.indexOf(id) >= 0 }
  function pin(id) {
    if (!id || isPinned(id)) return
    writePinned(pinned.concat([id]))
  }
  function unpin(id) { writePinned(pinned.filter(x => x !== id)) }
  function togglePin(id) { if (isPinned(id)) unpin(id); else pin(id) }

  function idForClass(cls) {
    const key = (cls ?? "").trim()
    if (key === "") return ""
    const hit = entryFor(key)
    return hit ? (hit.id || hit.name || key) : key.toLowerCase()
  }

  // Nombre exacto antes que el heurístico: "orca" es Orca, no otra app.
  // Icon= con ruta absoluta se respeta en DockItem (iconPath solo conoce el tema).
  function entryFor(id) {
    if (!id) return null
    const key = String(id).replace(/\.desktop$/, "")
    const k = key.toLowerCase()
    const vals = DesktopEntries.applications.values
    let suffix = null
    for (let i = 0; i < vals.length; i++) {
      const a = vals[i]
      if (!a) continue
      const name = String(a.name || "").toLowerCase()
      const aid = String(a.id || "").toLowerCase().replace(/\.desktop$/, "")
      if (aid === k || name === k || a.id === id || a.id === key + ".desktop") return a
      if (!suffix && (aid.endsWith("-" + k) || aid.endsWith("." + k))) suffix = a
    }
    return suffix ?? DesktopEntries.heuristicLookup(key) ?? DesktopEntries.byId(key)
  }

  readonly property var running: {
    Hyprland.toplevels.values.length
    const order = [], seen = ({})
    for (const t of Hyprland.toplevels.values) {
      const o = t.lastIpcObject
      if (!o || o.mapped === false) continue
      const ws = root.workspaceId(o)
      if (ws <= 0) continue
      const cls = (o.class || o.initialClass || "").trim()
      if (cls === "") continue
      const id = idForClass(cls)
      const key = id || ("class:" + cls.toLowerCase())
      if (!seen[key]) {
        seen[key] = { key: key, id: id, cls: cls, address: o.address, workspace: ws, title: o.title || cls }
        order.push(seen[key])
      }
    }
    return order
  }

  function workspaceId(o) {
    if (!o || !o.workspace) return -1
    const ws = o.workspace
    if (typeof ws === "number") return ws
    return Number(ws.id) || -1
  }

  // Ventanas mapeadas en workspaces normales (para ocultar el dock y liberar alto).
  readonly property int openWindowCount: {
    const list = Hyprland.toplevels.values
    const _dep = list ? list.length : 0
    var n = 0
    if (!list) return 0
    for (var i = 0; i < list.length; i++) {
      const o = list[i].lastIpcObject
      if (!o || o.mapped === false) continue
      if (root.workspaceId(o) > 0) n++
    }
    return n
  }
  readonly property bool hasOpenWindows: openWindowCount > 0 || running.length > 0
  // Global. Cada Dock decide con su entorno activo: vacío = fijo, con apps = oculto.

  function refresh() { Hyprland.refreshToplevels() }
  Connections {
    target: Hyprland
    enabled: root.enabled
    function onRawEvent(ev) {
      const n = ev.name ? String(ev.name) : ""
      if (n.indexOf("openwindow") === 0 || n.indexOf("closewindow") === 0 || n.indexOf("movewindow") === 0
          || n.indexOf("workspace") === 0 || n === "changefloatingmode" || n === "activewindow")
        refreshSoon.restart()
    }
  }
  Timer { id: refreshSoon; interval: 80; onTriggered: root.refresh() }

  readonly property var items: {
    const out = []
    const seen = ({})
    for (const id of pinned) {
      const run = running.find(r => r.id === id || r.cls.toLowerCase() === String(id).toLowerCase())
      out.push({
        id: id,
        pinned: true,
        running: !!run,
        cls: run?.cls ?? id,
        address: run?.address ?? "",
        workspace: run?.workspace ?? 0,
        title: run?.title ?? (entryFor(id)?.name ?? id)
      })
      seen[id] = true
      if (run) seen[run.key] = true
    }
    if (showRunning) {
      for (const r of running) {
        if (seen[r.key] || seen[r.id]) continue
        out.push({
          id: r.id || r.cls,
          pinned: false,
          running: true,
          cls: r.cls,
          address: r.address,
          workspace: r.workspace,
          title: r.title
        })
      }
    }
    return out
  }

  function launch(id) {
    const e = entryFor(id)
    if (e && e.execute) { e.execute(); return }
    Hyprland.dispatch("hl.dsp.exec({ cmd = " + JSON.stringify(String(id)) + " })")
  }
  // Hyprland 0.57 exige Lua. `hyprctl dispatch workspace N` no cambia de entorno.
  function focusAddress(addr, ws) {
    const a = String(addr || "")
    if (a === "") return
    const id = Number(ws) || 0
    if (id > 0) Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id} })`)
    Hyprland.dispatch(`hl.dsp.focus({ window = "address:${a}" })`)
  }
  function activate(item) {
    if (item.running && item.address) {
      focusAddress(item.address, item.workspace)
      return
    }
    launch(item.id)
  }

  readonly property int count: items.length
  readonly property real length: {
    const n = count + (hasLauncher ? 1 : 0)
    if (n === 0) return pad * 2 + (hasLauncher ? iconSize : 0)
    return pad * 2 + n * iconSize + (n - 1) * gap
  }

  function box(surfW, surfH) {
    const along = vertical ? surfH : surfW
    const across = vertical ? surfW : surfH
    const start = Math.max(margin, (along - length) / 2)
    const away = margin
    if (edge === "left")
      return { x: away, y: start, w: thickness, h: length }
    if (edge === "right")
      return { x: across - margin - thickness, y: start, w: thickness, h: length }
    return { x: start, y: across - margin - thickness, w: length, h: thickness }
  }

  Timer {
    interval: 2000
    running: root.enabled
    repeat: true
    onTriggered: root.refresh()
  }
  Component.onCompleted: if (enabled) root.refresh()
}
