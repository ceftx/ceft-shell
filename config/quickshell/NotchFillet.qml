import QtQuick
import QtQuick.Shapes

// Filete cóncavo donde la isla pegada se encuentra con el borde de la pantalla.
// Caller: BarRow.qml (banda del centro y banda capsule), junto al Rectangle de la isla.
// No hay otro componente que dibuje esa curva (Rectangle solo redondea hacia adentro).
// No lee ni escribe JSON. User: "la isla debe tener unas curvas como redondeado no terminar en un cuadrado hacia afuera".
Item {
  id: root
  property color color: Theme.islandBg
  property bool mirrored: false
  property bool flipY: false

  implicitWidth: 14
  implicitHeight: 14

  Shape {
    anchors.fill: parent
    // Al moverse con la barra, el renderer de curvas deja el arco anterior encima del fondo.
    layer.enabled: true
    layer.smooth: true
    preferredRendererType: Shape.CurveRenderer
    transform: Scale {
      xScale: root.mirrored ? -1 : 1
      yScale: root.flipY ? -1 : 1
      origin.x: root.width / 2
      origin.y: root.height / 2
    }
    ShapePath {
      strokeWidth: 0
      fillColor: root.color
      startX: 0
      startY: 0
      PathLine { x: root.width; y: 0 }
      PathAngleArc {
        centerX: root.width
        centerY: root.height
        radiusX: root.width
        radiusY: root.height
        startAngle: -90
        sweepAngle: -90
      }
      PathLine { x: 0; y: 0 }
    }
  }
}
