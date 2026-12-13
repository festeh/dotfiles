pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: panel
    objectName: "usage-panel"

    required property bool active
    property var remote: ({})
    property var claude: null
    property bool offline: false
    property double checked: 0
    property double now: Date.now()
    property double lastClaudeAttempt: 0
    property bool claudeFailed: false
    readonly property var creditProviders: ["openai_api", "google_api"]
    property var creditFailures: ({})
    property double lastCreditAttempt: 0
    readonly property int creditCooldown: Math.max(0, Math.ceil((lastCreditAttempt + 60000 - now) / 1000))
    property bool pendingRefresh: false
    property string request
    spacing: 10

    function refreshCredits(): void {
        now = Date.now();
        if (!active || creditReader.running || creditCooldown) return;
        lastCreditAttempt = now;
        creditFailures = {};
        creditReader.running = true;
    }

    function acceptReadings(rows: var, billing: bool): void {
        // A server snapshot may have been collected before the billing upload.
        const next = billing ? Object.assign({}, remote) : rows;
        const failures = Object.assign({}, creditFailures);
        for (const id of creditProviders) {
            const incoming = rows[id]?.checked || 0;
            const saved = remote[id]?.checked || 0;
            if (saved > incoming) next[id] = remote[id];
            else if (incoming) next[id] = rows[id];
            if (billing) failures[id] = !incoming;
            else if (incoming > saved) failures[id] = false;
        }
        creditFailures = failures;
        remote = next;
    }

    function read(action: string): void {
        now = Date.now();
        // Opening Widgets and the visible-page timer must never open billing tabs.
        if (action === "refresh") refreshCredits();
        if (reader.running) {
            if (action === "refresh" && request !== "refresh") pendingRefresh = true;
            return;
        }
        request = action;
        const command = ["python3", Quickshell.shellPath("provider_usage.py")];
        if (action === "refresh") command.push("--refresh");
        reader.command = command;
        reader.running = true;
    }

    function acceptCache(value: var): void {
        if (value?.checked !== claude?.checked) claudeFailed = false;
        claude = value;
        // Only a user action can start Claude Code. The visible-page timer is passive.
        if (!active || claudeReader.running || now - lastClaudeAttempt < 60000) return;
        if (request === "refresh" || (request === "show" && claudeCard.outdated)) {
            lastClaudeAttempt = now;
            claudeFailed = false;
            claudeReader.running = true;
        }
    }

    function duration(ms: real): string {
        const minutes = Math.max(1, Math.ceil(ms / 60000));
        const hours = Math.floor(minutes / 60);
        if (hours >= 24) return Math.floor(hours / 24) + "d " + hours % 24 + "h";
        return hours ? hours + "h " + minutes % 60 + "m" : minutes + "m";
    }

    function dateLabel(ms: real): string {
        return Qt.formatDateTime(new Date(ms), "d MMM");
    }

    // Both billing pages supply calendar dates, encoded as UTC midnight by the reader.
    // Compare with the local calendar day without guessing a cutoff time.
    function daysUntilExpiry(ms: real): int {
        const today = new Date(now);
        const start = Date.UTC(today.getFullYear(), today.getMonth(), today.getDate());
        return Math.round((ms - start) / 86400000);
    }

    function expiryDate(ms: real, full: bool): string {
        const day = new Date(ms);
        const local = new Date(day.getUTCFullYear(), day.getUTCMonth(), day.getUTCDate());
        return Qt.formatDate(local, full ? "d MMM yyyy" : "d MMM");
    }

    Process {
        id: reader
        stdout: SplitParser {
            onRead: line => {
                try {
                    const value = JSON.parse(line);
                    if ("claude" in value) panel.acceptCache(value.claude);
                    else if (value.providers) {
                        panel.acceptReadings(value.providers, false);
                        panel.checked = value.checked || 0;
                        panel.offline = false;
                    } else panel.offline = true;
                } catch (_) { panel.offline = true; }
            }
        }
        onExited: code => {
            if (code !== 0) panel.offline = true;
            const again = panel.pendingRefresh && panel.active;
            panel.pendingRefresh = false;
            if (again) Qt.callLater(() => panel.read("refresh"));
        }
    }

    Process {
        id: claudeReader
        command: ["python3", Quickshell.shellPath("provider_usage.py"), "--refresh-claude"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const value = JSON.parse(line).claude;
                    panel.now = Date.now();
                    panel.claudeFailed = !value || value.checked <= (panel.claude?.checked || 0);
                    if (!panel.claudeFailed) panel.claude = value;
                } catch (_) { panel.claudeFailed = true; }
            }
        }
        onExited: code => { if (code !== 0) panel.claudeFailed = true; }
    }

    Process {
        id: creditReader
        command: ["python3", Quickshell.shellPath("provider_usage.py"), "--refresh-credits"]
        stdout: SplitParser {
            onRead: line => {
                panel.now = Date.now();
                try {
                    panel.acceptReadings(JSON.parse(line).credits, true);
                } catch (_) { panel.acceptReadings({}, true); }
            }
        }
        onExited: code => { if (code !== 0) panel.acceptReadings({}, true); }
    }

    Timer {
        running: panel.active && panel.creditCooldown > 0
        interval: 1000
        repeat: true
        onTriggered: panel.now = Date.now()
    }

    Timer {
        running: panel.active
        interval: 30000
        repeat: true
        onTriggered: panel.read("poll")
    }

    component LabelText: Text {
        color: Theme.subtext
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: Theme.fontFamily; pixelSize: 11 }
    }

    component Card: Rectangle {
        id: card
        required property string provider
        required property string title
        required property color tint
        readonly property bool local: provider === "claude"
        readonly property bool billing: panel.creditProviders.includes(provider)
        readonly property bool checking: local ? claudeReader.running : billing && creditReader.running
        readonly property bool refreshFailed: local ? panel.claudeFailed : !!panel.creditFailures[provider]
        readonly property var dataRow: local ? panel.claude : panel.remote[provider]
        readonly property var windows: dataRow?.windows || []
        readonly property double last: dataRow?.checked || 0
        readonly property bool stale: !last || panel.now - last > 600000 || !!dataRow?.failed
        readonly property bool expired: windows.some(w => (w.reset && w.reset <= panel.now)
            || (w.expires && panel.daysUntilExpiry(w.expires) < 0))
        readonly property bool outdated: stale || expired || refreshFailed || (!local && panel.offline)
        readonly property string age: !last ? "" : panel.now - last >= 86400000
            ? panel.dateLabel(last) : panel.duration(panel.now - last) + " ago"
        objectName: "usage-" + provider
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        implicitHeight: body.implicitHeight + 26
        color: Theme.surface
        radius: 12
        HoverHandler { id: hover }
        ToolTip.visible: hover.hovered && panel.active
        ToolTip.delay: 450
        ToolTip.text: [last ? "Last reading " + new Date(last).toLocaleString() : "",
            ...windows.filter(w => w.reset).map(w => w.label
                + (w.reset <= panel.now && typeof w.percent === "number" ? " · last recorded " + Number(w.percent.toFixed(1)) + "% left" : "")
                + " · reset " + new Date(w.reset).toLocaleString()),
            ...windows.filter(w => w.expires).map(w => "Grant expiry · " + panel.expiryDate(w.expires, true)),
            local ? "Claude Code refreshes stale limits on open · F5 to refresh"
                : billing ? "Refresh API credits or F5 · checks both billing pages in temporary tabs" : "",
            provider === "google_api" ? "Eligible Google Cloud credits shown in AI Studio" : ""]
            .filter(Boolean).join("\n")

        ColumnLayout {
            id: body
            anchors { fill: parent; margins: 13 }
            spacing: 9
            RowLayout {
                Layout.fillWidth: true
                spacing: 7
                Rectangle { implicitWidth: 7; implicitHeight: 7; radius: 4; color: card.tint }
                LabelText {
                    Layout.fillWidth: true
                    text: card.title
                    font { pixelSize: 13; bold: true }
                    color: Theme.text
                }
                LabelText {
                    objectName: card.objectName + "-status"
                    color: card.outdated ? Theme.attention : Theme.subtext
                    font.pixelSize: 10
                    text: card.checking ? "Checking…"
                        : card.refreshFailed ? "Refresh failed"
                        : !card.last ? "" : card.dataRow.failed ? "Error · " + card.age
                        : card.stale || card.expired ? "Stale · " + card.age
                        : card.local ? "Local" : ""
                }
            }

            Repeater {
                model: card.windows
                delegate: ColumnLayout {
                    id: meter
                    required property var modelData
                    readonly property var quota: modelData
                    readonly property bool money: !!quota.currency
                    readonly property bool expired: !!quota.reset && quota.reset <= panel.now
                    readonly property int daysLeft: quota.expires ? panel.daysUntilExpiry(quota.expires) : 0
                    readonly property bool valid: !money && !expired && typeof quota.percent === "number"
                    function cash(value: real): string { return quota.currency + value.toFixed(2); }

                    Layout.fillWidth: true
                    spacing: 5
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        LabelText {
                            objectName: card.objectName + "-label"
                            Layout.fillWidth: true
                            text: !meter.money || card.windows.length > 1 ? meter.quota.label
                                : meter.daysLeft < 0 ? "Last balance" : "Available"
                        }
                        LabelText {
                            visible: !meter.money && !!meter.quota.reset
                            text: !visible ? "" : meter.expired ? "Reset passed"
                                : "Resets in " + panel.duration(meter.quota.reset - panel.now)
                            font.pixelSize: 10
                        }
                        LabelText {
                            objectName: card.objectName + "-value"
                            text: meter.expired ? "—" : meter.money && typeof meter.quota.remaining === "number"
                                ? meter.cash(meter.quota.remaining) : meter.valid
                                    ? Number(meter.quota.percent.toFixed(1)) + "%" : "—"
                            color: (meter.valid && meter.quota.percent <= 10) || (meter.money && meter.quota.remaining === 0) ? Theme.critical
                                : card.outdated ? Theme.subtext : Theme.text
                            font { pixelSize: meter.money ? 17 : 13; bold: true }
                        }
                    }
                    Rectangle {
                        objectName: card.objectName + "-bar"
                        visible: !meter.money
                        Layout.fillWidth: true
                        implicitHeight: 5
                        radius: 3
                        color: Theme.hover
                        Rectangle {
                            height: parent.height
                            width: meter.valid ? parent.width * meter.quota.percent / 100 : 0
                            radius: 3
                            color: meter.quota.percent <= 10 ? Theme.critical : card.tint
                            opacity: card.outdated ? 0.5 : 1
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        visible: meter.money && (card.billing || !!meter.quota.reset || !!meter.quota.expires)
                        spacing: 6
                        LabelText {
                            id: expiry
                            objectName: card.objectName + "-expiry"
                            Layout.fillWidth: true
                            color: meter.quota.expires && meter.daysLeft <= 7 ? Theme.attention : Theme.subtext
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 10
                            text: {
                                if (meter.quota.expires) {
                                    const when = meter.daysLeft < 0 ? "Expired" : meter.daysLeft === 0 ? "Expires today"
                                        : meter.daysLeft === 1 ? "Expires tomorrow" : "Expires in " + meter.daysLeft + "d";
                                    return when + " · " + panel.expiryDate(meter.quota.expires, false);
                                }
                                if (meter.quota.reset) return meter.expired ? "Reset passed"
                                    : "Resets in " + panel.duration(meter.quota.reset - panel.now) + " · " + panel.dateLabel(meter.quota.reset);
                                return meter.quota.remaining === 0 ? "No credits to expire" : "No expiry reported";
                            }
                        }
                        LabelText {
                            objectName: card.objectName + "-expiring"
                            visible: !!meter.quota.expires && typeof meter.quota.expiring === "number"
                            text: visible ? meter.cash(meter.quota.expiring) : ""
                            color: expiry.color
                            font.bold: true
                        }
                    }
                }
            }
            LabelText {
                Layout.fillWidth: true
                visible: !card.windows.length || (card.local && card.outdated && !claudeReader.running)
                text: card.local && claudeReader.running ? "Reading Team limits…"
                    : card.local && card.windows.length ? "F5 to refresh Claude Code limits"
                    : reader.running ? "Loading…" : "No reading available"
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        LabelText {
            Layout.fillWidth: true
            text: "AI usage"
            color: Theme.text
            font { pixelSize: 15; bold: true }
        }
        LabelText {
            Layout.maximumWidth: Math.max(60, panel.width - 275)
            color: panel.offline ? Theme.attention : Theme.subtext
            text: "Remaining  ·  " + (reader.running ? "Checking server…" : panel.offline
                ? "Server offline" : panel.checked ? "Server checked " + Qt.formatDateTime(new Date(panel.checked), "HH:mm") : "Waiting…")
        }
        CalendarAction {
            objectName: "usage-refresh-credits"
            Accessible.name: "Refresh API credits"
            Accessible.description: "Check OpenAI and Gemini billing in temporary browser tabs"
            text: creditReader.running ? "Checking credits…" : panel.creditCooldown
                ? "Refresh in " + panel.creditCooldown + "s" : "Refresh API credits"
            enabled: !creditReader.running && !panel.creditCooldown
            emphasized: true
            opacity: enabled ? 1 : 0.7
            implicitWidth: 172
            ToolTip.visible: hovered && panel.active
            ToolTip.delay: 450
            ToolTip.text: Accessible.description
            onClicked: panel.refreshCredits()
        }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: width < 610 ? 1 : 2
        columnSpacing: 10
        rowSpacing: 10
        ColumnLayout {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            spacing: 10
            Card { provider: "chatgpt"; title: "ChatGPT"; tint: Theme.positive }
            Card { id: claudeCard; provider: "claude"; title: "Claude Team"; tint: Theme.warning }
        }
        Card { provider: "antigravity"; title: "Antigravity"; tint: Theme.accent }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: width < 610 ? 1 : 3
        columnSpacing: 10
        rowSpacing: 10
        Card { provider: "ollama"; title: "Ollama Cloud"; tint: Theme.attention }
        Card { provider: "openai_api"; title: "OpenAI API"; tint: Theme.positive }
        Card { provider: "google_api"; title: "Gemini API"; tint: Theme.running }
    }
}
