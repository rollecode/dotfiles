import QtQuick
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginSettings {
  id: root
  pluginId: "rebootIndicator"

  StyledText {
    width: parent.width
    text: "Reboot Indicator"
    font.pixelSize: Theme.fontSizeLarge
    font.weight: Font.Bold
    color: Theme.surfaceText
  }

  StyledText {
    width: parent.width
    text: "Hidden while nothing needs doing. Right-click the pill to check again."
    font.pixelSize: Theme.fontSizeSmall
    color: Theme.surfaceVariantText
    wrapMode: Text.WordWrap
  }

  ToggleSetting {
    settingKey: "showLabel"
    label: "Show REBOOT label"
    description: "Text beside the reboot icon"
    defaultValue: true
  }
}
