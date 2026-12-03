import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "../Shared/Usage.js" as Usage

ApplicationWindow {
    id: window
    readonly property string appName: Qt.platform.os === "windows" ? "AIBar" : "CodexBar"
    title: appName
    property size trayWorkArea: Qt.size(0, 0)
    readonly property int expandedWidthForScreen: Math.min(expandedWidth, trayWorkArea.width || expandedWidth)
    width: expandedWidthForScreen
    readonly property int availableHeight: trayWorkArea.height > 0 ? trayWorkArea.height
        : Screen.desktopAvailableHeight > 32 ? Screen.desktopAvailableHeight - 32 : 680
    readonly property int maxExpandedHeight: Math.min(680, availableHeight)
    // Sized from where the credits/extra section is heading, not its animated height: the window resizes once
    // when the section is toggled instead of on every frame of the open/close animation.
    readonly property real targetBodyHeight: bodyContent.height -
        (extraDetailsSection.visible ? extraDetailsClip.height : 0) +
        (extraDetailsSection.visible && extraDetailsExpanded ? extraDetailsBody.implicitHeight : 0)
    readonly property int naturalHeight: Math.min(maxExpandedHeight,
        expandedHeightPreference || Math.max(360, Math.ceil(targetBodyHeight + 286)))
    // While open, the dropdown only grows: switching to a provider with fewer rows keeps the height instead of
    // resizing the native window (and re-anchoring it) on every tab change, which made switching stutter.
    // It shrinks back to fit the next time it opens.
    property int heldHeight: 0
    readonly property int expandedHeight: Math.min(maxExpandedHeight, Math.max(naturalHeight, heldHeight))
    onNaturalHeightChanged: if (visible && !pinned) heldHeight = Math.max(heldHeight, naturalHeight)
    onVisibleChanged: if (!visible) heldHeight = 0
    Timer {
        id: collapseSettle
        interval: window.motionMs + 20
        onTriggered: window.heldHeight = 0
    }
    height: expandedHeight
    minimumWidth: pinned ? 180 : Math.min(360, trayWorkArea.width || 360)
    minimumHeight: pinned ? capsuleHeight : Math.min(320, maxExpandedHeight)
    property bool pinned: false
    property bool capsuleShowAll: false
    readonly property bool canCycleCapsule: desktop.entries.length > 1
    readonly property int capsuleHeight: capsuleShowAll && desktop.entries.length > 1
        ? Math.min(maxExpandedHeight, desktop.entries.length * 46 + 16)
        : 54
    function cycleProvider(step) {
        if (desktop.entries.length <= 1) return;
        const count = desktop.entries.length;
        selectedIndex = ((selectedIndex < 0 ? 0 : selectedIndex) + step + count) % count;
    }
    property int expandedWidth: 420
    property int expandedHeightPreference: 0
    property int expandedFlags
    readonly property var capsuleEntry: selectedEntry || desktop.entries[0]
    property double capsuleNow: Date.now()
    onPinnedChanged: if (pinned) capsuleNow = Date.now()
    Timer {
        interval: 30000
        running: window.visible && window.pinned
        repeat: true
        triggeredOnStart: true
        onTriggered: window.capsuleNow = Date.now()
    }
    readonly property string capsuleSummary: {
        const entry = capsuleEntry;
        if (!entry) return desktop.busy ? qsTr("Loading usage…") : qsTr("Usage unavailable");
        const mode = desktop.settings.quotaDisplay;
        const quotas = Usage.displayWindows(entry).slice(0, 2).map(metric =>
            metric.label + " " + Usage.quotaValue(metric.remaining, mode) + "%");
        const values = quotas.length ? quotas.join(" · ") + (mode === "used" ? " " + qsTr("used") : " " + qsTr("left")) : qsTr("Usage unavailable");
        return window.providerLabel(entry.provider) + " · " + values + (desktop.stale ? " · " + qsTr("Stale") : "");
    }

    function setPinned(value) {
        if (value === pinned) return;
        if (value) {
            if (width !== expandedWidthForScreen) expandedWidth = width;
            if (height !== expandedHeight) expandedHeightPreference = height;
            expandedFlags = flags;
        }
        pinned = value;
        flags = value ? Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.NoDropShadowWindowHint : expandedFlags;
        width = value ? capsuleWidth : Qt.binding(() => expandedWidthForScreen);
        height = value ? capsuleHeight : Qt.binding(() => expandedHeight);
        Qt.callLater(fitWindow);
        if (!value) settleFrame.restart();
        if (!value) pinButton.forceActiveFocus();
        else if (!capsuleShowAll || desktop.entries.length <= 1) expandButton.forceActiveFocus();
    }
    property int selectedIndex: 0 // Entries may include multiple accounts.
    property int lastSelectedIndex: 0
    property int transitionDirection: 1
    property bool extraDetailsExpanded: false
    // Windows 11 motion: entrances use the fast-in curve cubic-bezier(0,0,0,1) at 167 ms and opacity fades are
    // linear 83 ms. Windows' "Animation effects" switch off (desktop.reduceMotion) makes every change instant.
    readonly property int motionMs: desktop.reduceMotion ? 0 : 167
    readonly property int fadeMs: desktop.reduceMotion ? 0 : 83
    readonly property var fastInCurve: [0, 0, 0, 1, 1, 1]
    onSelectedIndexChanged: {
        extraDetailsExpanded = false;
        if (!desktop.reduceMotion && selectedIndex !== lastSelectedIndex && selectedIndex >= 0 && lastSelectedIndex >= 0) {
            transitionDirection = selectedIndex > lastSelectedIndex ? 1 : -1;
            selectedColumn.opacity = 0;
            selectedColumn.slideOffset = 10 * transitionDirection;
            tabSwitchTransition.restart();
        }
        lastSelectedIndex = selectedIndex;
    }
    readonly property var selectedEntry: selectedIndex >= 0 && selectedIndex < desktop.entries.length ?
        desktop.entries[selectedIndex] : null
    readonly property var selectedCost: selectedEntry ? costFor(selectedEntry.provider) : null
    readonly property color primaryText: nativePalette.windowText
    readonly property color secondaryText: Qt.rgba(primaryText.r, primaryText.g, primaryText.b, 0.65)
    readonly property color accent: nativePalette.highlight
    readonly property color meterColor: "#c98757"
    function colorFor(entry) { return Usage.providerColor(entry ? entry.provider : "", meterColor); }
    readonly property color trackColor: Qt.rgba(primaryText.r, primaryText.g, primaryText.b, 0.14)
    readonly property color dividerColor: Qt.rgba(primaryText.r, primaryText.g, primaryText.b, 0.17)
    readonly property color hoverColor: Qt.rgba(primaryText.r, primaryText.g, primaryText.b, 0.08)

    function providerLabel(id) {
        var list = desktop.providers || [];
        for (var i = 0; i < list.length; ++i) {
            if (list[i].provider === id && list[i].displayName) return list[i].displayName;
        }
        return Usage.providerName(id);
    }

    function costFor(provider) {
        for (var i = 0; i < desktop.spending.length; ++i) {
            if (desktop.spending[i].provider === provider) return desktop.spending[i];
        }
        return null;
    }
    function openPage(page) { hide(); desktop.showWindow(page); }

    onClosing: function(event) { event.accepted = false; hide(); }
    Shortcut { sequence: "Ctrl+R"; onActivated: desktop.refresh() }
    Shortcut { sequence: "Ctrl+,"; onActivated: window.openPage("settings") }
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "Escape"; onActivated: window.hide() }
    Connections {
        target: desktop
        function onChanged() {
            if (window.pinned) window.capsuleNow = Date.now();
            if (desktop.entries.length && window.selectedIndex >= desktop.entries.length)
                window.selectedIndex = 0;
        }
    }
    SystemPalette { id: nativePalette }
    readonly property int capsuleWidth: capsuleShowAll && desktop.entries.length > 1
        ? Math.min(expandedWidthForScreen, 360)
        : Math.max(180, Math.ceil(capsuleSingleBar.implicitWidth + 16))
    function fitWindow() { desktop.fitQuickView(window, pinned); }
    // Native frame changes can adjust the client size after the flags are restored.
    Timer {
        id: settleFrame
        interval: 120
        onTriggered: {
            if (window.pinned) return;
            if (window.width !== window.expandedWidthForScreen)
                window.width = Qt.binding(() => window.expandedWidthForScreen);
            if (window.height !== window.expandedHeight)
                window.height = Qt.binding(() => window.expandedHeight);
            window.fitWindow();
        }
    }
    onCapsuleWidthChanged: if (pinned) {
        width = capsuleWidth;
        Qt.callLater(fitWindow);
    }
    onCapsuleHeightChanged: if (pinned) {
        height = capsuleHeight;
        Qt.callLater(fitWindow);
    }
    readonly property bool isWindows: Qt.platform.os === "windows"
    color: pinned && !isWindows ? "transparent" : nativePalette.window
    background: Rectangle {
        radius: window.pinned && !window.isWindows ? height / 2 : 0
        color: nativePalette.window
        border.width: window.pinned && window.isWindows ? 1 : 0
        border.color: window.dividerColor
    }

    Item {
        anchors.fill: parent
        visible: window.pinned

        WheelHandler {
            enabled: window.pinned && !window.capsuleShowAll && window.canCycleCapsule
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: function(event) {
                if (event.angleDelta.y > 0 || event.angleDelta.x > 0) window.cycleProvider(-1);
                else if (event.angleDelta.y < 0 || event.angleDelta.x < 0) window.cycleProvider(1);
            }
        }

        // Top drag strip across the full width (replaces the left 6-dot grip)
        Item {
            id: capsuleDragHandle
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 11
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 4
                width: 32
                height: 3
                radius: 1.5
                color: capsuleDragMouse.containsMouse ? window.primaryText : window.secondaryText
                opacity: capsuleDragMouse.containsMouse ? 0.6 : 0.35
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
            MouseArea {
                id: capsuleDragMouse
                anchors.fill: parent
                cursorShape: Qt.SizeAllCursor
                hoverEnabled: true
                ToolTip.visible: containsMouse && !pressed
                ToolTip.delay: 700
                ToolTip.text: qsTr("Drag to move")
                onPressed: window.startSystemMove()
            }
        }

        // Single-provider compact bar (with quick prev/next, mouse wheel, and show-all toggle)
        RowLayout {
            id: capsuleSingleBar
            anchors.top: capsuleDragHandle.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            anchors.bottomMargin: 4
            visible: !window.capsuleShowAll || desktop.entries.length <= 1
            spacing: 4
            CapsuleIconButton {
                objectName: "capsulePrevButton"
                visible: window.canCycleCapsule
                glyph: "‹"
                glyphSize: 15
                tip: qsTr("Previous provider")
                onClicked: window.cycleProvider(-1)
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 6
                Layout.rightMargin: 6
                spacing: 10
                Image {
                    id: capsuleIcon
                    source: window.capsuleEntry ? "image://provider-icon/" + window.capsuleEntry.provider +
                        "?brand=1&color=" + window.primaryText.toString().slice(1) : ""
                    visible: status === Image.Ready
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    sourceSize: Qt.size(36, 36)
                    HoverHandler { id: capsuleIconHover }
                    ToolTip.visible: capsuleIconHover.hovered
                    ToolTip.delay: 400
                    ToolTip.text: window.capsuleEntry ? window.providerLabel(window.capsuleEntry.provider) : window.appName
                }
                Label {
                    visible: capsuleIcon.status !== Image.Ready
                    text: window.capsuleEntry ? window.providerLabel(window.capsuleEntry.provider) : window.appName
                    textFormat: Text.PlainText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: window.primaryText
                }
                Repeater {
                    model: window.capsuleEntry ? Usage.displayWindows(window.capsuleEntry).slice(0, 2) : []
                    Column {
                        required property var modelData
                        readonly property int percent: Usage.quotaValue(modelData.remaining, desktop.settings.quotaDisplay)
                        Layout.preferredWidth: 120
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2
                        RowLayout {
                            width: parent.width
                            Label {
                                Layout.fillWidth: true
                                text: modelData.label
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.pixelSize: 11
                                color: window.secondaryText
                            }
                            Label {
                                text: (desktop.settings.quotaDisplay === "used" ? qsTr("%1% used") : qsTr("%1% left")).arg(percent)
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: window.primaryText
                            }
                        }
                        Rectangle {
                            width: parent.width; height: 3; radius: 1.5
                            color: window.trackColor
                            Rectangle {
                                width: parent.width * percent / 100
                                height: parent.height; radius: parent.radius
                                color: window.colorFor(window.capsuleEntry)
                                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }
                        }
                        Label {
                            readonly property double resetAt: Date.parse(modelData.resetsAt)
                            readonly property bool hidePastFull: modelData.remaining >= 100 && resetAt <= window.capsuleNow
                            visible: Number.isFinite(resetAt) && !hidePastFull
                            width: parent.width
                            elide: Text.ElideRight
                            text: resetAt <= window.capsuleNow ? qsTr("Reset due") :
                                Usage.resetLabel(modelData.resetsAt, window.capsuleNow)
                            font.pixelSize: 10
                            color: window.secondaryText
                        }
                    }
                }
            }
            CapsuleIconButton {
                objectName: "capsuleNextButton"
                visible: window.canCycleCapsule
                glyph: "›"
                glyphSize: 15
                tip: qsTr("Next provider")
                onClicked: window.cycleProvider(1)
            }
            CapsuleIconButton {
                objectName: "capsuleShowAllToggle"
                visible: window.canCycleCapsule
                glyph: "▾"
                glyphSize: 13
                tip: qsTr("Show all providers")
                onClicked: window.capsuleShowAll = true
            }
            CapsuleIconButton {
                id: expandButton
                objectName: "expandQuickView"
                glyph: "⤢"
                glyphSize: 12
                tip: qsTr("Expand Quick View")
                Accessible.name: qsTr("Expand Quick View.") + " " + window.capsuleSummary
                onClicked: window.setPinned(false)
            }
        }

        // Multi-provider compact stack (aligned columns for all active AI providers)
        ColumnLayout {
            anchors.top: capsuleDragHandle.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            anchors.bottomMargin: 4
            visible: window.capsuleShowAll && desktop.entries.length > 1
            spacing: 0
            Repeater {
                model: desktop.entries
                ColumnLayout {
                    id: stackEntryRow
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: 0
                    Rectangle {
                        visible: stackEntryRow.index > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        Layout.leftMargin: 6
                        Layout.rightMargin: 6
                        color: window.dividerColor
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 45
                        spacing: 4
                        ToolButton {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            leftPadding: 6
                            rightPadding: 6
                            topPadding: 0
                            bottomPadding: 0
                            hoverEnabled: true
                            onClicked: window.selectedIndex = stackEntryRow.index
                            background: Rectangle {
                                radius: 6
                                color: parent.hovered || parent.down ? window.hoverColor : "transparent"
                            }
                            contentItem: RowLayout {
                                spacing: 10
                                Item {
                                    Layout.preferredWidth: 22
                                    Layout.minimumWidth: 22
                                    Layout.maximumWidth: 22
                                    Layout.preferredHeight: 22
                                    Image {
                                        id: stackIcon
                                        anchors.centerIn: parent
                                        source: "image://provider-icon/" + stackEntryRow.modelData.provider +
                                            "?brand=1&color=" + window.primaryText.toString().slice(1)
                                        visible: status === Image.Ready
                                        width: 18
                                        height: 18
                                        sourceSize: Qt.size(36, 36)
                                    }
                                    Label {
                                        anchors.centerIn: parent
                                        visible: stackIcon.status !== Image.Ready
                                        text: window.providerLabel(stackEntryRow.modelData.provider).slice(0, 2).toUpperCase()
                                        textFormat: Text.PlainText
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        color: window.primaryText
                                    }
                                    HoverHandler { id: stackIconHover }
                                    ToolTip.visible: stackIconHover.hovered
                                    ToolTip.delay: 400
                                    ToolTip.text: window.providerLabel(stackEntryRow.modelData.provider)
                                }
                                Repeater {
                                    model: Usage.displayWindows(stackEntryRow.modelData).slice(0, 2)
                                    Column {
                                        required property var modelData
                                        readonly property int percent: Usage.quotaValue(modelData.remaining, desktop.settings.quotaDisplay)
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 112
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 2
                                        RowLayout {
                                            width: parent.width
                                            Label {
                                                Layout.fillWidth: true
                                                text: modelData.label
                                                textFormat: Text.PlainText
                                                elide: Text.ElideRight
                                                font.pixelSize: 11
                                                color: window.secondaryText
                                            }
                                            Label {
                                                text: (desktop.settings.quotaDisplay === "used" ? qsTr("%1% used") : qsTr("%1% left")).arg(percent)
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                                color: window.primaryText
                                            }
                                        }
                                        Rectangle {
                                            width: parent.width; height: 3; radius: 1.5
                                            color: window.trackColor
                                            Rectangle {
                                                width: parent.width * percent / 100
                                                height: parent.height; radius: parent.radius
                                                color: window.colorFor(stackEntryRow.modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        RowLayout {
                            Layout.preferredWidth: 46
                            Layout.preferredHeight: 30
                            spacing: 2
                            CapsuleIconButton {
                                objectName: stackEntryRow.index === 0 ? "capsuleShowOneToggle" : ""
                                visible: stackEntryRow.index === 0
                                glyph: "▴"
                                glyphSize: 13
                                tip: qsTr("Show one provider")
                                onClicked: window.capsuleShowAll = false
                            }
                            CapsuleIconButton {
                                visible: stackEntryRow.index === 0
                                glyph: "⤢"
                                glyphSize: 12
                                tip: qsTr("Expand Quick View")
                                onClicked: window.setPinned(false)
                            }
                        }
                    }
                }
            }
        }
    }
    ColumnLayout {
        visible: !window.pinned
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 20; Layout.rightMargin: 14
            Layout.topMargin: 12; Layout.bottomMargin: 8
            Label {
                text: window.appName
                color: window.primaryText
                font.pixelSize: 14
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            ToolButton {
                id: pinButton
                text: qsTr("Pin compact")
                Accessible.name: qsTr("Collapse and pin Quick View")
                onClicked: window.setPinned(true)
            }
            ToolButton {
                text: "↻"
                enabled: !desktop.busy
                Accessible.name: qsTr("Refresh usage")
                onClicked: desktop.refresh()
                ToolTip.visible: hovered
                ToolTip.text: qsTr("Refresh usage")
                contentItem: Label {
                    text: "↻"
                    color: window.primaryText
                    font.pixelSize: 19
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    radius: 6
                    color: parent.hovered ? window.hoverColor : "transparent"
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.preferredHeight: 69
            clip: true
            contentWidth: tabs.implicitWidth + 32
            contentHeight: height
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            Rectangle {
                id: tabHighlight
                visible: window.selectedIndex >= 0 && window.selectedIndex < desktop.entries.length
                x: 16 + Math.max(0, window.selectedIndex) * 75
                y: 0
                width: 72
                height: tabs.height - 4
                radius: 9
                color: window.accent
                // Windows "point to point" curve: the highlight travels from one tab to the next.
                Behavior on x {
                    NumberAnimation {
                        duration: window.motionMs
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: [0.55, 0, 0, 1, 1, 1]
                    }
                }
            }
            Row {
                id: tabs
                x: 16
                spacing: 3
                height: parent.height - 6
                Repeater {
                    model: desktop.entries
                    Item {
                        required property var modelData
                        required property int index
                        width: 72; height: tabs.height
                        readonly property bool selected: window.selectedIndex === index
                        readonly property var firstWindow: modelData.windows.length ? modelData.windows[0] : null
                        Rectangle {
                            anchors.fill: parent; anchors.bottomMargin: 4
                            radius: 9
                            color: !selected && tabMouse.containsMouse ? window.hoverColor : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }
                        Image {
                            id: providerIcon
                            // Full-color logo, except on the accent-filled selected tab where a blue logo would
                            // disappear; there the white template keeps contrast.
                            source: "image://provider-icon/" + modelData.provider +
                                (selected ? "?color=ffffff" : "?brand=1&color=" + window.secondaryText.toString().slice(1))
                            width: 18; height: 18
                            sourceSize.width: 36; sourceSize.height: 36
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 5
                            visible: status === Image.Ready
                        }
                        Label {
                            visible: providerIcon.status !== Image.Ready
                            text: window.providerLabel(modelData.provider).slice(0, 2).toUpperCase()
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 5
                            font.pixelSize: 12; font.bold: true
                            color: selected ? "white" : window.secondaryText
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }
                        Label {
                            text: window.providerLabel(modelData.provider)
                            width: parent.width - 6
                            x: 3; y: 28
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            font.pixelSize: 11
                            color: selected ? "white" : window.secondaryText
                            textFormat: Text.PlainText
                            Behavior on color { ColorAnimation { duration: 140 } }
                        }
                        Rectangle {
                            x: 10; width: parent.width - 20; height: 3
                            y: parent.height - 10; radius: 2
                            color: selected ? Qt.rgba(1, 1, 1, 0.4) : window.trackColor
                            Behavior on color { ColorAnimation { duration: 140 } }
                            Rectangle {
                                objectName: "tabQuotaFill-" + index
                                width: parent.width * (firstWindow ?
                                    Usage.quotaValue(firstWindow.remaining, desktop.settings.quotaDisplay) : 0) / 100
                                height: parent.height; radius: parent.radius
                                color: selected ? "white" : window.colorFor(modelData)
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }
                        }
                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: window.providerLabel(modelData.provider) +
                                (modelData.accountLabel ? " " + modelData.accountLabel : "")
                            onClicked: window.selectedIndex = index
                            Keys.onReturnPressed: window.selectedIndex = index
                            Keys.onSpacePressed: window.selectedIndex = index
                        }
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: window.dividerColor }

        Flickable {
            id: bodyScroll
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.minimumHeight: 0
            clip: true
            contentWidth: width
            contentHeight: bodyContent.height
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: bodyContent
                width: bodyScroll.width
                spacing: 14
                Item { height: 2 }

                Label {
                    visible: desktop.entries.length === 0
                    text: desktop.busy ? qsTr("Loading usage…") : desktop.error || qsTr("No providers to show. Enable one in Settings.")
                    x: 20; width: parent.width - 40
                    color: window.secondaryText
                    wrapMode: Text.Wrap
                }

                Column {
                    id: selectedColumn
                    property real slideOffset: 0
                    visible: window.selectedEntry !== null
                    x: 20 + slideOffset; width: parent.width - 40
                    spacing: 12
                    ParallelAnimation {
                        id: tabSwitchTransition
                        NumberAnimation {
                            target: selectedColumn
                            property: "opacity"
                            from: 0
                            to: 1
                            duration: window.fadeMs
                        }
                        NumberAnimation {
                            target: selectedColumn
                            property: "slideOffset"
                            to: 0
                            duration: window.motionMs
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: window.fastInCurve
                        }
                    }
                    RowLayout {
                        width: parent.width
                        Label {
                            text: window.selectedEntry ? window.providerLabel(window.selectedEntry.provider) : ""
                            color: window.primaryText
                            font.pixelSize: 15; font.weight: Font.DemiBold
                            Layout.fillWidth: true; elide: Text.ElideRight
                        }
                        Label {
                            text: window.selectedEntry ? window.selectedEntry.accountLabel : ""
                            visible: text !== ""
                            color: window.secondaryText
                            font.pixelSize: 12; elide: Text.ElideMiddle
                            Layout.maximumWidth: 150
                            textFormat: Text.PlainText
                        }
                    }
                    RowLayout {
                        width: parent.width
                        Label {
                            visible: !window.selectedEntry || !window.selectedEntry.error || desktop.busy || !!desktop.updated
                            text: desktop.busy ? qsTr("Refreshing usage…") :
                                desktop.updated ? qsTr("Updated %1").arg(desktop.updated) : qsTr("Waiting for usage…")
                            color: window.secondaryText; font.pixelSize: 12
                            Layout.fillWidth: true; elide: Text.ElideRight
                        }
                        Label {
                            text: window.selectedEntry ? window.selectedEntry.plan : ""
                            visible: text !== ""
                            color: window.secondaryText; font.pixelSize: 12
                            textFormat: Text.PlainText
                        }
                    }
                    Label {
                        visible: text !== ""
                        text: window.selectedEntry ? window.selectedEntry.error : ""
                        color: "#cf7443"
                        font.pixelSize: 12; wrapMode: Text.Wrap
                        width: parent.width; textFormat: Text.PlainText
                    }
                    // Provider service status (from its public status page), kept apart from usage errors:
                    // it names the provider and the affected components, and opens the status page.
                    Label {
                        id: serviceStatus
                        readonly property var entry: window.selectedEntry
                        readonly property string url: (entry && entry.statusUrl) || ""
                        visible: !!entry && !!entry.status && !entry.error
                        text: !visible ? "" : "⚠ " + qsTr("%1 service status: %2").arg(window.providerLabel(entry.provider)).arg(entry.status) +
                            (entry.statusAffected && entry.statusAffected.length ?
                                "\n" + qsTr("Affected: %1").arg(entry.statusAffected.join(", ")) : "")
                        color: "#c9902f"
                        font.pixelSize: 12; wrapMode: Text.Wrap
                        width: parent.width; textFormat: Text.PlainText
                        HoverHandler { id: serviceStatusHover; cursorShape: serviceStatus.url ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        TapHandler { onTapped: if (serviceStatus.url) Qt.openUrlExternally(serviceStatus.url) }
                        ToolTip.visible: serviceStatusHover.hovered && serviceStatus.url !== ""
                        ToolTip.delay: 500
                        ToolTip.text: qsTr("Open the status page")
                    }
                    Rectangle { width: parent.width; height: 1; color: window.dividerColor }
                    // Modeled by count, not by the windows array: rows are reused across tab switches and refreshes
                    // (a new array rebuilt every row), so bars animate to the new values instead of popping in.
                    Repeater {
                        id: metricRows
                        readonly property var windows: window.selectedEntry ? Usage.displayWindows(window.selectedEntry) : []
                        model: windows.length
                        MenuMetric {
                            required property int index
                            width: parent.width
                            // A row being removed can briefly outlive its window; keep it renderable.
                            metric: metricRows.windows[index] || ({label: "", remaining: 0, resetsAt: "", pace: ""})
                            quotaDisplay: desktop.settings.quotaDisplay
                            resetDisplay: desktop.settings.resetDisplay
                            showPace: desktop.settings.showPace
                            warningColors: desktop.settings.warningColors
                            notifyThreshold: desktop.settings.notifyThreshold
                            accent: window.colorFor(window.selectedEntry)
                            primaryText: window.primaryText
                            secondaryText: window.secondaryText
                            trackColor: window.trackColor
                            reduceMotion: !!desktop.reduceMotion
                        }
                    }
                    ColumnLayout {
                        id: extraDetailsSection
                        readonly property bool hasCredits: !!(window.selectedEntry &&
                            window.selectedEntry.credits !== null &&
                            window.selectedEntry.credits !== undefined)
                        readonly property var extra: window.selectedEntry ? window.selectedEntry.extraUsage : null
                        readonly property string summaryText: Usage.extraUsageText(extra, qsTr("%1 remaining"))
                        readonly property bool hasExtra: summaryText !== ""
                        readonly property string extraTitle: extra && extra.balance !== null && extra.balance !== undefined
                            ? qsTr("Balance") : qsTr("Extra usage")
                        readonly property string toggleTitle: hasCredits && hasExtra
                            ? qsTr("Credits & extra usage")
                            : hasCredits ? qsTr("Credits") : extraTitle
                        visible: hasCredits || hasExtra
                        width: parent.width
                        spacing: 8
                        readonly property string creditsText: hasCredits
                            ? qsTr("%1 remaining").arg(String(window.selectedEntry.credits)) : ""
                        Rectangle { Layout.fillWidth: true; height: 1; color: window.dividerColor }
                        // Expander header styled like the metric rows above it: title flush with their labels, the
                        // headline value on the right so the collapsed state still answers "how much is left", and a
                        // drawn chevron (Windows Expander puts it on the right and flips it when open).
                        AbstractButton {
                            id: extraDetailsToggle
                            objectName: "extraDetailsToggle"
                            Layout.fillWidth: true
                            // Hover fill reaches 8 px past the text on both sides while the text stays aligned.
                            Layout.leftMargin: -8
                            Layout.rightMargin: -8
                            implicitHeight: 32
                            leftPadding: 8
                            rightPadding: 8
                            hoverEnabled: true
                            onClicked: {
                                // Opening clears any prior hold before growing so naturalHeight locks in the new
                                // expanded height; closing keeps that height until the collapse animation finishes.
                                if (!window.extraDetailsExpanded) {
                                    collapseSettle.stop();
                                    window.heldHeight = 0;
                                    window.extraDetailsExpanded = true;
                                } else {
                                    window.extraDetailsExpanded = false;
                                    collapseSettle.restart();
                                }
                            }
                            Accessible.name: extraDetailsSection.toggleTitle
                            Accessible.role: Accessible.Button
                            background: Rectangle {
                                radius: 6
                                color: extraDetailsToggle.pressed ? Qt.rgba(window.primaryText.r, window.primaryText.g, window.primaryText.b, 0.12)
                                    : extraDetailsToggle.hovered ? window.hoverColor : "transparent"
                                Behavior on color { ColorAnimation { duration: window.fadeMs } }
                            }
                            contentItem: RowLayout {
                                spacing: 10
                                Label {
                                    text: extraDetailsSection.toggleTitle
                                    color: window.primaryText
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    Layout.fillWidth: true
                                }
                                Label {
                                    // Collapsed preview: credits when present, otherwise the extra-usage summary.
                                    text: extraDetailsSection.hasCredits ? extraDetailsSection.creditsText
                                        : extraDetailsSection.summaryText
                                    opacity: window.extraDetailsExpanded ? 0 : 1
                                    color: window.secondaryText
                                    font.pixelSize: 12
                                    font.features: ({ "tnum": 1 })
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    horizontalAlignment: Text.AlignRight
                                    Layout.maximumWidth: extraDetailsToggle.availableWidth * 0.55
                                    Behavior on opacity { NumberAnimation { duration: window.fadeMs } }
                                }
                                Canvas {
                                    id: extraChevron
                                    Layout.preferredWidth: 10
                                    Layout.preferredHeight: 10
                                    Layout.alignment: Qt.AlignVCenter
                                    readonly property color stroke: window.secondaryText
                                    onStrokeChanged: requestPaint()
                                    rotation: window.extraDetailsExpanded ? 180 : 0
                                    Behavior on rotation {
                                        NumberAnimation {
                                            duration: window.motionMs
                                            easing.type: Easing.BezierSpline
                                            easing.bezierCurve: window.fastInCurve
                                        }
                                    }
                                    onPaint: {
                                        const ctx = getContext("2d");
                                        ctx.reset();
                                        ctx.strokeStyle = stroke;
                                        ctx.lineWidth = 1.4;
                                        ctx.lineCap = "round";
                                        ctx.lineJoin = "round";
                                        ctx.beginPath();
                                        ctx.moveTo(1.5, 3.5);
                                        ctx.lineTo(5, 7);
                                        ctx.lineTo(8.5, 3.5);
                                        ctx.stroke();
                                    }
                                }
                            }
                        }
                        Item {
                            id: extraDetailsClip
                            Layout.fillWidth: true
                            Layout.preferredHeight: window.extraDetailsExpanded ? extraDetailsBody.implicitHeight : 0
                            clip: true
                            Behavior on Layout.preferredHeight {
                                NumberAnimation {
                                    duration: window.motionMs
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: window.fastInCurve
                                }
                            }
                            // Key/value rows aligned with the header text (no extra indent).
                            ColumnLayout {
                                id: extraDetailsBody
                                objectName: "extraDetailsBody"
                                visible: window.extraDetailsExpanded || extraDetailsClip.height > 0
                                opacity: window.extraDetailsExpanded ? 1 : 0
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: 6
                                Behavior on opacity {
                                    NumberAnimation { duration: window.fadeMs }
                                }
                                RowLayout {
                                    visible: extraDetailsSection.hasCredits
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Label {
                                        text: qsTr("Credits")
                                        color: window.secondaryText; font.pixelSize: 12
                                        Layout.fillWidth: true
                                    }
                                    Label {
                                        text: extraDetailsSection.creditsText
                                        color: window.primaryText; font.pixelSize: 12; font.weight: Font.Medium
                                        font.features: ({ "tnum": 1 })
                                        textFormat: Text.PlainText
                                    }
                                }
                                RowLayout {
                                    visible: extraDetailsSection.hasExtra
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Label {
                                        text: extraDetailsSection.extraTitle
                                        color: window.secondaryText; font.pixelSize: 12
                                        Layout.alignment: Qt.AlignTop
                                    }
                                    Label {
                                        text: extraDetailsSection.summaryText
                                        color: window.primaryText; font.pixelSize: 12; font.weight: Font.Medium
                                        font.features: ({ "tnum": 1 })
                                        horizontalAlignment: Text.AlignRight
                                        Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText
                                    }
                                }
                                Item { implicitHeight: 2 }
                            }
                        }
                    }
                    ColumnLayout {
                        visible: desktop.settings.showCosts && window.selectedEntry &&
                            ["codex", "claude"].indexOf(window.selectedEntry.provider) >= 0 &&
                            (window.selectedCost !== null || desktop.costBusy || desktop.costError !== "")
                        width: parent.width
                        spacing: 8
                        Rectangle { Layout.fillWidth: true; height: 1; color: window.dividerColor }
                        Label { text: qsTr("Cost across accounts"); color: window.primaryText; font.pixelSize: 15; font.weight: Font.DemiBold }
                        Label {
                            text: desktop.costBusy ? qsTr("Reading local history…") : desktop.costError
                            visible: text !== ""
                            color: window.secondaryText; font.pixelSize: 12
                            Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText
                        }
                        Label {
                            text: window.selectedCost ? qsTr("Today %1").arg(Usage.money(window.selectedCost.today)) +
                                "  ·  " + qsTr("Last 30 days %1").arg(Usage.money(window.selectedCost.month)) : ""
                            visible: window.selectedCost !== null
                            color: window.primaryText; font.pixelSize: 13
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                        }
                        Label {
                            visible: window.selectedCost !== null
                            text: window.selectedCost ? qsTr("%1 tokens").arg(Usage.count(window.selectedCost.tokens)) + " · " +
                                Usage.provenance(window.selectedCost.provenance) : ""
                            color: window.secondaryText; font.pixelSize: 12
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                        }
                        Repeater {
                            model: window.selectedCost ? [window.selectedCost.error, window.selectedCost.coverage] : []
                            Label {
                                required property string modelData
                                text: modelData; visible: text !== ""
                                color: window.secondaryText; font.pixelSize: 12
                                Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText
                            }
                        }
                        Button { text: qsTr("Spending details"); onClicked: window.openPage("spending") }
                    }
                    Repeater {
                        model: window.selectedEntry ? window.selectedEntry.details : []
                        ColumnLayout {
                            required property var modelData
                            width: parent.width
                            spacing: 6
                            Rectangle { Layout.fillWidth: true; height: 1; color: window.dividerColor }
                            Label {
                                text: modelData.title
                                visible: text !== ""
                                color: window.primaryText
                                font.pixelSize: 14; font.weight: Font.DemiBold
                                Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText
                            }
                            Repeater {
                                model: modelData.rows
                                Label {
                                    required property var modelData
                                    text: modelData.label + ": " + modelData.value +
                                        (modelData.secondaryValue ? " · " + modelData.secondaryValue : "")
                                    color: window.secondaryText
                                    font.pixelSize: 12
                                    Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText
                                }
                            }
                        }
                    }
                }
                Item { width: 1; height: 18 }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: window.dividerColor }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 12; Layout.rightMargin: 12
            Layout.topMargin: 6; Layout.bottomMargin: 8
            spacing: 1
            ActionRow {
                visible: !!desktop.updateInfo && desktop.updateInfo.state === "available"
                text: qsTr("Download update (%1)").arg(desktop.updateInfo ? desktop.updateInfo.latestVersion || "" : "")
                onClicked: { window.hide(); desktop.openUpdateDownload(); }
            }
            ActionRow { text: qsTr("Refresh"); enabled: !desktop.busy; onClicked: desktop.refresh() }
            ActionRow { text: qsTr("Settings…"); onClicked: window.openPage("settings") }
            ActionRow { text: qsTr("About %1").arg(window.appName); onClicked: about.open() }
            ActionRow { text: qsTr("Quit"); onClicked: Qt.quit() }
        }
    }
    Dialog {
        id: about
        anchors.centerIn: parent
        modal: true
        title: qsTr("About %1").arg(window.appName)
        // Explicit button so its label follows the app language (Qt's own translations aren't shipped).
        footer: DialogButtonBox {
            Button { text: qsTr("OK"); DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole }
        }
        Label { text: window.appName + " " + Qt.application.version; padding: 14 }
    }
    component CapsuleIconButton: ToolButton {
        required property string glyph
        property int glyphSize: 13
        property string tip: ""
        Layout.preferredWidth: 22
        Layout.preferredHeight: 30
        padding: 0
        hoverEnabled: true
        Accessible.name: tip
        ToolTip.visible: hovered && tip !== ""
        ToolTip.delay: 600
        ToolTip.text: tip
        contentItem: Label {
            text: parent.glyph
            font.pixelSize: parent.glyphSize
            color: parent.hovered ? window.primaryText : window.secondaryText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 6
            color: parent.hovered || parent.down ? window.hoverColor : "transparent"
        }
    }
    component ActionRow: Button {
        Layout.fillWidth: true
        implicitHeight: 31
        flat: true
        contentItem: Label {
            text: parent.text
            color: parent.hovered || parent.down ? "white" : window.primaryText
            font.pixelSize: 13
            verticalAlignment: Text.AlignVCenter
            leftPadding: 10
        }
        background: Rectangle {
            radius: 6
            color: parent.hovered || parent.down ? window.accent : "transparent"
        }
    }
}
