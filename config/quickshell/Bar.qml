import Quickshell
import QtQuick

// Una barra por monitor (shell.qml la instancia con `screen`). La ventana (BarWindow) se recrea al cambiar de posición:
// cambiar entre anclajes de borde distintos (p. ej. abajo -> izquierda) dejaba la superficie con el tamaño anterior.
Scope {
  id: root
  property var screen: null

  // Caller: shell.qml Variants → Bar { screen }. Schema: bar.json "enabled" (BarConfig.enabled).
  // User: "implementala asi bar.enabled: false ... Solo dock / Mostrar barra".
  Loader {
    id: win
    active: BarConfig.enabled
    property string key: BarConfig.position + ":" + (BarConfig.enabled ? "on" : "off")
    onKeyChanged: {
      if (!BarConfig.enabled) { active = false; return }
      active = false
      Qt.callLater(() => { win.active = BarConfig.enabled })
    }
    sourceComponent: BarWindow { screen: root.screen }
  }
}
