import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "../Shared/Usage.js" as Usage

ApplicationWindow {
    id: widget
    readonly property string appName: Qt.platform.os === "windows" ? "AIBar" : "CodexBar"
    title: appName + " Taskbar"
    visible: false
    color: "transparent"
    // WindowDoesNotAcceptFocus: Qt creates the window with WS_EX_NOACTIVATE, shows it without activating
    // (each re-show after a fullscreen app would otherwise steal focus) and answers WM_MOUSEACTIVATE
    // with MA_NOACTIVATE, which also covers the "activate on hover" accessibility setting.
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.NoDropShadowWindowHint |
        Qt.WindowDoesNotAcceptFocus

    // Synced from Windows SystemUsesLightTheme and Shell_TrayWnd height in main.cpp.
    property bool taskbarDark: true
    property int barHeight: 38
    // Index into desktop.entries (shared with the Quick View's selectedIndex).
    property int selectedIndex: 0
    // The widget only shows providers whose usage was fetched: failed entries and entries without any
    // quota window (nothing to draw) are skipped, both for display and for scrolling.
    readonly property var usableIndices: {
        const list = desktop.entries || [];
        const result = [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && !list[i].failed && Usage.displayWindows(list[i]).length > 0) result.push(i);
        }
        return result;
    }
    readonly property int entryCount: usableIndices.length
    readonly property int selectedPosition: usableIndices.indexOf(selectedIndex)
    // What is drawn: the selection, or the first usable provider until syncSelection catches up.
    readonly property int displayedPosition: selectedPosition >= 0 ? selectedPosition : 0
    readonly property int displayedIndex: entryCount ? usableIndices[displayedPosition] : -1
    readonly property var displayedEntry: displayedIndex >= 0 ? desktop.entries[displayedIndex] : null
    readonly property int windowsPerProvider: 2
    readonly property int metricWidth: 68

    readonly property color primaryText: taskbarDark ? "#f3f3f3" : "#1a1a1a"
    readonly property color secondaryText: taskbarDark ? Qt.rgba(1, 1, 1, 0.70) : Qt.rgba(0, 0, 0, 0.62)
    readonly property color pillRest: taskbarDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.04)
    readonly property color pillHover: taskbarDark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color pillPressed: taskbarDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.11)
    readonly property color pillBorder: taskbarDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.09)
    readonly property color trackColor: taskbarDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.14)
    readonly property color fallbackAccent: "#c98757"

    // Provider id the user scrolled to; kept by id so refreshes or provider reordering do not move the view.
    // Starts from the saved taskbarProvider so a relaunch shows the same provider.
    property string selectedProvider: ""
    // Emitted only for a user scroll (not when a refresh re-resolves the index), so an open Quick View
    // follows the widget without being moved by background updates.
    signal providerScrolled(int index)

    // Switch animation state: the content slides in from the scroll direction while fading up.
    property real switchShift: 0
    property real switchFade: 1

    function cycleProvider(step) {
        if (entryCount <= 1) return;
        const from = selectedPosition >= 0 ? selectedPosition : 0;
        selectedIndex = usableIndices[(from + step + entryCount) % entryCount];
        selectedProvider = desktop.entries[selectedIndex].provider || "";
        switchAnimation.stop();
        if (!desktop.reduceMotion) {
            switchShift = step * 6;
            switchFade = 0.2;
            switchAnimation.start();
        }
        rememberTimer.restart();
        providerScrolled(selectedIndex);
    }

    function syncSelection() {
        if (!entryCount) return;
        if (selectedPosition >= 0 &&
            (!selectedProvider || desktop.entries[selectedIndex].provider === selectedProvider)) return;
        let index = usableIndices[0];
        for (let i = 0; selectedProvider && i < entryCount; ++i) {
            if (desktop.entries[usableIndices[i]].provider === selectedProvider) { index = usableIndices[i]; break; }
        }
        // A provider missing or failing in this refresh (disabled, still loading, signed out) keeps
        // selectedProvider so it comes back once its usage loads; meanwhile the first usable one is shown.
        selectedIndex = index;
    }

    function colorFor(entry) {
        return Usage.providerColor(entry ? entry.provider : "", fallbackAccent);
    }

    // Original-color logo where a curated brand asset exists (Antigravity, Claude, Codex, …); otherwise the
    // template tinted in the provider's brand color. One URL per provider, so the image cache is shared.
    function iconSource(provider) {
        return "image://provider-icon/" + provider + "?brand=1&color=" +
            String(Usage.providerColor(provider, primaryText)).slice(1);
    }

    readonly property int targetWidth: Math.max(76, Math.ceil(pillRow.implicitWidth + 12))
    width: targetWidth
    height: barHeight
    minimumWidth: 60
    maximumWidth: 720
    minimumHeight: 24
    maximumHeight: 64

    // Windows 11 motion: position on the fast-in curve cubic-bezier(0,0,0,1) at 167 ms, opacity linear 83 ms.
    // Skipped entirely when Windows' "Animation effects" is off (cycleProvider checks desktop.reduceMotion).
    ParallelAnimation {
        id: switchAnimation
        NumberAnimation {
            target: widget; property: "switchShift"; to: 0; duration: 167
            easing.type: Easing.BezierSpline; easing.bezierCurve: [0, 0, 0, 1, 1, 1]
        }
        NumberAnimation { target: widget; property: "switchFade"; to: 1; duration: 83 }
    }

    // Debounced so a fast scroll writes the settings file once.
    Timer {
        id: rememberTimer
        interval: 800
        onTriggered: if (widget.selectedProvider) desktop.rememberTaskbarProvider(widget.selectedProvider)
    }

    Connections {
        target: desktop
        function onChanged() { widget.syncSelection(); }
    }
    Component.onCompleted: {
        selectedProvider = desktop.settings.taskbarProvider || "";
        syncSelection();
    }

    Rectangle {
        id: surface
        anchors.fill: parent
        radius: 6
        color: widget.pillRest
        border.width: 1
        border.color: widget.pillBorder

        WheelHandler {
            // Touchpads report many small deltas; switch once per wheel notch (120) rather than per event.
            property int accumulated: 0
            enabled: widget.entryCount > 1
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: function(event) {
                const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                // Touchpad gesture begin/end events carry no delta; they must not discard a partial scroll.
                if (delta === 0) return;
                if (accumulated !== 0 && (delta > 0) !== (accumulated > 0)) accumulated = 0;
                accumulated += delta;
                if (Math.abs(accumulated) < 120) return;
                widget.cycleProvider(accumulated > 0 ? -1 : 1);
                accumulated = 0;
            }
        }

        // Empty / loading fallback (also when no provider's usage could be fetched)
        MouseArea {
            anchors.fill: parent
            visible: !widget.displayedEntry
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton) desktop.requestTrayMenu();
                else desktop.requestQuickViewToggle();
            }
        }

        RowLayout {
            id: pillRow
            anchors.centerIn: parent
            spacing: 2

            // Loading / unavailable placeholder
            RowLayout {
                visible: !widget.displayedEntry
                Layout.leftMargin: 6
                Layout.rightMargin: 6
                spacing: 6
                Image {
                    source: Qt.platform.os === "windows" ? "qrc:/icon.png" : "qrc:/icon.svg"
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    sourceSize: Qt.size(32, 32)
                    Layout.alignment: Qt.AlignVCenter
                }
                Label {
                    text: desktop.busy ? "…" : "--"
                    textFormat: Text.PlainText
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: widget.primaryText
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            // One persistent item rebound to the displayed provider (not a delegate recreated per switch), so the
            // bars animate from one provider's values to the next instead of popping in.
            RowLayout {
                id: providerGroup
                readonly property var entry: widget.displayedEntry
                readonly property var metrics: entry ? Usage.displayWindows(entry).slice(0, widget.windowsPerProvider) : []
                visible: entry !== null
                spacing: 2

                Rectangle {
                    Layout.preferredHeight: Math.max(24, widget.barHeight - 4)
                    Layout.preferredWidth: Math.ceil(segmentRow.implicitWidth + 12)
                    Layout.alignment: Qt.AlignVCenter
                    radius: 4
                    color: segmentMouse.pressed ? widget.pillPressed
                        : (segmentMouse.containsMouse ? widget.pillHover : "transparent")
                    Behavior on color { ColorAnimation { duration: 110 } }

                    RowLayout {
                        id: segmentRow
                        anchors.centerIn: parent
                        spacing: 7
                        opacity: widget.switchFade
                        transform: Translate { y: widget.switchShift }

                        Image {
                            source: providerGroup.entry ? widget.iconSource(providerGroup.entry.provider) : ""
                            Layout.preferredWidth: 15
                            Layout.preferredHeight: 15
                            sourceSize: Qt.size(30, 30)
                            Layout.alignment: Qt.AlignVCenter
                        }

                        // Always windowsPerProvider slots, empty ones transparent: every provider then has the same
                        // width, so switching never resizes (and so never re-positions) the native window.
                        Repeater {
                            model: widget.windowsPerProvider
                            Column {
                                id: metricSlot
                                required property int index
                                readonly property var metric: providerGroup.metrics[index] || null
                                readonly property int percent: metric
                                    ? Usage.quotaValue(metric.remaining, desktop.settings.quotaDisplay) : 0
                                readonly property bool warn: !!metric && desktop.settings.warningColors &&
                                    metric.remaining <= desktop.settings.notifyThreshold
                                opacity: metric ? 1 : 0
                                Layout.preferredWidth: widget.metricWidth
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 2

                                RowLayout {
                                    width: parent.width
                                    spacing: 2
                                    Label {
                                        Layout.fillWidth: true
                                        text: metricSlot.metric ? Usage.compactWindowLabel(providerGroup.entry, metricSlot.metric) : ""
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.pixelSize: 9
                                        color: widget.secondaryText
                                    }
                                    Label {
                                        text: metricSlot.percent + "%"
                                        textFormat: Text.PlainText
                                        // Tabular digits keep the label from wobbling between providers.
                                        font.features: ({ "tnum": 1 })
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        color: metricSlot.warn ? "#e59642" : widget.primaryText
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 4
                                    radius: 2
                                    color: widget.trackColor
                                    Rectangle {
                                        width: Math.max(0, Math.min(parent.width, parent.width * metricSlot.percent / 100))
                                        height: parent.height
                                        radius: parent.radius
                                        color: desktop.stale ? widget.secondaryText
                                            : (metricSlot.warn ? "#e59642" : widget.colorFor(providerGroup.entry))
                                        Behavior on width {
                                            NumberAnimation {
                                                duration: desktop.reduceMotion ? 0 : 250
                                                easing.type: Easing.BezierSpline
                                                easing.bezierCurve: [0.55, 0, 0, 1, 1, 1]
                                            }
                                        }
                                        Behavior on color { ColorAnimation { duration: desktop.reduceMotion ? 0 : 167 } }
                                    }
                                }
                            }
                        }

                        // Which provider is shown when several are usable (scroll to switch).
                        Column {
                            visible: widget.entryCount > 1
                            spacing: 2
                            Layout.alignment: Qt.AlignVCenter
                            Repeater {
                                model: Math.min(widget.entryCount, 6)
                                Rectangle {
                                    required property int index
                                    width: 3
                                    height: 3
                                    radius: 1.5
                                    color: index === Math.min(widget.displayedPosition, 5) ? widget.primaryText : widget.trackColor
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: segmentMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton) {
                                desktop.requestTrayMenu();
                            } else {
                                // Open the Quick View on the provider actually drawn.
                                widget.selectedIndex = widget.displayedIndex;
                                desktop.requestQuickViewToggle();
                            }
                        }
                    }
                }
            }
        }
    }

    // Loads every usable provider's logo once, off screen, so the image cache already holds it when the wheel
    // reaches that provider (rendering a brand PNG/SVG in the middle of a switch caused a visible hitch).
    Repeater {
        model: widget.usableIndices
        Item {
            required property var modelData
            visible: false
            Image {
                source: widget.iconSource(desktop.entries[parent.modelData].provider)
                sourceSize: Qt.size(30, 30)
            }
        }
    }
}
