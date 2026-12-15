//@ pragma UseQApplication
import Quickshell
import QtQuick
import qs.desktop
import qs.controlcenter
import qs.launcher
import qs.overview
import qs.screenshot
import qs.services
import qs.sidebar
import qs.taskmgr
import qs.dock

// Barra estilo Omarchy: una por monitor + dock flotante por pantalla.
ShellRoot {
  NetSettings {}
  TaskManager {}
  Desktop {}
  ControlCenter {}
  Launcher {}
  Overview {}
  Sidebar {}
  VoiceDock {}
  WallRotator {}
  PowerDialog {}
  PowerMenu {}
  NotifPopups {}
  Osd {}
  Screenshot {}
  // Instancia el receptor de Mic-to-Up con la sesión (no espera a abrir la página).
  readonly property var micToUp: MicToUp
  Variants {
    model: Quickshell.screens
    Scope {
      required property var modelData
      Bar { screen: modelData }
      Dock { screen: modelData }
    }
  }
}
