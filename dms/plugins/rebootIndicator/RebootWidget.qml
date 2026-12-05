import QtQuick
import Quickshell
import Quickshell.Io

import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins

PluginComponent {
  id: root

  readonly property int pollMs: 60000
  readonly property int listLimit: 30

  property var reasons: []
  property string logStamp: ""
  property bool showLabel: pluginData.showLabel !== false

  readonly property bool rebootNeeded: reasons.length > 0
  readonly property var updates: SystemUpdateService.availableUpdates
  readonly property int updateCount: SystemUpdateService.updateCount
  readonly property int aurCount: updates.filter(p => p.repo === "aur").length
  readonly property bool hasUpdates: updateCount > 0
  readonly property real pillFont: Theme.barTextSize(barThickness, barConfig ? barConfig.fontScale : undefined, barConfig ? barConfig.maximizeWidgetText : undefined)

  onRebootNeededChanged: syncVisibility()
  onHasUpdatesChanged: syncVisibility()
  Component.onCompleted: syncVisibility()

  function syncVisibility() {
    setVisibilityOverride(rebootNeeded || hasUpdates)
  }

  function shortKernel(release) {
    const m = release.match(/^[0-9.]+(-[0-9]+)?/)
    return m ? m[0] : release
  }

  function refresh() {
    collector.running = true
    SystemUpdateService.checkForUpdates()
  }

  pillRightClickAction: () => root.refresh()

  // Keeps the shell's update daemon polling while this widget exists.
  Ref {
    service: SystemUpdateService
  }

  Timer {
    interval: root.pollMs
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: collector.running = true
  }

  Process {
    id: collector
    command: ["sh", Qt.resolvedUrl("collect.sh").toString().replace("file://", "")]
    running: false

    stdout: StdioCollector {
      onStreamFinished: {
        const out = []
        for (const line of text.trim().split("\n")) {
          const f = line.split("\t")
          if (f[0] === "K") {
            out.push({ label: "Kernel", detail: `${root.shortKernel(f[1])} running, ${root.shortKernel(f[2])} installed` })
          }
          if (f[0] === "N") {
            out.push({ label: "NVIDIA driver", detail: `${f[1]} loaded, ${f[2]} installed` })
          }
          if (f[0] === "P") {
            out.push({ label: f[1], detail: `${f[2]} → ${f[3]}` })
          }
          // A pacman transaction after the last check makes the update list stale.
          if (f[0] === "L" && f[1] !== root.logStamp) {
            if (parseInt(f[1]) > SystemUpdateService.lastCheckUnix && !SystemUpdateService.isChecking) {
              SystemUpdateService.checkForUpdates()
            }
            root.logStamp = f[1]
          }
        }
        root.reasons = out
      }
    }
  }

  horizontalBarPill: Component {
    Row {
      spacing: Theme.spacingS

      Row {
        visible: root.rebootNeeded
        spacing: Theme.spacingXS
        anchors.verticalCenter: parent.verticalCenter

        DankIcon {
          name: "restart_alt"
          size: root.iconSizeLarge
          color: Theme.warning
          anchors.verticalCenter: parent.verticalCenter
        }

        StyledText {
          visible: root.showLabel
          text: "REBOOT"
          font.pixelSize: root.pillFont
          color: Theme.warning
          anchors.verticalCenter: parent.verticalCenter
        }
      }

      Row {
        visible: root.hasUpdates
        spacing: Theme.spacingXS
        anchors.verticalCenter: parent.verticalCenter

        DankIcon {
          name: "system_update_alt"
          size: root.iconSizeLarge
          color: Theme.surfaceText
          anchors.verticalCenter: parent.verticalCenter
        }

        StyledText {
          text: root.updateCount
          font.pixelSize: root.pillFont
          color: Theme.surfaceText
          anchors.verticalCenter: parent.verticalCenter
        }
      }
    }
  }

  verticalBarPill: Component {
    Column {
      spacing: Theme.spacingXS

      DankIcon {
        visible: root.rebootNeeded
        name: "restart_alt"
        size: root.iconSize
        color: Theme.warning
        anchors.horizontalCenter: parent.horizontalCenter
      }

      StyledText {
        visible: root.hasUpdates
        text: root.updateCount
        font.pixelSize: root.pillFont
        color: Theme.surfaceText
        anchors.horizontalCenter: parent.horizontalCenter
      }
    }
  }

  popoutWidth: 380

  popoutContent: Component {
    PopoutComponent {
      Item {
        width: parent.width
        implicitHeight: body.implicitHeight + Theme.spacingM * 2

        Column {
          id: body
          x: Theme.spacingM
          y: Theme.spacingM
          width: parent.width - Theme.spacingM * 2
          spacing: Theme.spacingS

          StyledText {
            visible: root.rebootNeeded
            text: "Reboot needed"
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.Bold
            color: Theme.warning
          }

          Repeater {
            model: root.reasons

            Row {
              width: body.width
              spacing: Theme.spacingS

              StyledText {
                id: reasonLabel
                width: Math.min(implicitWidth, parent.width * 0.4)
                text: modelData.label
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceText
                elide: Text.ElideRight
              }

              StyledText {
                width: parent.width - reasonLabel.width - parent.spacing
                text: modelData.detail
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideMiddle
              }
            }
          }

          Item {
            visible: root.rebootNeeded && root.hasUpdates
            width: 1
            height: Theme.spacingS
          }

          StyledText {
            visible: root.hasUpdates
            text: (root.updateCount === 1 ? "1 update" : `${root.updateCount} updates`) + (root.aurCount > 0 ? `, ${root.aurCount} from AUR` : "")
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.Bold
            color: Theme.surfaceText
          }

          Repeater {
            model: root.updates.slice(0, root.listLimit)

            Row {
              width: body.width
              spacing: Theme.spacingS

              StyledText {
                width: parent.width - pkgVersion.width - (pkgVersion.visible ? parent.spacing : 0)
                text: modelData.name || ""
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceText
                elide: Text.ElideMiddle
              }

              // Flatpak entries carry no versions.
              StyledText {
                id: pkgVersion
                readonly property string from: modelData.fromVersion || ""
                readonly property string to: modelData.toVersion || ""
                visible: from !== "" || to !== ""
                width: visible ? Math.min(implicitWidth, parent.width * 0.45) : 0
                text: from && to ? `${from} → ${to}` : (to || from)
                font.pixelSize: Theme.fontSizeSmall - 1
                color: Theme.surfaceVariantText
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideMiddle
              }
            }
          }

          StyledText {
            visible: root.updateCount > root.listLimit
            text: `+${root.updateCount - root.listLimit} more`
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.surfaceVariantText
          }

          StyledText {
            visible: SystemUpdateService.hasError
            width: body.width
            text: SystemUpdateService.errorMessage
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.error
            wrapMode: Text.WordWrap
          }

          StyledText {
            visible: SystemUpdateService.lastCheckUnix > 0
            text: "Updates checked " + Qt.formatDateTime(new Date(SystemUpdateService.lastCheckUnix * 1000), "d.M. HH:mm")
            font.pixelSize: Theme.fontSizeSmall - 1
            color: Theme.surfaceVariantText
            opacity: 0.6
          }
        }
      }
    }
  }
}
