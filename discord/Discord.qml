import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

// Discord on this machine is a Chromium web app, not a native client, so it
// never registers a StatusNotifierItem for the system tray. This bar icon is a
// permanent, visible stand-in: click it to focus the existing Discord window or
// launch the web app when none is open.
BarWidget {
  id: root
  moduleName: "cyrus.discord"

  readonly property string iconName: String(setting("icon", "omarchy-discord"))
  readonly property string iconPath: Quickshell.iconPath(iconName, true)

  implicitWidth: root.barSize
  implicitHeight: root.barSize

  Image {
    anchors.centerIn: parent
    width: Math.round(parent.width * 0.7)
    height: width
    source: root.iconPath
    fillMode: Image.PreserveAspectFit
    smooth: true
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onEntered: if (bar) bar.showTooltip(root, "Discord")
    onExited: if (bar) bar.hideTooltip(root)
    onClicked: if (bar) bar.run("omarchy-launch-or-focus-webapp Discord https://discord.com/channels/@me")
  }
}
