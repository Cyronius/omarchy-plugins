pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Ui

// Live grid of the active workspace's windows over a still, blurred wallpaper (2026-12-04).
Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool opened: false
  readonly property string activeAddress: Hyprland.activeToplevel
    ? root.safeAddress(Hyprland.activeToplevel.address) : ""


  // Dimming over the blurred wallpaper, then the white wash on top.
  property real scrimAlpha: 0.42
  property real whiteAlpha: 0.14

  // Connector -> workspace block, and workspace id -> name, shared with the bar.
  property var blocks: ({})
  property var titles: ({})

  // Append the focused window's title to a named workspace in the heading.
  property bool showWindowTitle: false
  readonly property int maxNameLength: 80

  // Tile order frozen at open, so focusing a tile does not reshuffle the grid.
  property var windowOrder: []

  property bool editingName: false

  // Workspace being renamed, so switching mid-edit still saves to the right one.
  property int renameId: -1

  readonly property string pluginId: root.manifest && root.manifest.id
    ? String(root.manifest.id)
    : "cyrus.window-preview"
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME")
    || Quickshell.env("HOME") + "/.local/state") + "/omarchy"

  // Pinned to the overlay's screen: with focus following the mouse, the focused monitor can change.
  readonly property var monitor: panel.targetScreen
    ? Hyprland.monitorFor(panel.targetScreen)
    : Hyprland.focusedMonitor
  readonly property string monitorName: root.monitor ? String(root.monitor.name) : ""
  readonly property int workspaceId: root.monitor && root.monitor.activeWorkspace
    ? root.monitor.activeWorkspace.id
    : -1

  // Every monitor has a block of ten workspaces, numbered 1-10 like the bar.
  readonly property int slots: 10
  readonly property int block: {
    var known = root.blocks[root.monitorName]
    if (known !== undefined) return known
    return root.workspaceId > 0 ? root.blockOf(root.workspaceId) : 0
  }
  readonly property var workspaceIds: root.listWorkspaceIds()

  readonly property string workspaceName: {
    var name = root.titles[String(root.workspaceId)]
    return name ? String(name) : ""
  }

  // The focused window on this workspace, or the one focused there last.
  readonly property string windowTitle: root.windows.length > 0
    ? String(root.windows[0].title) : ""

  readonly property string workspaceTitle: {
    var name = root.workspaceName
    var title = root.windowTitle
    if (name && root.showWindowTitle && title) return name + " · " + title
    if (name) return name
    // A blank name shows the current window, like the bar label.
    if (title) return title
    return root.workspaceId > 0 ? "Workspace " + root.slotOf(root.workspaceId) : "Workspace"
  }

  readonly property var windows: root.workspaceWindows()
  readonly property int count: root.windows.length
  readonly property real gap: Style.space(18)
  readonly property real captionHeight: Style.space(30)
  readonly property var plan: root.gridPlan(root.count, stage.width, stage.height, root.gap,
    root.captionHeight)

  onWorkspaceIdChanged: {
    root.editingName = false
    if (!root.opened) return
    root.refreshWindowOrder()
  }

  function blockOf(id) {
    return Math.floor((id - 1) / root.slots)
  }

  function slotOf(id) {
    return (id - 1) % root.slots + 1
  }

  function readBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  function readTitles(text) {
    try {
      var parsed = JSON.parse(String(text || "{}"))
      root.titles = parsed && typeof parsed === "object" ? parsed : {}
    } catch (error) {
      root.titles = {}
    }
  }

  function readSettings(text) {
    try {
      var parsed = JSON.parse(String(text || "{}"))
      root.showWindowTitle = !!(parsed && parsed.showWindowTitle)
    } catch (error) {
      root.showWindowTitle = false
    }
  }

  function saveSettings() {
    settingsFile.setText(JSON.stringify({ showWindowTitle: root.showWindowTitle }, null, 2) + "\n")
  }

  function setShowWindowTitle(value) {
    root.showWindowTitle = value === true || value === "true"
    root.saveSettings()
  }

  function startEditing() {
    root.editingName = true
    Qt.callLater(function() {
      renameField.text = root.workspaceName
      renameField.forceActiveFocus()
      renameField.selectAll()
    })
  }

  function stopEditing() {
    root.editingName = false
  }

  // Same file the workspace-title bar widget uses, so both stay in step.
  function saveName(name) {
    var id = root.renameId > 0 ? root.renameId : root.workspaceId
    if (id < 0) return
    root.renameId = -1
    var clean = String(name || "").replace(/[\r\n\t]+/g, " ").trim().slice(0, root.maxNameLength)
    var current = root.titles[String(id)]
    if (clean === (current ? String(current) : "")) return
    var next = Object.assign({}, root.titles)
    if (clean === "") delete next[String(id)]
    else next[String(id)] = clean
    root.titles = next
    titlesFile.setText(JSON.stringify(next, null, 2) + "\n")
  }

  // The monitor's first five workspaces plus any others in its block, like the bar.
  function listWorkspaceIds() {
    var base = root.block * root.slots
    var ids = [base + 1, base + 2, base + 3, base + 4, base + 5]
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id <= 0 || root.blockOf(id) !== root.block || ids.indexOf(id) !== -1) continue
      ids.push(id)
    }
    ids.sort(function(left, right) { return left - right })
    return ids
  }

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }
    return null
  }

  function safeAddress(value) {
    var text = String(value === undefined || value === null ? "" : value).toLowerCase()
    // Quickshell's HyprlandToplevel.address has no 0x prefix; IPC objects do.
    if (/^[0-9a-f]{1,16}$/.test(text)) text = "0x" + text
    return /^0x[0-9a-f]{1,16}$/.test(text) ? text : ""
  }

  function windowIcon(appId) {
    var entry = appId ? DesktopEntries.heuristicLookup(appId) : null
    var name = entry && entry.icon ? entry.icon : appId
    var path = name ? Quickshell.iconPath(name, true) : ""
    return path ? path : Quickshell.iconPath("application-x-executable", true)
  }

  function workspaceWindows() {
    var workspace = root.workspaceId
    if (workspace < 0) return []

    var found = root.workspaceById(workspace)
    var values = found && found.toplevels
      ? found.toplevels.values
      : (Hyprland.toplevels ? Hyprland.toplevels.values : [])

    var out = []
    for (var i = 0; i < values.length; i++) {
      var toplevel = values[i]
      var ipc = toplevel ? toplevel.lastIpcObject : null
      if (!toplevel || !ipc) continue
      if (toplevel.workspace && toplevel.workspace.id !== workspace) continue
      if (ipc.mapped === false || ipc.hidden === true) continue

      var address = root.safeAddress(ipc.address || toplevel.address)
      if (!address) continue

      var appId = String(ipc["class"] || "")
      var title = String(ipc.title || toplevel.title || appId || "")
      var order = Number(ipc.focusHistoryID)
      out.push({
        address: address,
        appId: appId,
        title: title ? title : "Window",
        order: isFinite(order) ? order : 1e6,
        toplevel: toplevel,
        icon: root.windowIcon(appId)
      })
    }

    out.sort(function(left, right) {
      // Focusing a window rewrites focusHistoryID; keep the order captured at open.
      var order = root.windowOrder
      var rankLeft = order ? order.indexOf(left.address) : -1
      var rankRight = order ? order.indexOf(right.address) : -1
      if (rankLeft === -1) rankLeft = order ? order.length : 1e6
      if (rankRight === -1) rankRight = order ? order.length : 1e6
      if (rankLeft !== rankRight) return rankLeft - rankRight
      return left.order - right.order
    })
    return out
  }

  function refreshWindowOrder() {
    var list = root.workspaceWindows()
    var addresses = []
    for (var i = 0; i < list.length; i++) addresses.push(list[i].address)
    root.windowOrder = addresses
  }

  // Pick the column count that gives the largest 16:9 tile with a caption.
  function gridPlan(windowCount, availableWidth, availableHeight, spacing, caption) {
    if (windowCount <= 0 || availableWidth <= 0 || availableHeight <= 0)
      return { columns: 1, rows: 1, width: 0, height: 0 }

    var best = null
    for (var columns = 1; columns <= windowCount; columns++) {
      var rows = Math.ceil(windowCount / columns)
      var cellWidth = (availableWidth - spacing * (columns - 1)) / columns
      // Every row repeats the caption strip, so reserve one per row.
      var cellHeight = (availableHeight - spacing * (rows - 1)) / rows - caption
      if (cellWidth <= 0 || cellHeight <= 0) continue

      var scale = Math.min(cellWidth / 16, cellHeight / 9)
      if (!best || scale > best.scale) best = { scale: scale, columns: columns, rows: rows }
    }

    if (!best) return { columns: 1, rows: windowCount, width: 1, height: caption + 1 }
    return {
      columns: best.columns,
      rows: best.rows,
      width: best.scale * 16,
      height: best.scale * 9 + caption
    }
  }

  function open(payloadJson) {
    Hyprland.refreshMonitors()
    Hyprland.refreshWorkspaces()
    Hyprland.refreshToplevels()
    if (!root.opened) warpGuard.running = true
    root.opened = true
    root.windowOrder = []
    root.refreshWindowOrder()
  }

  function close() {
    if (root.opened) root.restoreWarps()
    root.opened = false
    hoverFocus.stop()
  }

  // Focus warps the pointer onto another tile, which would focus that window and loop.
  property bool savedNoWarps: false

  Process {
    id: warpGuard
    command: ["sh", "-c", "hyprctl -j getoption cursor:no_warps;"
      + " hyprctl eval 'hl.config({ cursor = { no_warps = true } })' >/dev/null"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          root.savedNoWarps = JSON.parse(text.split("\n")[0]).bool === true
        } catch (error) {
          root.savedNoWarps = false
        }
      }
    }
  }

  function restoreWarps() {
    Quickshell.execDetached(["hyprctl", "eval",
      "hl.config({ cursor = { no_warps = " + (root.savedNoWarps ? "true" : "false") + " } })"])
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function") root.shell.hide(root.pluginId)
  }

  // The overlay stays open and shows the new workspace's windows.
  function switchWorkspace(id) {
    var target = Number(id)
    if (!(target > 0)) return
    Hyprland.dispatch('hl.dsp.focus({ workspace = "' + target + '" })')
  }

  // Resting on a tile focuses its window; the short dwell skips tiles passed over.
  Timer {
    id: hoverFocus
    interval: 120
    repeat: false
    property string target: ""
    onTriggered: root.focusWindow(hoverFocus.target)
  }

  function hoverWindow(address) {
    var target = root.safeAddress(address)
    if (root.editingName || !target) return
    if (hoverFocus.running && hoverFocus.target === target) return
    var active = Hyprland.activeToplevel
    if (active && root.safeAddress(active.address) === target) return
    hoverFocus.target = target
    hoverFocus.restart()
  }

  function focusWindow(address) {
    var target = root.safeAddress(address)
    if (!target || !root.opened) return
    var active = Hyprland.activeToplevel
    if (active && root.safeAddress(active.address) === target) return
    Hyprland.dispatch('hl.dsp.focus({ window = "address:' + target + '" })')
  }

  // Focus, set full width like Super+Alt+F, and close.
  function activateWindow(address) {
    var target = root.safeAddress(address)
    if (!target) return

    if (renameField && renameField.activeFocus) renameField.focus = false

    Hyprland.dispatch('hl.dsp.focus({ window = "address:' + target + '" })')
    Hyprland.dispatch('hl.dsp.window.fullscreen({ window = "address:' + target
      + '", mode = "maximized", action = "set" })')
    root.dismiss()
  }

  // Debug: omarchy-shell shell call cyrus.window-preview describe x
  function describe(arg) {
    return JSON.stringify({
      opened: root.opened,
      monitor: root.monitorName,
      workspaceId: root.workspaceId,
      workspaceTitle: root.workspaceTitle,
      workspaceName: root.workspaceName,
      fieldText: renameField ? renameField.text : "",
      windowTitle: root.windowTitle,
      showWindowTitle: root.showWindowTitle,
      block: root.block,
      workspaceIds: root.workspaceIds,
      panel: [panel.width, panel.height],
      stage: [stage.width, stage.height],
      switcher: [switcher.width, switcher.height, switcher.y],
      heading: [heading.width, heading.height, heading.y],
      footer: [footer.width, footer.height, footer.y],
      plan: root.plan,
      colors: [Color.background, Color.menu.background, Color.menu.text, Color.accent].map(String),
      activeAddress: root.activeAddress,
      windows: root.windows.map(function(w) {
        return { address: w.address, appId: w.appId, title: w.title, live: !!w.toplevel.wayland }
      })
    })
  }

  FileView {
    path: root.stateDir + "/monitor-workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  FileView {
    id: titlesFile
    path: root.stateDir + "/workspace-titles.json"
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readTitles(text())
    onLoadFailed: root.readTitles("")
  }

  FileView {
    id: settingsFile
    path: root.stateDir + "/window-preview.json"
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readSettings(text())
    onLoadFailed: root.readSettings("")
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    shownKeyboardFocus: root.editingName ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "cyrus-window-preview"

    // Theme colour until the wallpaper loads; decoded small since it is blurred anyway.
    Rectangle {
      anchors.fill: parent
      color: Color.background
    }

    Image {
      id: wallpaper
      anchors.fill: parent
      visible: false
      source: root.opened ? "file://" + root.stateDir + "/current/background" : ""
      sourceSize.width: Math.max(1, Math.round(panel.width / 4))
      sourceSize.height: Math.max(1, Math.round(panel.height / 4))
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
      smooth: true
    }

    MultiEffect {
      anchors.fill: parent
      source: wallpaper
      visible: wallpaper.status === Image.Ready
      blurEnabled: true
      blur: 1.0
      blurMax: 48
      autoPaddingEnabled: false
    }

    // The scrim dims the wallpaper; the white on top is the "touch".
    Rectangle {
      anchors.fill: parent
      color: Util.alpha(Color.background, root.scrimAlpha)
    }

    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(1, 1, 1, root.whiteAlpha)
    }

    // Clicking the backdrop commits a rename; only the Super tap closes the overlay.
    MouseArea {
      anchors.fill: parent
      onClicked: if (renameField && renameField.activeFocus) renameField.focus = false
    }

    Row {
      id: switcher
      anchors.top: parent.top
      anchors.topMargin: Style.space(28)
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(6)

      Repeater {
        model: root.workspaceIds

        Rectangle {
          id: pill
          required property int index
          required property int modelData

          readonly property var workspace: root.workspaceById(pill.modelData)
          readonly property bool occupied: pill.workspace !== null
            && pill.workspace.toplevels.values.length > 0
          readonly property bool shown: pill.modelData === root.workspaceId
          readonly property int slot: root.slotOf(pill.modelData)
          readonly property bool hovered: pillArea.containsMouse

          width: Style.space(30)
          height: Style.space(30)
          radius: Math.max(2, Style.cornerRadius)
          color: pill.shown ? Color.menu.text : Util.alpha(Color.menu.background, 0.88)
          border.width: 1
          border.color: pill.shown || pill.hovered
            ? Color.menu.text
            : Util.alpha(Color.menu.text, 0.22)
          opacity: pill.shown || pill.occupied ? 1 : 0.55

          Behavior on opacity {
            NumberAnimation { duration: 120 }
          }

          Text {
            anchors.centerIn: parent
            text: pill.slot === root.slots ? "0" : String(pill.slot)
            color: pill.shown ? Color.menu.background : Color.menu.text
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.body
            textFormat: Text.PlainText
          }

          MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: pill.shown ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: if (!pill.shown) root.switchWorkspace(pill.modelData)
          }
        }
      }
    }

    // Click the heading to rename; blank falls back to the current window's title.
    Rectangle {
      id: heading
      anchors.top: switcher.bottom
      anchors.topMargin: Style.space(14)
      anchors.horizontalCenter: parent.horizontalCenter
      width: Style.space(540)
      height: headingColumn.implicitHeight + Style.space(20)
      radius: Math.max(2, Style.cornerRadius)
      color: Util.alpha(Color.menu.background, 0.86)
      border.width: 1
      border.color: root.editingName
        ? Util.alpha(Color.accent, 0.9)
        : Util.alpha(Color.menu.text, 0.16)

      Column {
        id: headingColumn
        anchors.fill: parent
        anchors.leftMargin: Style.space(16)
        anchors.rightMargin: Style.space(16)
        anchors.topMargin: Style.space(10)
        anchors.bottomMargin: Style.space(10)
        spacing: Style.space(7)

        Text {
          id: headingDisplay
          width: parent.width
          visible: !root.editingName
          text: root.workspaceTitle
          color: Color.menu.text
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.title
          textFormat: Text.PlainText
          elide: Text.ElideRight
          horizontalAlignment: Text.AlignHCenter

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.editingName = true
              renameField.text = root.workspaceName
              renameField.forceActiveFocus()
              renameField.selectAll()
            }
          }
        }

        Row {
          id: headingEditor
          width: parent.width
          spacing: Style.space(10)
          visible: root.editingName

          TextField {
            id: renameField
            width: parent.width - titleToggle.width - parent.spacing
            placeholderText: "Name this workspace (blank shows the window)"
            maximumLength: root.maxNameLength
            foreground: Color.menu.text
            verticalPadding: Style.spacing.inputPaddingY

            Binding {
              target: renameField
              property: "text"
              value: root.workspaceName
              when: !renameField.activeFocus && root.editingName
            }

            onActiveFocusChanged: if (activeFocus) root.renameId = root.workspaceId

            onEditingFinished: {
              root.saveName(renameField.text)
              root.editingName = false
              renameField.focus = false
            }
            Keys.onEscapePressed: function(event) {
              renameField.text = root.workspaceName
              root.editingName = false
              renameField.focus = false
              event.accepted = true
            }
          }

          Item {
            id: titleToggle
            width: titleToggleRow.implicitWidth
            height: renameField.height

            Row {
              id: titleToggleRow
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(7)

              Rectangle {
                width: Style.space(16)
                height: Style.space(16)
                radius: Math.max(2, Style.cornerRadius > 0 ? Style.space(4) : 0)
                color: root.showWindowTitle ? Color.accent : "transparent"
                border.width: 1
                border.color: root.showWindowTitle
                  ? Color.accent
                  : Util.alpha(Color.menu.text, 0.5)

                Text {
                  anchors.centerIn: parent
                  visible: root.showWindowTitle
                  text: "\u2713"
                  color: Color.menu.background
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "window title"
                color: Color.menu.text
                opacity: titleToggleArea.containsMouse ? 1 : 0.8
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.caption
                textFormat: Text.PlainText
              }
            }

            MouseArea {
              id: titleToggleArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setShowWindowTitle(!root.showWindowTitle)
            }
          }
        }
      }
    }

    Item {
      id: stage
      anchors.top: heading.bottom
      anchors.topMargin: Style.space(14)
      anchors.bottom: footer.top
      anchors.bottomMargin: Style.space(10)
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: Style.space(48)
      anchors.rightMargin: Style.space(48)

      Grid {
        id: grid
        anchors.centerIn: parent
        columns: Math.max(1, root.plan.columns)
        spacing: root.gap

        // Keyed by address: rebuilding a tile restarts its capture, which flashed on every focus change.
        Repeater {
          model: ScriptModel {
            values: root.windows
            objectProp: "address"
          }

          Item {
            id: card
            required property int index
            required property var modelData

            // Outlined when it is the window your keys go to.
            readonly property bool selected: root.activeAddress === card.modelData.address

            width: root.plan.width
            height: root.plan.height

            // Capture only while shown: a mounted ScreencopyView keeps recording.
            Rectangle {
              id: frame
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.right: parent.right
              height: card.height - root.captionHeight
              radius: Math.max(2, Style.cornerRadius)
              color: Util.alpha(Color.menu.background, 0.92)
              clip: true

              Loader {
                id: live
                anchors.fill: parent
                anchors.margins: 1
                active: root.opened && !!card.modelData.toplevel.wayland

                sourceComponent: ScreencopyView {
                  id: preview
                  anchors.centerIn: parent
                  captureSource: card.modelData.toplevel.wayland
                  live: true
                  paintCursor: false

                  readonly property real cover: Math.max(
                    parent.width / Math.max(1, preview.sourceSize.width),
                    parent.height / Math.max(1, preview.sourceSize.height))

                  width: preview.sourceSize.width > 0 && preview.sourceSize.height > 0
                    ? preview.sourceSize.width * preview.cover
                    : parent.width
                  height: preview.sourceSize.width > 0 && preview.sourceSize.height > 0
                    ? preview.sourceSize.height * preview.cover
                    : parent.height
                }
              }

              // XWayland windows cannot be captured; show their icon.
              Image {
                anchors.centerIn: parent
                visible: !live.active
                source: card.modelData.icon
                width: Style.space(56)
                height: Style.space(56)
                sourceSize.width: width
                sourceSize.height: height
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
              }

              // The border goes on top so the capture cannot cover it.
              Rectangle {
                anchors.fill: parent
                radius: frame.radius
                color: "transparent"
                border.width: card.selected ? 2 : 1
                border.color: card.selected ? Color.accent : Util.alpha(Color.menu.text, 0.24)
              }
            }

            Rectangle {
              id: caption
              anchors.top: frame.bottom
              anchors.left: parent.left
              anchors.right: parent.right
              height: root.captionHeight
              radius: Math.max(2, Style.cornerRadius)
              color: card.selected ? Util.alpha(Color.menu.background, 0.95)
                : Util.alpha(Color.menu.background, 0.74)

              Text {
                anchors.fill: parent
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                // Live from the toplevel: a reused tile may hold an older modelData.
                text: card.modelData.toplevel.title || card.modelData.title
                color: card.selected ? Color.accent : Color.menu.text
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.body
                textFormat: Text.PlainText
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
              }
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              // Motion, not entry: a tile created under a still pointer would otherwise focus itself.
              onPositionChanged: root.hoverWindow(card.modelData.address)
              onExited: if (hoverFocus.target === card.modelData.address) hoverFocus.stop()
              onClicked: root.activateWindow(card.modelData.address)
            }
          }
        }
      }

      Text {
        anchors.centerIn: parent
        visible: root.windows.length === 0
        text: "No windows on " + root.workspaceTitle
        color: Color.menu.text
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.title
        textFormat: Text.PlainText
      }
    }

    Rectangle {
      id: footer
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Style.space(22)
      anchors.horizontalCenter: parent.horizontalCenter
      width: hintText.implicitWidth + Style.space(28)
      height: Style.space(28)
      radius: height / 2
      color: Util.alpha(Color.menu.background, 0.78)
      border.width: 1
      border.color: Util.alpha(Color.menu.text, 0.16)

      Text {
        id: hintText
        anchors.centerIn: parent
        text: "point at a window to type into it · click to maximize · click the name to rename · tap super to close"
        color: Util.alpha(Color.menu.text, 0.82)
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.caption
        textFormat: Text.PlainText
      }
    }
  }
}
