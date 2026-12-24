pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"

// Persistent Tablet Home Screen (WlrLayer.Bottom).
// Keeps the PanelWindow mapped whenever Profile.homeScreenEnabled is true for zero
// surface teardown and zero black flash; inner HomeScreenContent smoothly fades out
// when isHomeVisible is false so translucent fullscreen apps show only WallpaperLayer.
PanelWindow {
    id: root

    property var appRegistry: null
    property var mprisService: null
    property var powerService: null
    property var notificationService: null
    property var dockController: null
    property var droidloomService: null
    property var clockCalendarService: null
    property var calendarEvents: []
    property bool isHomeVisible: true
    property bool tailscaleConnected: false
    property string weatherSummary: ""
    property int attosJobsRunning: 0
    property var attosJobsHistory: []

    property alias activeTab: content.activeTab
    property alias currentPage: content.currentPage
    property alias activeFolder: content.activeFolder
    property alias quickActionApp: content.quickActionApp

    signal calendarRequested()
    signal notificationsRequested()
    signal attosJobsRequested()
    signal spotlightRequested()
    signal appLaunched(string appId)
    signal launchActionRequested(string appId, string action)

    visible: Profile.homeScreenEnabled

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: -1
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: root.isHomeVisible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    WlrLayershell.namespace: "pale-flint-home"
    color: "transparent"

    function openFolder(folderEntry) {
        content.openFolder(folderEntry);
    }

    function closeFolder() {
        content.closeFolder();
    }

    function setActiveTab(tabId) {
        return content.setActiveTab(tabId);
    }

    function stepTab(delta) {
        return content.stepTab(delta);
    }

    function nextPage() {
        content.nextPage();
    }

    function prevPage() {
        content.prevPage();
    }

    HomeScreenContent {
        id: content
        anchors.fill: parent
        appRegistry: root.appRegistry
        mprisService: root.mprisService
        powerService: root.powerService
        notificationService: root.notificationService
        dockController: root.dockController
        droidloomService: root.droidloomService
        clockCalendarService: root.clockCalendarService
        calendarEvents: root.calendarEvents
        isHomeVisible: root.isHomeVisible
        tailscaleConnected: root.tailscaleConnected
        weatherSummary: root.weatherSummary
        attosJobsRunning: root.attosJobsRunning
        attosJobsHistory: root.attosJobsHistory

        onCalendarRequested: root.calendarRequested()
        onNotificationsRequested: root.notificationsRequested()
        onAttosJobsRequested: root.attosJobsRequested()
        onSpotlightRequested: root.spotlightRequested()
        onAppLaunched: function(appId) { root.appLaunched(appId); }
        onLaunchActionRequested: function(appId, action) { root.launchActionRequested(appId, action); }
    }
}
