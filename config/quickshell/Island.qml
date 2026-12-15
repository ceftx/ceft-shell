import QtQuick

// Grupo de la barra: píldora tonal (groupBackground) o de vidrio (grouped/spread/capsule).
// Callers: BarSlot.qml (cada módulo). Schema: BarConfig.pillStyle / islandAttached.
// User plan: "Isla pegada al borde (layouts Impasto)".
// `attached`: a ras del borde (radios del lado pegado = 0), look notch.
Rectangle {
  id: root
  property Item inner: null
  property bool round: false
  property int pad: 12
  property real minWidth: 0
  property real extra: 0
  property bool bg: true
  property bool attached: false
  property bool chromeless: false

  readonly property bool vertical: BarConfig.vertical
  readonly property bool pills: BarConfig.pillStyle
  readonly property bool boxed: !chromeless && bg && BarConfig.modulePills
  readonly property real thick: BarConfig.thickness - 12 + (vertical ? 0 : extra)
  readonly property real innerLen: inner ? (vertical ? inner.implicitHeight : inner.implicitWidth) : 0
  readonly property real wanted: round ? thick : Math.max(minWidth, innerLen + pad * 2)

  readonly property bool attachTop: attached && !vertical && !BarConfig.isBottom
  readonly property bool attachBottom: attached && !vertical && BarConfig.isBottom
  readonly property real pillR: Math.min(Math.max(width, 1), Math.max(height, 1)) / 2

  implicitWidth: vertical ? thick : wanted
  implicitHeight: vertical ? wanted : thick
  // El fondo va en un hijo. Si el radio vive en este Rectangle, al animar el
  // ancho Qt deja el borde curvo del tamaño anterior cortando el relleno.
  color: "transparent"
  radius: 0
  border.width: 0
  visible: round || innerLen > 0

  Rectangle {
    z: -1
    anchors.fill: parent
    visible: root.boxed
    layer.enabled: root.boxed
    layer.smooth: true
    color: root.pills || Theme.groupAlpha <= 0 ? Theme.islandBg : Theme.groupBg
    topLeftRadius: root.attachTop ? 0 : root.pillR
    topRightRadius: root.attachTop ? 0 : root.pillR
    bottomLeftRadius: root.attachBottom ? 0 : root.pillR
    bottomRightRadius: root.attachBottom ? 0 : root.pillR
    border.width: root.boxed && !root.attached && (root.pills || Theme.groupAlpha <= 0) ? Theme.borderWidth : 0
    border.color: Theme.islandEdge
  }

  Behavior on implicitWidth { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
  Behavior on implicitHeight { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutCubic } }
  Behavior on color { ColorAnimation { duration: Theme.animFast } }
}
