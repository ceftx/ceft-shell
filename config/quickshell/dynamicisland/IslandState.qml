pragma Singleton
import Quickshell
import QtQuick
import qs

// Arbitraje de capas de la isla dinámica (inspirado en Impasto, sin capa "panel"):
//   notification > osd > summary > rest
// Solo actúa si el módulo `dynamicIsland` está en la barra.
Singleton {
  id: root

  readonly property bool enabled: BarConfig.enabled && BarConfig.has("dynamicIsland")
  // En barra vertical la cápsula no tiene UI de OSD/notif/summary: no capturar.
  readonly property bool captureOsd: enabled && !BarConfig.vertical && (Theme.u.island?.captureOsd !== false)
  readonly property bool captureNotifs: enabled && !BarConfig.vertical && (Theme.u.island?.captureNotifs !== false)
  readonly property bool showActivities: enabled && (Theme.u.island?.showActivities !== false)

  readonly property string layerRest: "rest"
  readonly property string layerSummary: "summary"
  readonly property string layerOsd: "osd"
  readonly property string layerNotification: "notification"

  property bool summary: false
  property bool osdActive: false
  property string osdKind: "volume"
  property real osdValue: 0
  property bool osdMuted: false

  property bool notifActive: false
  property string notifApp: ""
  property string notifSummary: ""
  property string notifBody: ""
  property int notifId: -1

  readonly property string layer: {
    if (!enabled) return layerRest
    if (notifActive && captureNotifs) return layerNotification
    if (osdActive && captureOsd) return layerOsd
    if (summary) return layerSummary
    return layerRest
  }
  readonly property bool expanded: layer !== layerRest

  function flashOsd(kind, value, muted) {
    if (!captureOsd) return false
    osdKind = kind
    osdValue = value
    osdMuted = muted === true
    osdActive = true
    osdTimer.restart()
    return true
  }
  function flashNotif(app, summary, body, id) {
    if (!captureNotifs) return false
    notifApp = app || ""
    notifSummary = summary || ""
    notifBody = body || ""
    notifId = id === undefined ? -1 : id
    notifActive = true
    notifTimer.restart()
    return true
  }
  function clearNotif() { notifActive = false; notifId = -1; notifTimer.stop() }

  Timer { id: osdTimer; interval: 1700; onTriggered: root.osdActive = false }
  Timer { id: notifTimer; interval: 4200; onTriggered: root.notifActive = false }
}
