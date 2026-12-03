import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../Shared/Usage.js" as Usage

ColumnLayout {
    id: root
    required property var metric
    property string quotaDisplay: "used"
    property string resetDisplay: "countdown"
    property bool showPace: true
    property bool warningColors: true
    property int notifyThreshold: 20
    property color accent
    property color primaryText
    property color secondaryText
    property color trackColor
    property bool reduceMotion: false
    readonly property int amount: Usage.quotaValue(metric.remaining, quotaDisplay)
    readonly property bool warning: warningColors && metric.remaining <= notifyThreshold
    spacing: 5
    Layout.fillWidth: true

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Label {
            text: root.metric.label + "  " + (root.quotaDisplay === "used" ? qsTr("%1% used") : qsTr("%1% left")).arg(root.amount)
            color: root.primaryText
            font.pixelSize: 13
            font.weight: Font.Medium
            // Tabular digits: "5%" → "100%" changes no glyph widths, so the row does not wobble as values update.
            font.features: ({ "tnum": 1 })
            elide: Text.ElideRight
            Layout.fillWidth: true
            textFormat: Text.PlainText
        }
        Label {
            text: Usage.resetText(root.metric.resetsAt, clock.now, root.resetDisplay, root.metric.remaining)
            visible: text !== ""
            color: root.secondaryText
            font.pixelSize: 11
            horizontalAlignment: Text.AlignRight
            wrapMode: Text.Wrap
            Layout.maximumWidth: root.width * 0.48
            textFormat: Text.PlainText
        }
    }
    Rectangle {
        id: track
        Layout.fillWidth: true
        implicitHeight: 6
        radius: 3
        color: root.trackColor
        Accessible.role: Accessible.ProgressBar
        Accessible.name: root.metric.label + ": " +
            (root.quotaDisplay === "used" ? qsTr("%1% used") : qsTr("%1% left")).arg(root.amount)
        Rectangle {
            width: track.width * Math.max(0, Math.min(100, root.amount)) / 100
            height: parent.height
            radius: parent.radius
            color: root.warning ? "#d9874a" : root.accent
            // Windows "point to point" curve; instant when the system's Animation effects are off.
            Behavior on width {
                NumberAnimation {
                    duration: root.reduceMotion ? 0 : 250
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.55, 0, 0, 1, 1, 1]
                }
            }
            Behavior on color {
                ColorAnimation { duration: 160 }
            }
        }
    }
    Label {
        Layout.fillWidth: true
        visible: root.showPace && text !== ""
        text: root.metric.pace || ""
        color: root.secondaryText
        font.pixelSize: 11
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
    }
    Timer {
        id: clock
        property double now: Date.now()
        interval: 30000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: now = Date.now()
    }
}
