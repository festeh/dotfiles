import QtQuick
import QtTest
import Quickshell

ShellRoot {
    id: root
    property int phase: 0
    property var events: null
    property double outageObserved: 0
    function require(value, message): void { if (!value) throw new Error(message); }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (let child of item.children || []) { const value=find(child,name); if(value) return value; }
        return null;
    }
    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 300
        implicitHeight: 80
        GoogleWorkWidget { id: mail; kind: "gmail"; x: 10; y: 10 }
        GoogleWorkWidget { id: calendar; kind: "calendar"; x: 120; y: 10 }
    }
    Timer {
        interval: 120; running: true; repeat: true
        onTriggered: {
            try {
                if(GoogleWorkState.gmail.status === "loading") return;
                if(root.phase === 0) {
                    root.events=Qt.createQmlObject('import QtTest; TestEvent {}',mail,'work-events');
                    root.require(mail.labelText === "2", "Unread count missing");
                    events.mouseClick(mail,mail.width/2,mail.height/2,Qt.RightButton,Qt.NoModifier,0);
                    root.require(!mail.popupOpen,"Right click opened mail popup");
                    events.mouseClick(mail,mail.width/2,mail.height/2,Qt.LeftButton,Qt.NoModifier,0);
                    root.phase=1;
                } else if(root.phase === 1 && mail.popupItem) {
                    root.require(mail.popupOpen,"Left click did not open mail popup");
                    const button=root.find(mail.popupItem.contentItem,"work-read-0");
                    root.require(button && button.enabled,"Mark as read unavailable");
                    events.mouseClick(button,button.width/2,button.height/2,Qt.LeftButton,Qt.NoModifier,0);
                    root.phase=2;
                } else if(root.phase === 2 && GoogleWorkState.gmail.unread === 1) {
                    root.require(mail.popupOpen,"Read action closed popup");
                    root.require(mail.labelText === "1","Read action did not update count");
                    const button=root.find(mail.popupItem.contentItem,"work-read-0");
                    events.mouseClick(button,button.width/2,button.height/2,Qt.LeftButton,Qt.NoModifier,0);
                    root.phase=3;
                } else if(root.phase === 3 && GoogleWorkState.snapshot.gmail.status === "stale") {
                    root.require(mail.labelText === "1" && mail.popupOpen,"Failed write hid mail or changed count");
                    root.require(!mail.attention && mail.popupItem.state.message.includes("mark this message"),
                        "A failed read action needs feedback inside the popup");
                    events.keyClick(Qt.Key_Escape,Qt.NoModifier,0);
                    root.require(!mail.popupOpen,"Escape did not close from read button");
                    const next=JSON.parse(JSON.stringify(GoogleWorkState.snapshot));
                    next.gmail.unread=0; next.gmail.rows=[];
                    GoogleWorkState.receive(JSON.stringify(next));
                    root.require(mail.labelText === "","Zero count should be hidden");
                    events.mouseClick(calendar,calendar.width/2,calendar.height/2,Qt.LeftButton,Qt.NoModifier,0);
                    root.phase=4;
                } else if(root.phase === 4 && calendar.popupItem) {
                    root.require(calendar.popupOpen,"Left click did not open meetings");
                    const entry=root.find(calendar.popupItem.contentItem,"work-entry-0");
                    events.mouseClick(entry,entry.width/2,entry.height/2,Qt.LeftButton,Qt.NoModifier,0);
                    root.require(!calendar.popupOpen,"Opening event did not dismiss meetings");
                    root.phase=5;
                } else if(root.phase === 5) {
                    events.mouseClick(calendar,calendar.width/2,calendar.height/2,Qt.RightButton,Qt.NoModifier,0);
                    root.require(!calendar.popupOpen,"Right click opened meetings popup");
                    const next=JSON.parse(JSON.stringify(GoogleWorkState.snapshot));
                    next.calendar.rows=[{id:"away",title:"Away",start:Date.now()-1000,end:Date.now()+3600000,kind:"outOfOffice",allDay:true}];
                    GoogleWorkState.receive(JSON.stringify(next));
                    root.require(calendar.iconName === "palm" && calendar.labelText === "","Out of office should use palm");
                    root.phase=6;
                } else if(root.phase === 6) {
                    root.require(GoogleWorkState.gracePeriod === 60000 && GoogleWorkState.retryInterval === 15000,
                        "Production recovery timing changed");
                    const next=JSON.parse(JSON.stringify(GoogleWorkState.snapshot));
                    next.gmail.status="ok";
                    GoogleWorkState.receive(JSON.stringify(next));
                    GoogleWorkState.gracePeriod=1400;
                    GoogleWorkState.retryInterval=350;
                    GoogleWorkState.send({action:"fixture-outage"});
                    root.phase=7;
                } else if(root.phase === 7 && GoogleWorkState.snapshot.calendar.status === "stale") {
                    root.outageObserved=Date.now();
                    root.require(!mail.attention && !calendar.attention && mail.labelText === "1"
                        && calendar.tooltip === "Example meeting", "First sync failure changed the bar");
                    root.require(!GoogleWorkState.gmail.message && !GoogleWorkState.calendar.message,
                        "First sync failure leaked into popup feedback");
                    root.phase=8;
                } else if(root.phase === 8 && GoogleWorkState.snapshot.gmail.status === "ok") {
                    root.require(!mail.attention && !calendar.attention, "Early retry showed a warning");
                    root.phase=9;
                } else if(root.phase === 9 && calendar.attention) {
                    root.require(Date.now()-root.outageObserved >= GoogleWorkState.gracePeriod-150,
                        "Calendar turned amber before its deadline");
                    root.require(!mail.attention && calendar.attentionColor === Theme.attention
                        && calendar.tooltip === "Sync unavailable.", "Persistent outage warning incorrect");
                    const next=JSON.parse(JSON.stringify(GoogleWorkState.snapshot));
                    next.gmail.status="auth"; next.calendar.status="setup";
                    GoogleWorkState.receive(JSON.stringify(next));
                    root.require(mail.attention && calendar.attention && mail.attentionColor === Theme.critical
                        && calendar.attentionColor === Theme.critical, "Sign-in or setup warning delayed");
                    next.gmail.status="ok"; next.calendar.status="ok";
                    GoogleWorkState.receive(JSON.stringify(next));
                    root.require(!mail.attention && !calendar.attention, "Recovery did not clear the bar");
                    GoogleWorkState.send({action:"fixture-exit"});
                    root.phase=10;
                } else if(root.phase === 10 && GoogleWorkState.transportError) {
                    root.require(!mail.attention && !calendar.attention && mail.labelText === "1",
                        "Helper exit dropped cached data or showed a warning");
                    root.phase=11;
                } else if(root.phase === 11 && !GoogleWorkState.transportError) {
                    root.require(mail.labelText === "2" && !mail.attention && !calendar.attention,
                        "Helper did not restart and deliver fresh data");
                    console.log("GOOGLE_WORK_UI_PASSED");
                    Qt.quit();
                }
            } catch(error) { console.error("GOOGLE_WORK_UI_FAILED",String(error)); Qt.quit(); }
        }
    }
    Timer { interval: 9000; running: true; onTriggered: { console.error("GOOGLE_WORK_UI_FAILED timeout",root.phase); Qt.quit(); } }
}
