//@ pragma IconTheme Papirus-Dark

import QtQuick
import QtTest
import Quickshell

ShellRoot {
    id: root
    property int phase: 0
    property var events: null
    Launcher {
        id: launcher
        testMode: true
        helperCommand: ["python3", Quickshell.shellPath("mock.py")]
    }
    FloatingWindow {
        visible: true
        implicitWidth: 80
        implicitHeight: 60
        KeepAwakeWidget {
            id: awakeIndicator
            keepAwake: launcher.keepAwake
            onActivated: launcher.open("widgets")
        }
    }
    function require(value, message): void { if (!value) throw new Error(message); }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (let child of item.children || []) { const found=find(child,name); if(found) return found; }
        return null;
    }
    function publish(category, rows): void {
        launcher.receive(JSON.stringify({type:"catalog", category:category, rows:rows, loading:false, message:""}));
    }

    function checkCreditCards(content): void {
        const panel = find(content, "usage-panel");
        const saved = panel.now;
        const expiry = find(content, "usage-openai_api-expiry");
        const balance = find(content, "usage-openai_api-label");
        require(find(content, "usage-ollama-expiry").text.startsWith("Resets in "), "Lost monthly reset");
        require(find(content, "usage-chatgpt-bar").visible, "Lost subscription quota bar");
        panel.now = new Date(2027, 11, 1, 23, 59).getTime();
        for (const id of ["openai_api", "google_api", "ollama"]) {
            require(!find(content, "usage-" + id + "-bar").visible, "Credit card still uses total-based bar");
            require(find(content, "usage-" + id + "-label").text === "Available", "Missing available balance");
        }
        require(expiry.text.startsWith("Expires in 31d · "), "Missing next grant countdown and date");
        require(find(content, "usage-openai_api-expiring").text === "$1.50", "Wrong expiring amount");
        require(find(content, "usage-google_api-expiry").text.startsWith("Expires in 213d · "), "Wrong Gemini countdown");
        panel.now = new Date(2027, 11, 31, 23, 59).getTime();
        require(expiry.text.startsWith("Expires tomorrow"), "Missing tomorrow label");
        panel.now = new Date(2028, 0, 1, 12).getTime();
        require(expiry.text.startsWith("Expires today"), "Grant treated as expired at UTC midnight");
        panel.now = new Date(2028, 0, 2).getTime();
        require(expiry.text.startsWith("Expired") && balance.text === "Last balance", "Expired credits marked available");
        panel.now = saved;
    }

    function checkClipboardNavigation(field): void {
        const view = find(launcher.windowItem.contentItem, "launcher-results");
        require(launcher.currentIndex === 0 && view.currentItem.Accessible.name === "1. Entry 40",
            "Fresh history did not open on the newest entry");
        const row = view.currentItem;
        const number = find(row, "launcher-row-number");
        const icon = find(row, "launcher-result-icon");
        const title = find(row, "launcher-result-title");
        require(number.visible && number.text === "1" && title.text === row.modelData.title,
            "The number and clipboard preview must be separate");
        require(number.mapToItem(row, number.width, 0).x < icon.mapToItem(row, 0, 0).x
            && icon.mapToItem(row, icon.width, 0).x < title.mapToItem(row, 0, 0).x,
            "Expected the number, then the icon, then the clipboard preview");
        events.keyClick(Qt.Key_Up, Qt.NoModifier, 0);
        require(launcher.currentIndex === 0, "Up wrapped to the oldest entry");
        events.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
        require(view.currentItem.Accessible.name === "2. Recent match", "Down skipped the second entry");
        publish("power", []);
        require(launcher.currentIndex === 1, "Background catalog update moved the clipboard selection");

        const newEntry = {id:"clip:41", title:"New entry", clipboardKind:"text"};
        publish("clipboard", [newEntry].concat(launcher.results));
        require(launcher.currentIndex === 2 && launcher.results[2].id === "clip:39",
            "New copy moved selection away from the entry being read");
        field.text = "match";
        require(view.currentItem.Accessible.name === "1. Recent match", "Search did not start with the newest match");
        events.keyClick(Qt.Key_J, Qt.ControlModifier, 0);
        require(view.currentItem.Accessible.name === "2. Match", "Ctrl+J skipped an older match");
        events.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
        require(launcher.currentIndex === 1, "Down wrapped at the end of the matches");
        field.text = "";
        for (let i = 0; i < 15; ++i) events.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
        require(launcher.currentIndex === 15 && view.contentY > view.originY, "Down did not scroll through history");
        launcher.close();
        launcher.open("clipboard");
        require(launcher.currentIndex === 0 && view.atYBeginning, "Reopening retained the old scroll position");
        field.forceActiveFocus();
        events.keyClick(Qt.Key_Down, Qt.NoModifier, 0);
    }
    Timer {
        interval: 100; running: true; repeat: true
        onTriggered: {
            try {
                if(root.phase===0 && !launcher.transportReady) return;
                const field=root.find(launcher.windowItem.contentItem,"launcher-search");
                if(root.phase===0) {
                    root.require(!awakeIndicator.visible,"Stay awake indicator shown in normal sleep mode");
                    root.events=Qt.createQmlObject('import QtTest; TestEvent {}',field,'launcher-events');
                    launcher.open("apps"); root.phase=1;
                } else if(root.phase===1) {
                    root.require(root.find(launcher.windowItem.contentItem,"launcher-refresh-icon").status===Image.Ready,"Refresh icon did not load");
                    root.require(field.activeFocus,"Search not focused");
                    field.text="alpha";
                    root.require(launcher.results.length===2,"Search failed");
                    root.require(events.keyClick(Qt.Key_J,Qt.ControlModifier,0),"Ctrl+j not delivered");
                    root.require(launcher.currentIndex===1,"Ctrl+j did not select next result");
                    events.keyClick(Qt.Key_L,Qt.ControlModifier,0); root.phase=2;
                } else if(root.phase===2 && launcher.results.length===2) {
                    root.require(launcher.category==="books" && launcher.query==="alpha","Category switch lost query");
                    launcher.currentIndex=1;
                    launcher.receive(JSON.stringify({type:"cover",id:"book:alpha",source:""}));
                    root.require(launcher.currentIndex===1,"Cover update moved keyboard selection");
                    events.keyClick(Qt.Key_Escape,Qt.NoModifier,0);
                    root.require(!launcher.opened,"Escape did not close");
                    launcher.open("apps");
                    root.require(launcher.query==="","Reopening retained query");
                    root.phase=3;
                } else if(root.phase===3) {
                    field.forceActiveFocus();
                    events.keyClick(Qt.Key_Return,Qt.NoModifier,0);
                    root.require(!launcher.opened,"Enter did not close app launcher"); root.phase=4;
                } else if(root.phase===4) {
                    root.publish("clipboard", [{id:"clip:2", title:"Old cached entry", clipboardKind:"text"}]);
                    launcher.open("clipboard"); root.phase=5;
                } else if(root.phase===5 && launcher.results.length===40) {
                    root.checkClipboardNavigation(field);
                    root.phase=6;
                } else if(root.phase===6 && launcher.results.length===40) {
                    root.require(launcher.currentIndex===1 && launcher.results[1].id==="clip:39",
                        "A Down press during opening jumped when fresh history arrived");
                    field.forceActiveFocus();
                    events.keyClick(Qt.Key_Return,Qt.ShiftModifier,0);
                    root.require(!launcher.opened,"Shift+Enter did not close clipboard"); root.phase=7;
                } else if(root.phase===7) {
                    launcher.open("widgets"); root.phase=8;
                } else if(root.phase===8 && launcher.results.length===3) {
                    const content = launcher.windowItem.contentItem;
                    if (!root.find(content, "usage-chatgpt-value") || root.find(content, "usage-claude-value")?.text !== "0%") return;
                    root.require(root.find(content, "usage-chatgpt-value").text === "42%", "Missing remote allowance");
                    root.require(root.find(content, "usage-claude-value").text === "0%", "Lost exhausted Team allowance");
                    root.require(root.find(content, "usage-google_api-value").text === "€3.00", "Credit units missing");
                    root.require(root.find(content, "usage-google_api-status").text.includes("Stale"), "Old credit marked fresh");
                    root.require(root.find(content, "usage-panel").lastCreditAttempt === 0, "Opening Widgets launched billing");
                    root.require(root.find(content, "usage-openai_api-value").text === "$2.00", "Missing saved credits");
                    root.checkCreditCards(content);
                    events.keyClick(Qt.Key_F5,Qt.NoModifier,0);
                    root.phase=81;
                } else if(root.phase===81) {
                    const content = launcher.windowItem.contentItem;
                    if (root.find(content, "usage-openai_api-value")?.text !== "$80.25") return;
                    if (root.find(content, "usage-google_api-value")?.text !== "€95.00") return;
                    root.require(root.find(content, "usage-google_api-expiry").text === "No expiry reported", "Missing expiry left old date");
                    root.require(!root.find(content, "usage-refresh-credits").enabled, "Cooldown did not disable button");
                    if (root.find(content, "usage-claude-value")?.text !== "—") return;
                    root.require(root.find(content, "usage-chatgpt-value").text === "42%", "Offline refresh lost cached allowance");
                    root.require(root.find(content, "usage-claude-status").text.includes("Stale"), "Expired window presented as current");
                    const panel = root.find(content, "usage-panel");
                    root.require(panel.lastClaudeAttempt > 0, "Opening stale limits skipped Claude refresh");
                    panel.lastClaudeAttempt = 0;
                    panel.read("poll");
                    root.phase=82;
                } else if(root.phase===82) {
                    const content = launcher.windowItem.contentItem;
                    if (root.find(content, "usage-claude-value")?.text !== "0%") return;
                    root.require(root.find(content, "usage-panel").lastClaudeAttempt === 0, "Passive poll launched Claude");
                    root.require(root.find(content, "usage-openai_api-value").text === "$80.25", "Stale poll lost billing update");
                    root.require(root.find(content, "usage-google_api-value").text === "€95.00", "Stale poll lost Gemini credits");
                    events.keyClick(Qt.Key_F5,Qt.NoModifier,0);
                    root.phase=83;
                } else if(root.phase===83) {
                    const content = launcher.windowItem.contentItem;
                    if (root.find(content, "usage-claude-status").text !== "Refresh failed") return;
                    root.require(root.find(content, "usage-claude-value").text === "—", "Failed refresh lost the previous reading");
                    const panel = root.find(content, "usage-panel");
                    root.require(!panel.creditFailures.openai_api, "Billing cooldown skipped");
                    panel.lastCreditAttempt = 0;
                    const button = root.find(content, "usage-refresh-credits");
                    root.require(button.enabled && button.visible, "Missing API credit refresh button");
                    events.mouseClick(button,button.width/2,button.height/2,Qt.LeftButton,Qt.NoModifier,0);
                    root.phase=84;
                } else if(root.phase===84) {
                    const content = launcher.windowItem.contentItem;
                    if (root.find(content, "usage-openai_api-status").text !== "Refresh failed") return;
                    root.require(root.find(content, "usage-openai_api-value").text === "$80.25", "Failed check cleared saved credits");
                    root.require(root.find(content, "usage-google_api-value").text === "€94.00", "OpenAI failure blocked Gemini refresh");
                    field.text="awake";
                    launcher.currentIndex=launcher.results.findIndex(row=>row.id==="idle:awake");
                    launcher.focusInput();
                    events.keyClick(Qt.Key_Return,Qt.NoModifier,0);
                    root.require(launcher.opened,"Widget action closed launcher"); root.phase=9;
                } else if(root.phase===9 && launcher.results.find(row=>row.id==="idle:awake")?.selected) {
                    root.require(awakeIndicator.visible,"Stay awake indicator missing");
                    launcher.close();
                    root.require(awakeIndicator.visible,"Closing launcher hid Stay awake indicator");
                    events.mouseClick(awakeIndicator,awakeIndicator.width/2,awakeIndicator.height/2,Qt.LeftButton,Qt.NoModifier,0);
                    root.require(launcher.opened && launcher.category==="widgets","Stay awake indicator did not open sleep settings");
                    const awake=root.find(launcher.windowItem.contentItem,"launcher-sleep-awake");
                    events.mouseClick(awake,awake.width/2,awake.height/2,Qt.LeftButton,Qt.NoModifier,0);
                    const automatic=root.find(launcher.windowItem.contentItem,"launcher-sleep-auto");
                    events.mouseClick(automatic,automatic.width/2,automatic.height/2,Qt.LeftButton,Qt.NoModifier,0);
                    root.phase=10;
                } else if(root.phase===10 && launcher.results.find(row=>row.id==="idle:auto")?.selected) {
                    root.require(!awakeIndicator.visible,"Stay awake indicator remained after normal sleep selected");
                    root.require(!launcher.results.find(row=>row.id==="idle:awake")?.selected,"Both sleep choices selected");
                    root.require(root.find(launcher.windowItem.contentItem,"launcher-sleep-external").visible,"Other app status hidden");
                    root.find(launcher.windowItem.contentItem,"launcher-sleep-auto").forceActiveFocus();
                    events.keyClick(Qt.Key_Escape,Qt.NoModifier,0);
                    root.require(!launcher.opened,"Escape on widget card did not close");
                    launcher.open("widgets");
                    field.text="awake";
                    const button=root.find(launcher.windowItem.contentItem,"launcher-category-books");
                    events.mouseClick(button,button.width/2,button.height/2,Qt.LeftButton,Qt.NoModifier,0);
                    root.require(launcher.category==="books","Sidebar mouse activation failed");
                    root.require(launcher.query==="awake","Sidebar lost query");
                    root.find(launcher.windowItem.contentItem,"launcher-refresh").forceActiveFocus();
                    events.keyClick(Qt.Key_Escape,Qt.NoModifier,0);
                    root.require(!launcher.opened,"Escape on Refresh did not close");
                    launcher.receive(JSON.stringify({type:"error",message:"Late background error"}));
                    root.require(!launcher.opened,"Late error reopened dismissed launcher");
                    root.phase=11;
                } else if(root.phase===11) {
                    launcher.open("shortcuts"); root.phase=12;
                } else if(root.phase===12 && !launcher.transportReady && launcher.message.includes("Refresh to retry")) {
                    events.keyClick(Qt.Key_F5,Qt.NoModifier,0); root.phase=13;
                } else if(root.phase===13 && launcher.results[0]?.id==="shortcut:test") {
                    root.require(launcher.transportReady && !launcher.message,"Refresh did not recover failed service");
                    console.log("LAUNCHER_UI_PASSED"); Qt.quit();
                }
            } catch(error) { console.error("LAUNCHER_UI_FAILED",error.message); Qt.quit(); }
        }
    }
    Timer { interval:24000; running:true; onTriggered:{ console.error("LAUNCHER_UI_TIMEOUT",root.phase); Qt.quit(); } }
}
