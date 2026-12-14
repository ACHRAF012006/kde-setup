import QtQuick
import org.kde.kwin as KWin
import org.kde.plasma.core as PlasmaCore

KWin.TabBoxSwitcher {
    id: switcher
    currentIndex: windows.currentIndex
    onCurrentIndexChanged: windows.currentIndex = currentIndex

    PlasmaCore.Dialog {
        location: PlasmaCore.Types.Floating
        flags: Qt.ToolTip | Qt.X11BypassWindowManagerHint
        visible: switcher.visible
        x: switcher.screenGeometry.x + (switcher.screenGeometry.width - width) / 2
        y: switcher.screenGeometry.y + (switcher.screenGeometry.height - height) / 2

        mainItem: WindowList {
            id: windows
            model: switcher.model
            width: Math.min(implicitWidth, switcher.screenGeometry.width * 0.85)
            height: Math.min(implicitHeight, switcher.screenGeometry.height * 0.8)
            onChosen: index => switcher.model.activate(index)
        }
    }
}
