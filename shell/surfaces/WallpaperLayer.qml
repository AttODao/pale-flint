pragma ComponentBehavior: Bound
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../core/WallpaperModel.js" as WallpaperModel

// Wallpaper coexistence layer:
// - When Config.wallpaper.mode === "external" (default; e.g. linux-wallpaperengine
//   on attodesk or neowall on attolap), creates ZERO Wayland layer surface.
// - When Config.wallpaper.mode === "builtin", renders Architectural Mineral canvas
//   with a subtle sparkAmber horizon wash or Config.wallpaper.path image on WlrLayer.Background.
Scope {
    id: root

    readonly property bool builtinEnabled: !!(Config.wallpaper && Config.wallpaper.mode === "builtin")
    readonly property string imagePath: (Config.wallpaper && Config.wallpaper.path)
        ? String(Config.wallpaper.path)
        : ""
    readonly property string imageSourceUrl: WallpaperModel.toImageSourceUrl(root.imagePath, Config.homeDir)

    Loader {
        active: root.builtinEnabled
        sourceComponent: Component {
            Variants {
                model: Quickshell.screens

                PanelWindow {
                    required property var modelData
                    screen: modelData

                    anchors {
                        top: true
                        bottom: true
                        left: true
                        right: true
                    }
                    exclusiveZone: -1
                    WlrLayershell.layer: WlrLayer.Background
                    WlrLayershell.namespace: "pale-flint-wallpaper"
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    color: Theme.canvas

                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Theme.canvas }
                            GradientStop { position: 0.68; color: Theme.canvas }
                            GradientStop {
                                position: 1.0
                                color: Qt.rgba(Theme.sparkAmber.r, Theme.sparkAmber.g, Theme.sparkAmber.b, 0.10)
                            }
                        }
                    }

                    Image {
                        anchors.fill: parent
                        visible: root.imageSourceUrl.length > 0 && status === Image.Ready
                        source: root.imageSourceUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
            }
        }
    }
}
