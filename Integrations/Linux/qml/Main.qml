import QtQuick

QtObject {
    id: root
    property QuickView quickView: QuickView {}
    property TaskbarWidget taskbarWidget: TaskbarWidget {}
    property Dashboard dashboard: Dashboard {}
    property SettingsWindow preferences: SettingsWindow {}
    // Scrolling the taskbar widget while the Quick View is open (dropdown or pinned capsule) switches
    // the Quick View to the same provider.
    property Connections taskbarSync: Connections {
        target: root.taskbarWidget
        function onProviderScrolled(index) {
            if (root.quickView.visible) root.quickView.selectedIndex = index;
        }
    }
    property Connections routing: Connections {
        target: desktop
        function onWindowRequested(page) {
            var target = page === "settings" ? root.preferences :
                page === "quick-view" ? root.quickView : root.dashboard;
            if (page === "usage" || page === "spending")
                root.dashboard.selectedTab = page === "spending" ? 1 : 0;
            target.show();
            if (target !== root.quickView)
                Qt.callLater(desktop.fitDesktopWindow, target);
            target.raise();
            target.requestActivate();
        }
    }
}
