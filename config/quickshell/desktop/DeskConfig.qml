pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// ~/.config/ceft-shell/widgets.json (se recarga en vivo). Esquema: ver gan-harness/generator-state-widgets.md
Singleton {
  id: root
  property var c: ({})

  FileView {
    id: store
    path: Quickshell.env("HOME") + "/.config/ceft-shell/widgets.json"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { root.c = JSON.parse(text()) } catch (e) { console.warn("widgets.json inválido:", e) }
    }
  }

  readonly property var catalog: [
    { id: "profile", name: "Perfil", icon: "account_circle" },
    { id: "clock", name: "Reloj", icon: "schedule" },
    { id: "bigclock", name: "Reloj grande", icon: "nest_clock_farsight_analog" },
    { id: "media", name: "Multimedia", icon: "music_note" },
    { id: "weather", name: "Clima", icon: "partly_cloudy_day" },
    { id: "calendar", name: "Calendario", icon: "calendar_month" },
    { id: "resources", name: "Recursos", icon: "memory" },
    { id: "converter", name: "Conversor", icon: "image" }
  ]
  readonly property var icons: Array.isArray(c.icons) ? c.icons : []

  function mutate(fn) {
    const copy = JSON.parse(JSON.stringify(c && typeof c === "object" ? c : {}))
    fn(copy)
    c = copy
    store.setText(JSON.stringify(copy, null, 2) + "\n")
  }
  function toggleWidget(id, on, side) {
    mutate(copy => {
      const base = Array.isArray(copy.enabled) ? copy.enabled.slice() : root.defaultEnabled.slice()
      copy.enabled = on ? (base.indexOf(id) >= 0 ? base : base.concat([id])) : base.filter(x => x !== id)
      const lay = Object.assign({ left: [], right: [], bottomLeft: [], bottomRight: [] }, copy.layout ?? {})
      const sides = ["left", "right", "bottomLeft", "bottomRight"]
      if (!on) {
        for (const s of sides) if (Array.isArray(lay[s])) lay[s] = lay[s].filter(x => x !== id)
      } else if (!sides.some(s => (lay[s] ?? []).indexOf(id) >= 0)) {
        const dest = sides.indexOf(side) >= 0 ? side : "left"
        lay[dest] = (lay[dest] ?? []).concat([id])
      }
      copy.layout = lay
    })
  }
  function addIcon(id, x, y) {
    mutate(copy => {
      const list = Array.isArray(copy.icons) ? copy.icons.filter(i => i && i.id !== id) : []
      list.push({ id: id, x: Math.max(8, Math.round(x)), y: Math.max(8, Math.round(y)) })
      copy.icons = list
    })
  }
  function removeIcon(id) {
    mutate(copy => { copy.icons = (copy.icons ?? []).filter(i => i && i.id !== id) })
  }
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

  readonly property var defaultEnabled: ["profile", "clock", "bigclock", "media", "weather", "calendar", "resources", "converter"]
  readonly property var enabled: c.enabled ?? defaultEnabled
  readonly property var layout: ({
    left:  c.layout?.left  ?? ["profile", "clock", "converter"],
    right: c.layout?.right ?? ["bigclock", "media", "weather", "resources"],
    bottomRight: c.layout?.bottomRight ?? ["calendar"],
    bottomLeft: c.layout?.bottomLeft ?? []
  })
  readonly property var weather: c.weather ?? ({})
  readonly property real lat: weather.latitude ?? 10.4806
  readonly property real lon: weather.longitude ?? -66.9036
  readonly property string city: weather.city ?? ""
  readonly property string units: weather.units ?? "celsius"
  readonly property var worldClocks: c.worldClocks ?? []
  readonly property var profile: c.profile ?? ({})
  readonly property real margin: c.margin ?? 28

  function on(id) { return enabled.indexOf(id) >= 0 }
  function list(side) { return (layout[side] ?? []).filter(id => on(id)) }
}
