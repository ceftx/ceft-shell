import Quickshell
import QtQuick
import QtQuick.Layouts
import qs
import qs.desktop

// Temas de Plymouth (pantalla al montar y al apagar).
// El tema se aplica con `ceft-shell plymouth set`, que corre plymouth-set-default-theme -R.
// El hook y mkinitcpio -P solo corren si el usuario confirma «Agregar hook y regenerar».
// La entrada del bootloader no se reescribe: quiet splash se explica y se revisa, nada más.
CCPage {
  id: page
  title: "Arranque"
  subtitle: "Plymouth: la pantalla mientras el sistema monta y se apaga"

  property bool loaded: false
  property string parseError: ""
  property bool installed: false
  property bool hasCommand: false
  property string themesDir: "/usr/share/plymouth/themes"
  property var themes: []
  property string current: ""
  property string listError: ""
  property string statusError: ""
  property string hookFile: "/etc/mkinitcpio.conf"
  property bool hookExists: false
  property bool hookReadable: false
  property bool hookPresent: false
  property string hookLine: ""
  property bool cmdlineNow: false
  property var boot: []
  property string armedTheme: ""
  property bool armedHook: false
  property string jobKind: ""
  property string jobArg: ""
  property string termHint: ""
  property bool hasKitty: true

  function shq(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }

  function refresh() {
    if (status.running) return
    status.run(CCStore.cli + " plymouth --json")
  }

  function applyStatus(raw) {
    const clean = String(raw).replace(/\x1b\[[0-9;]*m/g, "").trim()
    const i = clean.indexOf("{")
    if (i < 0) {
      parseError = clean || "No pude leer el estado de Plymouth."
      loaded = true
      return
    }
    let d
    try { d = JSON.parse(clean.slice(i)) } catch (e) {
      parseError = "No pude leer el estado de Plymouth."
      loaded = true
      return
    }
    parseError = ""
    installed = !!d.installed
    hasCommand = !!d.has_command
    themesDir = String(d.themes_dir || "/usr/share/plymouth/themes")
    themes = Array.isArray(d.themes) ? d.themes : []
    current = String(d.current || "")
    listError = String(d.list_error || "")
    statusError = String(d.error || "")
    hookFile = String(d.hook_file || "/etc/mkinitcpio.conf")
    hookExists = !!d.hook_exists
    hookReadable = !!d.hook_readable
    hookPresent = !!d.hook_present
    hookLine = String(d.hook_line || "")
    cmdlineNow = !!d.cmdline_now
    boot = Array.isArray(d.boot) ? d.boot : []
    loaded = true
  }

  readonly property string themesNote: {
    if (!loaded || parseError !== "") return ""
    if (statusError !== "") return statusError
    if (!installed)
      return "Plymouth no está instalado. Sin ese paquete no hay pantalla de arranque ni de apagado.\nInstalalo con: sudo pacman -S plymouth\nDespués apretá Actualizar."
    if (!hasCommand)
      return "No encuentro plymouth-set-default-theme. No puedo cambiar el tema."
    if (themes.length === 0 && listError !== "")
      return "No pude listar los temas: " + listError
    if (themes.length === 0)
      return "No hay temas en " + themesDir + "."
    if (listError !== "")
      return "plymouth-set-default-theme --list falló (" + listError + "). Muestro los de " + themesDir + "."
    if (current !== "") {
      let listed = false
      for (let i = 0; i < themes.length; i++) if (themes[i] === current) listed = true
      if (!listed) return "El tema en uso («" + current + "») no está entre los instalados."
    }
    return ""
  }

  readonly property string themeBody: {
    if (armedTheme === "") return ""
    const from = current !== "" ? "«" + current + "»" : "ninguno"
    let t = "El tema de Plymouth va a pasar de " + from + " a «" + armedTheme + "». Se guarda como tema por defecto y se regenera el initramfs. La entrada del bootloader no se modifica."
    if (hookExists && hookReadable && !hookPresent)
      t += " El hook plymouth todavía no está en mkinitcpio, así que regenerar el initramfs no alcanza para mostrar la pantalla: agregalo abajo."
    return t
  }

  readonly property string hookBody: {
    if (!armedHook) return ""
    const edit = hookReadable
      ? "Se agrega el hook plymouth en " + hookFile + " (después de udev, o de systemd si no hay udev). "
      : "No pude leer " + hookFile + " sin permisos. Si el hook plymouth no está, se agrega después de udev. "
    return edit + "Después se ejecuta mkinitcpio -P. Si el archivo cambia, se guarda una copia al lado con el sufijo .ceft-backup-fecha. El bootloader no se toca."
  }

  readonly property bool canSet: installed && hasCommand && !job.running
  readonly property bool showHookButton: loaded && parseError === "" && installed && hookExists && !hookPresent

  readonly property var bootNotes: {
    if (!loaded || parseError !== "") return []
    const out = []
    out.push({
      ok: cmdlineNow,
      text: cmdlineNow
        ? "Este arranque ya incluye quiet splash."
        : "Este arranque no trae quiet splash en la línea del kernel."
    })
    if (boot.length === 0)
      out.push({ ok: false, text: "No encontré limine.conf, entradas de systemd-boot ni /etc/default/grub para revisarlas." })
    for (const b of boot) {
      const path = String(b.path || "")
      if (!b.readable) out.push({ ok: false, text: "No pude leer " + path + "." })
      else if (!b.lines) out.push({ ok: false, text: path + " no tiene una línea de kernel para revisar." })
      else if (b.with_splash === b.lines) out.push({ ok: true, text: path + " ya incluye quiet splash." })
      else if (!b.with_splash) out.push({ ok: false, text: path + " no incluye quiet splash." })
      else out.push({ ok: false, text: path + ": " + b.with_splash + " de " + b.lines + " líneas del kernel incluyen quiet splash." })
    }
    return out
  }

  readonly property string hookNote: {
    if (!loaded || parseError !== "") return ""
    if (!installed) return "Cuando instales Plymouth, el hook tiene que estar en " + hookFile + " para que entre en el initramfs."
    if (!hookExists) return "No existe " + hookFile + ", así que no puedo revisar el hook plymouth."
    if (!hookReadable) return "No pude leer " + hookFile + "."
    if (hookPresent) return "El hook plymouth ya está en mkinitcpio. Al elegir un tema, plymouth-set-default-theme -R regenera el initramfs."
    return "El hook plymouth no está en mkinitcpio. Sin ese hook, regenerar el initramfs no mete a Plymouth en la imagen de arranque."
  }

  function confirmTheme() {
    const name = armedTheme
    if (!name || job.running) return
    armedTheme = ""
    armedHook = false
    termHint = ""
    jobKind = "theme"
    jobArg = name
    job.run(CCStore.cli + " plymouth set " + shq(name))
  }

  function confirmHook() {
    if (job.running) return
    armedTheme = ""
    armedHook = false
    termHint = ""
    jobKind = "hook"
    jobArg = ""
    job.run(CCStore.cli + " plymouth initramfs")
  }

  function openTerminal() {
    const tail = jobKind === "hook" ? ["plymouth", "initramfs"] : ["plymouth", "set", jobArg]
    if (!hasKitty) {
      termHint = "Hace falta la contraseña de administrador. En una terminal:\nceft-shell " + tail.join(" ")
      return
    }
    termHint = ""
    CCState.open = false
    Quickshell.execDetached(["kitty", "--title", "ceft-shell · Plymouth", "--hold", "-e", CCStore.cli].concat(tail))
  }

  function finishJob(c, out) {
    const clean = String(out).replace(/\x1b\[[0-9;]*m/g, "")
    if (c === 2 && clean.indexOf("NEED_TTY") >= 0) {
      openTerminal()
      return
    }
    const lines = clean.trim().split("\n").filter(s => s.trim() !== "")
    const last = (lines.length ? lines[lines.length - 1] : "").replace(/^\s*[✓✗!]\s*/, "")
    if (c === 0) {
      CCStore.notify(last || "Listo", false)
      refresh()
    } else CCStore.notify(last || ("Falló (código " + c + ")"), true)
  }

  function logTail(raw) {
    const clean = String(raw || "").replace(/\x1b\[[0-9;]*m/g, "").trim()
    if (clean === "") return job.running ? "Ejecutando…" : ""
    const lines = clean.split("\n")
    return lines.slice(Math.max(0, lines.length - 40)).join("\n")
  }

  CCRun { id: status; onFinished: (c, out) => page.applyStatus(out) }
  CCRun { id: job; onFinished: (c, out) => page.finishJob(c, out) }
  CCRun { id: kittyCheck; onFinished: (c) => page.hasKitty = c === 0 }

  Component.onCompleted: {
    kittyCheck.run("command -v kitty")
    page.refresh()
  }

  Text {
    visible: !page.loaded && page.parseError === ""
    Layout.fillWidth: true
    text: "Leyendo temas de Plymouth…"
    color: DeskTheme.textMuted
    font.family: Theme.fontSans
    font.pixelSize: 13
  }
  Text {
    visible: page.parseError !== ""
    Layout.fillWidth: true
    text: page.parseError
    wrapMode: Text.WordWrap
    color: Theme.yellow
    font.family: Theme.fontSans
    font.pixelSize: 13
  }

  CCGroup {
    visible: page.loaded && page.parseError === ""
    title: "Temas"
    icon: "image"
    subtitle: page.current !== "" ? "En uso: " + page.current : (page.installed ? "Ningún tema elegido" : "Plymouth no está instalado")
    headerExtra: [
      CCButton {
        compact: true; icon: "refresh"; label: "Actualizar"
        busy: status.running
        enabled: !job.running
        onClicked: { page.armedTheme = ""; page.armedHook = false; page.refresh() }
      }
    ]
    Text {
      visible: page.themesNote !== ""
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.topMargin: 14
      Layout.bottomMargin: page.themes.length === 0 && page.armedTheme === "" ? 16 : 4
      text: page.themesNote
      wrapMode: Text.WordWrap
      color: Theme.yellow
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    Repeater {
      model: page.themes
      CCRow {
        required property string modelData
        required property int index
        label: modelData
        desc: modelData === page.current ? "En uso" : ""
        icon: modelData === page.current ? "check_circle" : "image"
        last: index === page.themes.length - 1 && page.armedTheme === ""
        CCButton {
          visible: modelData !== page.current && page.hasCommand
          icon: page.armedTheme === modelData ? "priority_high" : "check"
          label: page.armedTheme === modelData ? "Elegido" : "Usar"
          primary: page.armedTheme === modelData
          enabled: page.canSet
          onClicked: {
            page.armedHook = false
            page.armedTheme = page.armedTheme === modelData ? "" : modelData
          }
        }
      }
    }
    Rectangle {
      visible: page.armedTheme !== ""
      Layout.fillWidth: true
      Layout.leftMargin: 14; Layout.rightMargin: 14; Layout.bottomMargin: 14; Layout.topMargin: 8
      implicitHeight: themeCol.implicitHeight + 28
      radius: 14
      color: Qt.alpha(Theme.background, 0.55)
      border.width: 1
      border.color: Qt.alpha(Theme.accent, 0.55)
      Column {
        id: themeCol
        x: 14; y: 14
        width: parent.width - 28
        spacing: 8
        Text {
          width: themeCol.width
          text: page.themeBody
          wrapMode: Text.WordWrap
          color: Theme.foreground
          font.family: Theme.fontSans
          font.pixelSize: 13
        }
        Text {
          width: themeCol.width
          text: "plymouth-set-default-theme -R " + page.armedTheme
          wrapMode: Text.WrapAnywhere
          color: Theme.accent
          font.family: Theme.font
          font.pixelSize: 12
        }
        Row {
          spacing: 8
          CCButton { label: "Cancelar"; enabled: !job.running; onClicked: page.armedTheme = "" }
          CCButton {
            primary: true; icon: "check"; label: "Confirmar"
            busy: job.running && page.jobKind === "theme"
            enabled: page.canSet
            onClicked: page.confirmTheme()
          }
        }
      }
    }
  }

  CCGroup {
    visible: page.loaded && page.parseError === ""
    title: "Para que se vea"
    icon: "info"
    subtitle: "quiet splash en el kernel, y el hook plymouth en el initramfs"
    Text {
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.topMargin: 14
      text: "Plymouth se muestra al montar y al apagar solo si la entrada del kernel lleva quiet splash. Hay que agregarlo a mano en el bootloader. Este módulo no reescribe esa entrada."
      wrapMode: Text.WordWrap
      color: Theme.foreground
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    Repeater {
      model: page.bootNotes
      RowLayout {
        required property var modelData
        Layout.fillWidth: true
        Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.topMargin: 8
        spacing: 10
        Icon {
          name: modelData.ok ? "check_circle" : "warning"
          fill: 1
          font.pixelSize: 18
          color: modelData.ok ? Theme.green : Theme.yellow
          Layout.alignment: Qt.AlignTop
        }
        Text {
          Layout.fillWidth: true
          text: modelData.text
          wrapMode: Text.WordWrap
          color: Theme.foreground
          font.family: Theme.fontSans
          font.pixelSize: 13
        }
      }
    }
    Text {
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.topMargin: 14
      Layout.bottomMargin: page.hookLine === "" && !page.showHookButton && !page.armedHook ? 16 : 0
      text: page.hookNote
      wrapMode: Text.WordWrap
      color: Theme.foreground
      font.family: Theme.fontSans
      font.pixelSize: 13
    }
    Text {
      visible: page.hookLine !== ""
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.topMargin: 6
      Layout.bottomMargin: !page.showHookButton && !page.armedHook ? 16 : 0
      text: page.hookLine
      wrapMode: Text.Wrap
      color: DeskTheme.textMuted
      font.family: Theme.font
      font.pixelSize: 12
    }
    Rectangle {
      visible: page.armedHook
      Layout.fillWidth: true
      Layout.leftMargin: 14; Layout.rightMargin: 14; Layout.topMargin: 10; Layout.bottomMargin: 14
      implicitHeight: hookCol.implicitHeight + 28
      radius: 14
      color: Qt.alpha(Theme.background, 0.55)
      border.width: 1
      border.color: Qt.alpha(Theme.accent, 0.55)
      Column {
        id: hookCol
        x: 14; y: 14
        width: parent.width - 28
        spacing: 8
        Text {
          width: hookCol.width
          text: page.hookBody
          wrapMode: Text.WordWrap
          color: Theme.foreground
          font.family: Theme.fontSans
          font.pixelSize: 13
        }
        Text {
          width: hookCol.width
          text: "mkinitcpio -P"
          color: Theme.accent
          font.family: Theme.font
          font.pixelSize: 12
        }
        Row {
          spacing: 8
          CCButton { label: "Cancelar"; enabled: !job.running; onClicked: page.armedHook = false }
          CCButton {
            primary: true; icon: "check"; label: "Confirmar"
            busy: job.running && page.jobKind === "hook"
            enabled: !job.running
            onClicked: page.confirmHook()
          }
        }
      }
    }
    RowLayout {
      visible: page.showHookButton && !page.armedHook
      Layout.fillWidth: true
      Layout.leftMargin: 18; Layout.rightMargin: 18; Layout.topMargin: 12; Layout.bottomMargin: 16
      Item { Layout.fillWidth: true }
      CCButton {
        icon: "build"
        label: "Agregar hook y regenerar"
        enabled: !job.running
        onClicked: { page.armedTheme = ""; page.armedHook = true }
      }
    }
  }

  Text {
    visible: page.termHint !== ""
    Layout.fillWidth: true
    text: page.termHint
    wrapMode: Text.WordWrap
    color: Theme.yellow
    font.family: Theme.fontSans
    font.pixelSize: 13
  }

  Rectangle {
    visible: (job.running || job.done) && job.output.indexOf("NEED_TTY") < 0
    Layout.fillWidth: true
    implicitHeight: Math.min(220, logText.implicitHeight + 28)
    radius: 14
    color: Qt.alpha(Theme.background, 0.55)
    border.width: 1
    border.color: job.running ? Qt.alpha(Theme.accent, 0.5) : (job.ok ? Qt.alpha(Theme.green, 0.5) : Qt.alpha(Theme.active, 0.5))
    clip: true
    Text {
      id: logText
      x: 14; y: 14
      width: parent.width - 28
      text: page.logTail(job.output)
      wrapMode: Text.WrapAnywhere
      color: DeskTheme.textMuted
      font.family: Theme.font
      font.pixelSize: 12
    }
  }
}
