import Quickshell
import Quickshell.Wayland
import QtQuick
import qs

// Widgets de escritorio: una ventana por monitor en la capa Bottom (bajo las ventanas, sobre el wallpaper).
// Solo las columnas de tarjetas reciben el ratón (mask); el resto del escritorio queda libre.
Scope {
  id: root

  Variants {
    model: Quickshell.screens
    PanelWindow {
      id: win
      required property var modelData
      screen: modelData
      anchors { top: true; bottom: true; left: true; right: true }
      exclusiveZone: 0
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.namespace: "quickshell-desktop"
      WlrLayershell.keyboardFocus: menuOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

      property bool menuOpen: false
      property real menuX: 0
      property real menuY: 0
      property string menuPage: "root"
      property string targetKind: ""
      property string targetId: ""
      property string appQuery: ""

      function openMenu(x, y, kind, id) {
        menuX = x
        menuY = y
        menuPage = "root"
        targetKind = kind || ""
        targetId = id || ""
        appQuery = ""
        menuOpen = true
      }
      function sideAt(x, y) {
        const lower = y > height * 0.62
        const right = x > width * 0.5
        if (lower && right) return "bottomRight"
        if (lower) return "bottomLeft"
        return right ? "right" : "left"
      }
      readonly property var appHits: {
        const q = appQuery.trim().toLowerCase()
        if (q.length < 1) return []
        const out = []
        const vals = DesktopEntries.applications.values
        for (let i = 0; i < vals.length && out.length < 8; i++) {
          const e = vals[i]
          if (!e || e.noDisplay) continue
          const name = String(e.name || "")
          if (name.toLowerCase().indexOf(q) < 0 && String(e.id).toLowerCase().indexOf(q) < 0) continue
          out.push({ id: e.id, name: name, icon: e.icon || "" })
        }
        return out
      }

      // Toda la pantalla recibe el clic derecho. Las ventanas siguen encima (este layer es Bottom).
      mask: Region { item: hit }
      Item { id: hit; anchors.fill: parent }
      MouseArea {
        z: -1
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onPressed: mouse => win.openMenu(mouse.x, mouse.y, "", "")
      }

      readonly property real m: DeskConfig.margin
      readonly property real top: m   // la barra ya reserva su zona exclusiva

      // id -> componente
      Component { id: cProfile; ProfileCard {} }
      Component { id: cClock; ClockCard {} }
      Component { id: cBigClock; BigClock {} }
      Component { id: cMedia; MediaCard {} }
      Component { id: cWeather; WeatherCard {} }
      Component { id: cCalendar; CalendarCard {} }
      Component { id: cResources; ResourcesCard {} }
      Component { id: cConverter; ConverterCard {} }
      readonly property var registry: ({
        profile: cProfile, clock: cClock, bigclock: cBigClock, media: cMedia,
        weather: cWeather, calendar: cCalendar, resources: cResources, converter: cConverter
      })

      component Stack: Column {
        id: stack
        property string side: "left"
        spacing: DeskTheme.gap
        width: DeskTheme.colWidth
        Repeater {
          model: DeskConfig.list(stack.side)
          Loader {
            required property string modelData
            required property int index
            sourceComponent: win.registry[modelData]
            onLoaded: item.order = index
            MouseArea {
              anchors.fill: parent
              acceptedButtons: Qt.RightButton
              z: 10
              cursorShape: Qt.PointingHandCursor
              onPressed: mouse => win.openMenu(mapToItem(win, mouse.x, mouse.y).x, mapToItem(win, mouse.x, mouse.y).y, "widget", modelData)
            }
          }
        }
      }

      Stack { id: leftCol; side: "left"; x: win.m; y: win.top }
      Stack { id: rightCol; side: "right"; x: win.width - width - win.m; y: win.top }
      Stack { id: bottomRight; side: "bottomRight"; x: win.width - width - win.m; y: win.height - height - win.m }
      Stack { id: bottomLeft; side: "bottomLeft"; x: win.m; y: win.height - height - win.m }

      Repeater {
        model: DeskConfig.icons
        delegate: Item {
          id: icon
          required property var modelData
          readonly property var entry: DeskConfig.entryFor(modelData.id)
          z: 2
          x: modelData.x
          y: modelData.y
          width: 88
          height: 88
          visible: entry !== null
          Column {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            spacing: 4
            Image {
              anchors.horizontalCenter: parent.horizontalCenter
              width: 48
              height: 48
              sourceSize: Qt.size(96, 96)
              source: {
                const n = icon.entry ? String(icon.entry.icon || "") : ""
                if (n.startsWith("file:")) return n
                if (n.startsWith("/")) return "file://" + n
                return Quickshell.iconPath(n, "application-x-executable")
              }
            }
            Text {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
              text: icon.entry ? icon.entry.name : ""
              color: Theme.foreground
              style: Text.Outline
              styleColor: Qt.alpha(Theme.background, 0.85)
              font.family: Theme.fontSans
              font.pixelSize: 12
            }
          }
          MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
              if (mouse.button === Qt.RightButton) win.openMenu(icon.x + mouse.x, icon.y + mouse.y, "icon", icon.modelData.id)
              else if (icon.entry) icon.entry.execute()
            }
          }
        }
      }

      MouseArea {
        z: 40
        anchors.fill: parent
        visible: win.menuOpen
        enabled: win.menuOpen
        onPressed: mouse => { win.menuOpen = false; mouse.accepted = true }
      }

      component MenuRow: Rectangle {
        property string label: ""
        property string glyph: ""
        property string mark: ""
        signal picked()
        width: menuCol.width
        height: visible ? 34 : 0
        radius: Theme.radiusSmall
        color: rowMa.containsMouse ? Theme.hover : "transparent"
        Row {
          anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
          spacing: 8
          Text {
            text: glyph
            font.family: Theme.iconFont
            font.pixelSize: 18
            color: Theme.foreground
            anchors.verticalCenter: parent.verticalCenter
          }
          Text {
            text: label
            color: Theme.foreground
            font.family: Theme.fontSans
            font.pixelSize: 13
            width: Math.max(0, parent.width - 52)
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
          }
          Text {
            text: mark
            font.family: Theme.iconFont
            font.pixelSize: 16
            color: Theme.accent
            anchors.verticalCenter: parent.verticalCenter
          }
        }
        MouseArea {
          id: rowMa
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: parent.picked()
        }
      }

      Rectangle {
        id: menu
        z: 50
        visible: win.menuOpen
        width: 280
        height: menuCol.implicitHeight + 12
        x: Math.max(8, Math.min(Math.max(8, win.width - width - 8), win.menuX))
        y: Math.max(8, Math.min(Math.max(8, win.height - height - 8), win.menuY))
        radius: Theme.radiusSmall + 4
        color: Theme.glassPopup
        border.width: Theme.borderWidth
        border.color: Theme.glassEdge
        MouseArea { anchors.fill: parent; onPressed: mouse => mouse.accepted = true }

        Column {
          id: menuCol
          anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
          spacing: 1

          MenuRow {
            visible: win.menuPage !== "root"
            label: win.menuPage === "apps" ? "Aplicaciones" : "Widgets"
            glyph: "chevron_left"
            onPicked: win.menuPage = "root"
          }
          Rectangle {
            visible: win.menuPage === "apps"
            width: parent.width
            height: visible ? 34 : 0
            radius: Theme.radiusSmall
            color: Qt.alpha(Theme.foreground, 0.08)
            TextInput {
              id: appField
              anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
              verticalAlignment: TextInput.AlignVCenter
              color: Theme.foreground
              font.family: Theme.fontSans
              font.pixelSize: 13
              clip: true
              selectByMouse: true
              text: win.appQuery
              onTextChanged: if (win.appQuery !== text) win.appQuery = text
            }
          }
          Text {
            visible: win.menuPage === "apps" && win.appQuery.trim().length < 1
            width: parent.width
            height: visible ? 28 : 0
            leftPadding: 10
            verticalAlignment: Text.AlignVCenter
            text: "Escribe para buscar"
            color: Theme.muted
            font.family: Theme.fontSans
            font.pixelSize: 12
          }
          Text {
            visible: win.menuPage === "apps" && win.appQuery.trim().length >= 1 && win.appHits.length === 0
            width: parent.width
            height: visible ? 28 : 0
            leftPadding: 10
            verticalAlignment: Text.AlignVCenter
            text: "Nada con ese nombre"
            color: Theme.muted
            font.family: Theme.fontSans
            font.pixelSize: 12
          }

          MenuRow {
            visible: win.menuPage === "root"
            label: "Agregar widget"
            glyph: "widgets"
            mark: "chevron_right"
            onPicked: win.menuPage = "widgets"
          }
          MenuRow {
            visible: win.menuPage === "root"
            label: "Agregar aplicación"
            glyph: "apps"
            mark: "chevron_right"
            onPicked: { win.menuPage = "apps"; Qt.callLater(() => appField.forceActiveFocus()) }
          }
          MenuRow {
            visible: win.menuPage === "root" && win.targetKind === "widget"
            label: "Quitar widget"
            glyph: "delete"
            onPicked: { DeskConfig.toggleWidget(win.targetId, false); win.menuOpen = false }
          }
          MenuRow {
            visible: win.menuPage === "root" && win.targetKind === "icon"
            label: "Quitar icono"
            glyph: "delete"
            onPicked: { DeskConfig.removeIcon(win.targetId); win.menuOpen = false }
          }

          Repeater {
            model: win.menuPage === "widgets" ? DeskConfig.catalog : []
            MenuRow {
              required property var modelData
              label: modelData.name
              glyph: modelData.icon
              mark: DeskConfig.on(modelData.id) ? "check" : ""
              onPicked: {
                const on = !DeskConfig.on(modelData.id)
                DeskConfig.toggleWidget(modelData.id, on, on ? win.sideAt(win.menuX, win.menuY) : "")
                win.menuOpen = false
              }
            }
          }
          Repeater {
            model: win.menuPage === "apps" ? win.appHits : []
            MenuRow {
              required property var modelData
              label: modelData.name
              glyph: "apps"
              onPicked: {
                DeskConfig.addIcon(modelData.id, win.menuX - 20, win.menuY - 20)
                win.menuOpen = false
              }
            }
          }
        }
      }
    }
  }
}
