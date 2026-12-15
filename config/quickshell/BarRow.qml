import QtQuick
import QtQuick.Layouts

// Contenido de la barra horizontal: izquierda · centro · derecha.
// Caller: BarWindow.qml Loader. Schema: BarConfig.style / islandAttached.
// Importante: capsule y el layout normal son Loaders mutuamente excluyentes
// (visible:false NO destruye hijos → duplicaba BarPopup/Calendar/Red).
Item {
  id: root
  required property var barWin

  readonly property bool capsuleMode: BarConfig.capsule
  readonly property bool groupedMode: BarConfig.grouped
  readonly property bool attached: BarConfig.islandAttached
  readonly property bool pill: BarConfig.pillStyle
  readonly property int floatM: BarConfig.sideFloatMargin
  readonly property int edgePad: 10
  readonly property int clusterGap: 10

  // Un solo layout vivo. Al cambiar de estilo se destruye y se crea de nuevo:
  // Qt no suelta anchors.left/right/top si el binding pasa a undefined, y la barra queda descuadrada.
  Loader {
    id: layout
    anchors.fill: parent
    property string layoutKey: BarConfig.style + (root.attached ? ":a" : ":d") + (root.capsuleMode ? ":c" : ":z")
    sourceComponent: root.capsuleMode ? capsuleComp : zonesComp
    onLayoutKeyChanged: {
      active = false
      Qt.callLater(() => { layout.active = true })
    }
  }

  Component {
    id: capsuleComp
    Item {
      anchors.fill: parent
      Item {
        id: band
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: root.attached ? 0 : root.floatM
        implicitWidth: Math.max(bandRow.implicitWidth + 20, 40)
        implicitHeight: Theme.barH - (root.attached ? 0 : root.floatM * 2)
        width: Math.min(implicitWidth, parent.width - 16)
        height: implicitHeight

        Rectangle {
          id: capGround
          anchors.fill: parent
          // Capa propia: si no, al crecer el ancho queda el arco del tamaño anterior.
          layer.enabled: true
          layer.smooth: true
          color: Theme.islandBg
          border.width: root.attached ? 0 : Theme.borderWidth
          border.color: Theme.islandEdge
          readonly property real r: Math.min(Math.max(width, 1), Math.max(height, 1)) / 2
          topLeftRadius: root.attached && !BarConfig.isBottom ? 0 : r
          topRightRadius: root.attached && !BarConfig.isBottom ? 0 : r
          bottomLeftRadius: root.attached && BarConfig.isBottom ? 0 : r
          bottomRightRadius: root.attached && BarConfig.isBottom ? 0 : r
        }
        NotchFillet {
          visible: root.attached
          mirrored: true
          flipY: BarConfig.isBottom
          color: capGround.color
          y: BarConfig.isBottom ? parent.height - height : 0
          x: -width
        }
        NotchFillet {
          visible: root.attached
          flipY: BarConfig.isBottom
          color: capGround.color
          y: BarConfig.isBottom ? parent.height - height : 0
          x: parent.width
        }

        Row {
          id: bandRow
          anchors.centerIn: parent
          spacing: 8
          BarZone {
            barWindow: root.barWin; ids: BarConfig.left; chromeless: true; spacing: 6
            anchors.verticalCenter: parent.verticalCenter
          }
          BarZone {
            barWindow: root.barWin; ids: BarConfig.center; autoSep: true; chromeless: true; spacing: 6
            anchors.verticalCenter: parent.verticalCenter
          }
          BarZone {
            barWindow: root.barWin; ids: BarConfig.right; chromeless: true; spacing: 6
            anchors.verticalCenter: parent.verticalCenter
          }
        }
      }
    }
  }

  Component {
    id: zonesComp
    Item {
      id: z
      anchors.fill: parent

      readonly property real centerW: centerBox.implicitWidth
      readonly property real sideMax: centerW > 0
        ? Math.max(0, (width - centerW) / 2 - 26)
        : Math.max(0, width / 2 - 20)

      // x/y, sin anchors que se peleen al cambiar de estilo.
      // hug / float / spread: bordes. grouped: junto al centro.
      BarZone {
        id: leftZone
        barWindow: root.barWin
        ids: BarConfig.left
        // Pastillas apagadas: iconos sueltos. El círculo de Arch lo pinta BarLauncher.
        chromeless: !BarConfig.modulePills
        spacing: 10
        width: Math.min(implicitWidth, z.sideMax)
        x: root.groupedMode
          ? Math.max(root.edgePad, centerBox.x - root.clusterGap - width)
          : root.edgePad
        y: root.attached ? root.floatM : Math.max(0, (parent.height - height) / 2)
      }

      Item {
        id: centerBox
        x: Math.max(0, (parent.width - width) / 2)
        y: root.attached ? 0 : (root.pill ? root.floatM : Math.max(0, (parent.height - height) / 2))
        implicitWidth: BarConfig.center.length === 0 ? 0
          : (useBand ? Math.max(centerLoad.implicitWidth + 16, 40) : centerLoad.implicitWidth)
        implicitHeight: root.attached ? Theme.barH
          : (Theme.barH - (root.pill ? root.floatM * 2 : 12))
        width: implicitWidth
        height: implicitHeight

        readonly property bool useBand: root.pill
        readonly property int pivot: BarConfig.center.indexOf("workspaces")
        readonly property bool pivoted: pivot >= 0 && !useBand
        readonly property var before: pivoted ? BarConfig.center.slice(0, pivot) : []
        readonly property var after: pivoted ? BarConfig.center.slice(pivot + 1) : []

        Rectangle {
          id: centerGround
          visible: centerBox.useBand
          anchors.fill: parent
          // Capa propia: si no, al crecer el ancho queda el arco del tamaño anterior.
          layer.enabled: visible
          layer.smooth: true
          color: Theme.islandBg
          border.width: root.attached ? 0 : Theme.borderWidth
          border.color: Theme.islandEdge
          readonly property real r: Math.min(Math.max(width, 1), Math.max(height, 1)) / 2
          topLeftRadius: root.attached && !BarConfig.isBottom ? 0 : r
          topRightRadius: root.attached && !BarConfig.isBottom ? 0 : r
          bottomLeftRadius: root.attached && BarConfig.isBottom ? 0 : r
          bottomRightRadius: root.attached && BarConfig.isBottom ? 0 : r
        }
        NotchFillet {
          visible: root.attached && centerGround.visible
          mirrored: true
          flipY: BarConfig.isBottom
          color: centerGround.color
          y: BarConfig.isBottom ? parent.height - height : 0
          x: -width
        }
        NotchFillet {
          visible: root.attached && centerGround.visible
          flipY: BarConfig.isBottom
          color: centerGround.color
          y: BarConfig.isBottom ? parent.height - height : 0
          x: parent.width
        }

        Loader {
          id: centerLoad
          anchors.centerIn: parent
          sourceComponent: centerBox.pivoted ? pivotComp : flatComp
        }
        Component {
          id: flatComp
          BarZone {
            barWindow: root.barWin
            ids: BarConfig.center
            autoSep: true
            chromeless: centerBox.useBand
          }
        }
        Component {
          id: pivotComp
          RowLayout {
            id: pivotRow
            spacing: 0
            readonly property real sideW: Math.max(beforeZone.implicitWidth, afterZone.implicitWidth)
            Item {
              Layout.preferredWidth: pivotRow.sideW
              Layout.preferredHeight: Theme.barH - 12
              BarZone {
                id: beforeZone
                barWindow: root.barWin
                ids: centerBox.before
                autoSep: true
                stretch: true
                x: (parent.width - width) / 2
                width: stretch ? parent.width : implicitWidth
                anchors.verticalCenter: parent.verticalCenter
              }
            }
            BarSlot { modId: "~sep"; barWindow: root.barWin; blankSep: centerBox.before.length === 0; Layout.alignment: Qt.AlignVCenter }
            BarSlot { modId: "workspaces"; barWindow: root.barWin }
            BarSlot { modId: "~sep"; barWindow: root.barWin; blankSep: centerBox.after.length === 0; Layout.alignment: Qt.AlignVCenter }
            Item {
              Layout.preferredWidth: pivotRow.sideW
              Layout.preferredHeight: Theme.barH - 12
              BarZone {
                id: afterZone
                barWindow: root.barWin
                ids: centerBox.after
                autoSep: true
                stretch: true
                x: (parent.width - width) / 2
                width: stretch ? parent.width : implicitWidth
                anchors.verticalCenter: parent.verticalCenter
              }
            }
          }
        }
      }

      BarZone {
        id: rightZone
        barWindow: root.barWin
        ids: BarConfig.right
        chromeless: !BarConfig.modulePills
        spacing: 6
        width: Math.min(implicitWidth, z.sideMax)
        x: root.groupedMode
          ? centerBox.x + centerBox.width + root.clusterGap
          : parent.width - root.edgePad - width
        y: root.attached ? root.floatM : Math.max(0, (parent.height - height) / 2)
      }
    }
  }
}
