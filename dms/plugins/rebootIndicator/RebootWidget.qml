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

  property var reasons: []
  property string logStamp: ""
  property bool showLabel: pluginData.showLabel !== false

  readonly property bool rebootNeeded: reasons.length > 0
  readonly property real pillFont: Theme.barTextSize(barThickness, barConfig ? barConfig.fontScale : undefined, barConfig ? barConfig.maximizeWidgetText : undefined)

  onRebootNeededChanged: setVisibilityOverride(rebootNeeded)
  Component.onCompleted: setVisibilityOverride(rebootNeeded)

  function shortKernel(release) {
    const m = release.match(/^[0-9.]+(-[0-9]+)?/)
    return m ? m[0] : release
  }

  pillRightClickAction: () => collector.running = true

  // The built-in update widget shows the count; this keeps it fresh after pacman runs.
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
      spacing: Theme.spacingXS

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
  }

  verticalBarPill: Component {
    DankIcon {
      name: "restart_alt"
      size: root.iconSize
      color: Theme.warning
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
        }
      }
    }
  }
}
