import QtQuick

Timer {
    required property var provider
    required property string transportError
    readonly property bool temporaryFailure: !["auth", "setup"].includes(provider.status)
        && (!!transportError || ["stale", "error"].includes(provider.status))
    property bool expired: false
    readonly property bool recovering: temporaryFailure && !expired
    readonly property var display: {
        if (recovering) {
            const cached = provider.status === "ok" || provider.status === "stale";
            return Object.assign({}, provider, {status: cached ? "ok" : "loading",
                message: provider.actionError ? provider.message : ""});
        }
        if (temporaryFailure && transportError)
            return Object.assign({}, provider, {status: "error", message: transportError});
        return provider;
    }
    onTemporaryFailureChanged: {
        expired = false;
        if (temporaryFailure) restart();
        else stop();
    }
    onTriggered: expired = true
}
