// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import Quickshell.Services.Polkit

Scope {
    id: root

    PolkitAgent {
        id: agent
    }

    readonly property bool isRegistered: agent.isRegistered
    readonly property bool isActive: agent.isActive
    readonly property var flow: agent.flow

    readonly property string message: flow ? String(flow.message || "") : ""
    readonly property string actionId: flow ? String(flow.actionId || "") : ""
    readonly property string iconName: flow ? String(flow.iconName || "") : ""
    readonly property string inputPrompt: flow ? String(flow.inputPrompt || "Password") : "Password"
    readonly property bool isResponseRequired: !!(flow && flow.isResponseRequired)
    readonly property bool responseVisible: !!(flow && flow.responseVisible)
    readonly property string supplementaryMessage: flow ? String(flow.supplementaryMessage || "") : ""
    readonly property bool supplementaryIsError: !!(flow && flow.supplementaryIsError)
    readonly property bool failed: !!(flow && flow.failed)

    function submit(response) {
        if (flow) {
            flow.submit(String(response || ""));
        }
    }

    function cancel() {
        if (flow) {
            flow.cancelAuthenticationRequest();
        }
    }
}
