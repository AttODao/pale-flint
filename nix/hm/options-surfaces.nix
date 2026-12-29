# SPDX-License-Identifier: GPL-3.0-or-later
{
  config,
  lib,
  ...
}:

let
  gesturesData = builtins.fromJSON (builtins.readFile ../../shell/data/gestures.json);

  caldavAccountSubmodule = lib.types.submodule (
    { name, ... }:
    {
      options = {
        name = lib.mkOption {
          type = lib.types.str;
          default = name;
          description = "Display name of the CalDAV account.";
        };

        color = lib.mkOption {
          type = lib.types.str;
          default = "#211E55";
          description = "Accent color hex code for events from this account.";
        };

        serverUrl = lib.mkOption {
          type = lib.types.str;
          description = "Base CalDAV server or collection URL (e.g. Radicale endpoint).";
        };

        username = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "Username for CalDAV HTTP Basic authentication.";
        };

        calendars = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Optional calendar collection paths relative to serverUrl. When empty, serverUrl is queried directly.";
        };

        passwordFile = lib.mkOption {
          type = lib.types.str;
          description = "Runtime filesystem path to a file containing the CalDAV password. Must be a runtime path string (never a Nix store path).";
        };

        allowInsecureHttp = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Allow cleartext http:// URLs for non-loopback CalDAV servers (strongly discouraged). Loopback URLs are always allowed.";
        };
      };
    }
  );

  customBarModuleSubmodule = lib.types.submodule {
    options = {
      exec = lib.mkOption {
        type = lib.types.str;
        description = "Shell command executed periodically to produce the pill text.";
      };

      intervalSec = lib.mkOption {
        type = lib.types.ints.positive;
        default = 10;
        description = "Polling interval in seconds (minimum 2s at runtime).";
      };

      format = lib.mkOption {
        type = lib.types.str;
        default = "{text}";
        description = "Format string where {text} is replaced with trimmed command stdout.";
      };

      icon = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Optional Nerd Font glyph rendered before the formatted text.";
      };

      onClick = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Optional shell command executed when the pill is clicked.";
      };
    };
  };

  customTileSubmodule = lib.types.submodule (
    { name, ... }:
    {
      options = {
        label = lib.mkOption {
          type = lib.types.str;
          default = name;
          description = "Primary title displayed on the custom Quick Settings tile.";
        };

        icon = lib.mkOption {
          type = lib.types.str;
          default = "󰒓";
          description = "Nerd Font glyph displayed on the custom Quick Settings tile.";
        };

        execStatus = lib.mkOption {
          type = lib.types.str;
          description = "Shell command polled for tile state (exit 0 = active; first stdout line = subtitle).";
        };

        execToggle = lib.mkOption {
          type = lib.types.str;
          description = "Shell command executed when the custom tile is tapped.";
        };

        intervalSec = lib.mkOption {
          type = lib.types.ints.positive;
          default = 15;
          description = "Polling interval in seconds for execStatus (minimum 2s at runtime).";
        };
      };
    }
  );

  customCommandSubmodule = lib.types.submodule (
    { name, ... }:
    {
      options = {
        label = lib.mkOption {
          type = lib.types.str;
          default = name;
          description = "Display label for the custom launcher prefix command.";
        };

        icon = lib.mkOption {
          type = lib.types.str;
          default = "󰘳";
          description = "Nerd Font glyph displayed for the custom launcher command.";
        };

        mode = lib.mkOption {
          type = lib.types.enum [
            "exec"
            "url"
            "copy"
          ];
          default = "exec";
          description = "Execution mode: exec (shell command with shell-quoted {query}), url (URL-encoded {query} via xdg-open), or copy (clipboard copy).";
        };

        command = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "Command or text template containing optional {query} placeholder.";
        };

        urlTemplate = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "URL template containing optional {query} placeholder (used when mode = \"url\").";
        };
      };
    }
  );

  snippetSubmodule = lib.types.submodule {
    options = {
      name = lib.mkOption {
        type = lib.types.str;
        description = "Display name of the launcher snippet.";
      };

      text = lib.mkOption {
        type = lib.types.str;
        description = "Snippet text copied to clipboard when selected.";
      };

      tags = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Optional search tags for fuzzy matching in /snip mode.";
      };
    };
  };
in
{
  options.programs.pale-flint = {
    bar = {
      position = lib.mkOption {
        type = lib.types.enum [
          "top"
          "bottom"
        ];
        default = "top";
        description = "Edge where the status bar is anchored.";
      };

      height = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.positive;
        default = null;
        description = "Optional explicit status bar height in logical pixels (null uses profile default).";
      };

      clockFormat = lib.mkOption {
        type = lib.types.str;
        default = "HH:mm";
        description = "Qt date/time format string for the status bar clock.";
      };

      privacyIndicator = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Show a subtle status bar privacy dot when microphone capture or screen recording is active.";
      };

      hideClockOnHome = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Hide the top-bar clock on Tablet Fullscreen HomeScreen while the large Clock widget is visible.";
      };

      tabletAlwaysVisible = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Keep the unified 42px Architectural Mineral status bar visible during Tablet Fullscreen (auto-hidden while Game Mode or true fullscreen is active).";
      };

      tabletSlimHeight = lib.mkOption {
        type = lib.types.ints.positive;
        default = 28;
        description = "Legacy option retained for compatibility; Tablet status bar now uses unified 42px height across all modes.";
      };

      tabletHorizontalMargin = lib.mkOption {
        type = lib.types.ints.unsigned;
        default = 20;
        description = "Legacy option retained for compatibility; Tablet status bar now uses unified 10px horizontal margins across all modes.";
      };

      tabletReserveSpace = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Reserve top exclusive zone for the always-visible Tablet Fullscreen status bar when not on Home.";
      };

      hotCorners = {
        topLeft = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultHotCorners.topLeft;
          description = "Action binding triggered by the top-left hot corner on pointer profiles (e.g. \"launcher\", \"none\", \"panel toggle recents\", or \"exec:<cmd>\").";
        };

        topRight = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultHotCorners.topRight;
          description = "Action binding triggered by the top-right hot corner on pointer profiles.";
        };

        bottomLeft = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultHotCorners.bottomLeft;
          description = "Action binding triggered by the bottom-left hot corner on pointer profiles.";
        };

        bottomRight = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultHotCorners.bottomRight;
          description = "Action binding triggered by the bottom-right hot corner on pointer profiles.";
        };

        delayMs = lib.mkOption {
          type = lib.types.ints.unsigned;
          default = 150;
          description = "Dwell delay in milliseconds before triggering a hot corner.";
        };
      };

      modules = {
        left = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "launcher"
            "workspaces"
            "windowTitle"
          ];
          description = "Ordered list of modules shown in the left section of the status bar.";
        };

        center = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ "clock" ];
          description = "Ordered list of modules shown in the center section of the status bar.";
        };

        right = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "mpris"
            "recording"
            "tailscale"
            "tray"
            "privacy"
            "notifications"
            "systemCluster"
            "power"
          ];
          description = "Ordered list of modules shown in the right section of the status bar.";
        };
      };

      customModules = lib.mkOption {
        type = lib.types.attrsOf customBarModuleSubmodule;
        default = { };
        description = "Custom shell-command status bar pills referenced in bar.modules as custom:<name>.";
      };

      sysmon = {
        intervalMs = lib.mkOption {
          type = lib.types.ints.positive;
          default = 3000;
          description = "Polling interval in milliseconds for the native sysmon status bar module (paused when unused).";
        };

        showCpu = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Display CPU usage percentage in the sysmon status bar module.";
        };

        showMemory = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Display memory usage percentage in the sysmon status bar module.";
        };

        showTemp = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Display thermal sensor temperature in Celsius in the sysmon status bar module.";
        };

        thermalZone = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional thermal zone name (e.g. thermal_zone0) or sysfs temp file path (null auto-detects).";
        };
      };
    };

    quickSettings = {
      layout = lib.mkOption {
        type = lib.types.enum [
          "auto"
          "ipados"
          "material"
        ];
        default = "auto";
        description = "Control Center / Quick Settings layout mode (auto uses ipados on tablet and material on desktop/laptop).";
      };

      tiles = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Ordered list of Quick Settings tile IDs (built-ins and custom:<name>). Empty uses built-in default order.";
      };

      customTiles = lib.mkOption {
        type = lib.types.attrsOf customTileSubmodule;
        default = { };
        description = "Custom toggle tiles referenced in quickSettings.tiles as custom:<name>.";
      };
    };

    launcher = {
      customCommands = lib.mkOption {
        type = lib.types.attrsOf customCommandSubmodule;
        default = { };
        description = "Custom launcher prefix commands invoked as /<prefix> <query>.";
      };

      snippets = lib.mkOption {
        type = lib.types.listOf snippetSubmodule;
        default = [ ];
        description = "Launcher snippets searchable via /snip or inline launcher search and copied to clipboard.";
      };
    };

    dock = {
      enabled = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether to enable the application dock.";
      };

      pinned = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Ordered list of pinned desktop entry IDs shown on the dock (empty auto-seeds from installed XDG applications).";
      };

      autoHide = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether to auto-hide the dock when windows occupy its area.";
      };

      smartAutoHide = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Dodge-windows auto-hide: keep the dock visible when the workspace is clear and hide it only when a window covers the dock band.";
      };

      hideMissingPinned = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Hide configured pinned app IDs that are not installed on the current host and not running.";
      };

      peekTimeoutSec = lib.mkOption {
        type = lib.types.ints.positive;
        default = 5;
        description = "Timeout in seconds before an overlay Dock Peek auto-dismisses.";
      };

      reserveSpace = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether the dock reserves an exclusive Wayland layer-shell zone.";
      };

      showRecentsDivider = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Separate pinned dock apps from recent and running apps with a vertical divider on tablet.";
      };

      maxRecentApps = lib.mkOption {
        type = lib.types.ints.positive;
        default = 3;
        description = "Maximum target size of the recent section on tablet dock (non-running MRU apps fill remaining slots; live running windows are never hidden).";
      };

      showAppLibraryButton = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Show a trailing App Library / Spotlight button in the tablet fullscreen dock.";
      };
    };

    tablet = {
      displayMode = lib.mkOption {
        type = lib.types.enum [
          "fullscreen"
          "windowed"
        ];
        default = "fullscreen";
        description = "Tablet display mode: Android-like fullscreen (no workspace switcher, HomeScreen, auto-maximized apps) or workstation windowed mode (workspace switcher, persistent bottom dock).";
      };

      defaultWindowMode = lib.mkOption {
        type = lib.types.enum [
          "maximized"
          "split"
          "freeform"
        ];
        default = "maximized";
        description = "Default windowing policy for normal application windows on the tablet profile.";
      };

      legacyFreeformHeader = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Show the legacy wide floating FreeformHeader toolbar instead of relying solely on the compact top-center multitasking menu.";
      };

      floatingClassPatterns = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "polkit"
          "xdg-desktop-portal"
          "nm-connection-editor"
          "pinentry"
          "pavucontrol"
          "blueman"
          "picture-in-picture"
          "pip"
        ];
        description = "Window class patterns that remain floating dialogs/portals/PiP even when tablet.defaultWindowMode is maximized.";
      };

      navBarMode = lib.mkOption {
        type = lib.types.enum [
          "gesture"
          "gestures"
          "buttons"
        ];
        default = "gesture";
        description = "Tablet navigation bar mode: gesture edge swipes or 52px exclusive 3-button navigation bar.";
      };

      autoRotate = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable automatic screen rotation from IIO accelerometer sensors on tablet.";
      };

      homeScreenEnabled = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable the persistent tablet Home Screen.";
      };

      muteHiddenApps = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Mute PipeWire audio streams belonging to hidden or non-visible applications on the tablet profile.";
      };

      homeWidgets = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "clock"
          "calendar"
          "mpris"
        ];
        description = "Ordered list of widgets rendered on the tablet Home Screen.";
      };

      homeGrid = {
        columnsLandscape = lib.mkOption {
          type = lib.types.ints.positive;
          default = 6;
          description = "Number of app icon columns on the tablet Home Screen in landscape orientation.";
        };

        columnsPortrait = lib.mkOption {
          type = lib.types.ints.positive;
          default = 4;
          description = "Number of app icon columns on the tablet Home Screen in portrait orientation.";
        };
      };

      android = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Enable Waydroid Android app, notification, and service integration.";
        };

        provider = lib.mkOption {
          type = lib.types.enum [ "waydroid" ];
          default = "waydroid";
          description = "Android container provider (Waydroid is the only supported provider).";
        };

        multiWindows = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Allow multiple Android app windows side by side through Waydroid multi-window mode.";
        };

        displayPreset = lib.mkOption {
          type = lib.types.enum [
            "native"
            "balanced"
            "performance"
          ];
          default = "native";
          description = "Waydroid display preset (\"native\" matches the panel, \"balanced\" lowers resolution, \"performance\" uses the lowest resolution for maximum throughput).";
        };

        displayWidth = lib.mkOption {
          type = lib.types.nullOr lib.types.ints.positive;
          default = null;
          description = "Explicit Waydroid display width in pixels (null derives the width from displayPreset).";
        };

        displayHeight = lib.mkOption {
          type = lib.types.nullOr lib.types.ints.positive;
          default = null;
          description = "Explicit Waydroid display height in pixels (null derives the height from displayPreset).";
        };

        autoStartOnLaunch = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Automatically start the Waydroid session and container when an Android app is launched.";
        };

        desktopDir = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional custom directory containing Waydroid-exported .desktop files.";
        };

        unitName = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional systemd unit override (null selects waydroid-container.service).";
        };

        showAndroidBadge = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Show a subtle Android badge on Android app icons in the launcher and home screen.";
        };

        notificationAppPatterns = lib.mkOption {
          type = lib.types.nullOr (lib.types.listOf lib.types.str);
          default = null;
          description = "Optional notification app name patterns treated as Android notifications (null uses the Waydroid defaults).";
        };
      };

      quickSwitch = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable horizontal left/right swipe on the bottom gesture pill for MRU quick app switching.";
        };

        swipeThresholdPx = lib.mkOption {
          type = lib.types.ints.positive;
          default = 48;
          description = "Minimum horizontal swipe distance in logical pixels on the gesture pill to trigger MRU switching.";
        };
      };

      gameMode = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable Game / Accidental-Touch Guard Mode on tablet.";
        };

        autoAppPatterns = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "arcaea"
            "genshin"
            "starrail"
            "honkers"
            "steam_app_"
            "gamescope"
          ];
          description = "Case-insensitive appId/class/title patterns that automatically activate Game Mode.";
        };

        autoOnFullscreen = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Automatically enable Game Mode when any app enters fullscreen on tablet.";
        };

        desktopAutoEnable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Allow Game Mode auto-activation on desktop/laptop profiles (default false: tablet-only).";
        };

        requireDoubleSwipe = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Require a second matching edge swipe within doubleSwipeWindowMs to open dock, shades, or home while Game Mode is active.";
        };

        blockFullscreenGestures = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Hard-block fullscreen multi-finger gestures (3-finger horizontal and 3-finger down swipes) with no double-swipe bypass while Game Mode is active.";
        };

        suppressTouchGestures = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Hide all touch edge/gesture overlay surfaces and hard-block edge gestures without arming double-swipe while Game Mode is active so games receive 100% of touch input.";
        };

        doubleSwipeWindowMs = lib.mkOption {
          type = lib.types.ints.positive;
          default = 2500;
          description = "Time window in milliseconds for confirming an edge gesture in Game Mode.";
        };

        suppressToasts = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Suppress non-critical notification toasts while Game Mode is active.";
        };
      };

      split = {
        defaultRatio = lib.mkOption {
          type = lib.types.float;
          default = 0.5;
          description = "Default primary pane split ratio when entering 2-split mode.";
        };

        presets = lib.mkOption {
          type = lib.types.listOf lib.types.float;
          default = [
            0.33
            0.5
            0.67
          ];
          description = "Ordered list of 2-split ratio presets cycled from the MultitaskMenu, SplitDivider, and IPC.";
        };
      };

      freeform = {
        snapMargin = lib.mkOption {
          type = lib.types.ints.unsigned;
          default = 16;
          description = "Outer margin in logical pixels used when snapping floating windows to screen corners.";
        };

        stashEdge = lib.mkOption {
          type = lib.types.enum [
            "left"
            "right"
          ];
          default = "right";
          description = "Screen edge where the FreeformStashTab pill appears when floating windows are stashed.";
        };
      };

      osk = {
        backend = lib.mkOption {
          type = lib.types.enum [
            "auto"
            "futaba"
            "builtin"
            "wvkbd"
            "squeekboard"
          ];
          default = "auto";
          description = "On-screen keyboard backend: \"auto\" uses futaba when loaded and falls back to the built-in QML TouchKeyboard for shell inputs; or explicitly select \"futaba\", \"builtin\", \"wvkbd\", or \"squeekboard\".";
        };

        futabaPackage = lib.mkOption {
          type = lib.types.nullOr lib.types.package;
          default = null;
          description = "Optional futaba Hyprland plugin package (e.g. inputs.futaba.packages.\${system}.default). When set, pale-flint emits plugin loading and Architectural Mineral defaults (blur = false, opacity = 1.0, corner_style = \"chamfer\", show_on_lock = false, edge_margin = 36) in both hyprland.conf and hyprland.lua.";
        };

        autoShow = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Automatically show/hide the on-screen keyboard on text input focus changes.";
        };

        hideOnPhysicalKeyboard = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Suppress automatic OSK popups when a physical keyboard is attached.";
        };

        hideDelayMs = lib.mkOption {
          type = lib.types.ints.unsigned;
          default = 250;
          description = "Debounce delay in milliseconds before hiding the OSK after text focus is lost.";
        };
      };

      slideOver = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable iPadOS-style Slide Over floating side drawer on tablet.";
        };

        edge = lib.mkOption {
          type = lib.types.enum [
            "left"
            "right"
          ];
          default = "right";
          description = "Default screen edge for the Slide Over drawer.";
        };

        widthRatio = lib.mkOption {
          type = lib.types.float;
          default = 0.28;
          description = "Slide Over drawer width as a fraction of the viewport width.";
        };

        minWidth = lib.mkOption {
          type = lib.types.ints.positive;
          default = 340;
          description = "Minimum Slide Over drawer width in logical pixels.";
        };

        maxWidth = lib.mkOption {
          type = lib.types.ints.positive;
          default = 440;
          description = "Maximum Slide Over drawer width in logical pixels.";
        };

        margin = lib.mkOption {
          type = lib.types.ints.unsigned;
          default = 16;
          description = "Outer inset margin in logical pixels around the Slide Over drawer.";
        };
      };

      display = {
        refreshControl = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable display refresh rate control in Quick Settings, Control Center, and Settings.";
        };

        refreshPresets = lib.mkOption {
          type = lib.types.listOf lib.types.ints.positive;
          default = [
            60
            90
            120
            144
          ];
          description = "Preferred refresh rate presets (Hz) shown when supported by the active monitor.";
        };

        refreshRate = lib.mkOption {
          type = lib.types.nullOr lib.types.ints.positive;
          default = null;
          description = "Optional preferred display refresh rate in Hz persisted/applied on startup and Hyprland reload (null keeps compositor default).";
        };

        battery60Hz = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Automatically switch the display refresh rate to 60 Hz while on battery power and restore the preferred rate on AC.";
        };
      };

      power = {
        powerProfile = lib.mkOption {
          type = lib.types.nullOr (
            lib.types.enum [
              "saver"
              "balanced"
              "performance"
            ]
          );
          default = null;
          description = "Optional power profile persisted/restored on startup (null leaves power-profiles-daemon default unchanged).";
        };

        chargeLimitEnable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable battery charge limit control when supported by hardware sysfs.";
        };

        chargeLimitActive = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Persist and auto-restore battery charge limit protection across reboots.";
        };

        chargeLimitPercent = lib.mkOption {
          type = lib.types.ints.between 50 100;
          default = 80;
          description = "Target battery charge limit percentage when charge protection is enabled.";
        };

        sysfsPath = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional explicit sysfs path for battery charge limit control (null auto-detects).";
        };
      };

      snapPreview = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Show a click-through snap/split/slideover landing preview overlay when snapping windows.";
        };

        durationMs = lib.mkOption {
          type = lib.types.ints.positive;
          default = 420;
          description = "Auto-fade duration in milliseconds for the snap landing preview overlay.";
        };
      };

      gestures = {
        swipe3Up = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.swipe3Up;
          description = "Action binding for 3-finger swipe up (\"none\", IPC command, or \"exec:<cmd>\").";
        };

        swipe3Down = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.swipe3Down;
          description = "Action binding for 3-finger swipe down.";
        };

        swipe3Left = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.swipe3Left;
          description = "Action binding for 3-finger swipe left.";
        };

        swipe3Right = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.swipe3Right;
          description = "Action binding for 3-finger swipe right.";
        };

        swipe4Up = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.swipe4Up;
          description = "Action binding for 4-finger swipe up.";
        };

        swipe4Down = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.swipe4Down;
          description = "Action binding for 4-finger swipe down.";
        };

        edgeLeft = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.edgeLeft;
          description = "Action binding for left edge swipe (from left to right).";
        };

        edgeRight = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.edgeRight;
          description = "Action binding for right edge swipe (from right to left).";
        };

        edgeTop = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.edgeTop;
          description = "Action binding for top edge swipe (from top to bottom).";
        };

        edgeBottom = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.edgeBottom;
          description = "Action binding for bottom edge swipe (from bottom to top).";
        };

        bottomLeftCorner = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.bottomLeftCorner;
          description = "Action binding for bottom-left corner gesture.";
        };

        bottomRightCorner = lib.mkOption {
          type = lib.types.str;
          default = gesturesData.defaultTabletGestures.bottomRightCorner;
          description = "Action binding for bottom-right corner gesture.";
        };
      };
    };

    display = {
      extraDim = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Enable the click-through Extra Dim screen overlay by default.";
        };

        intensity = lib.mkOption {
          type = lib.types.numbers.between 0.10 0.75;
          default = 0.35;
          description = "Extra Dim overlay dimming intensity (strictly capped at 0.10..0.75).";
        };
      };
    };

    audio = {
      overdrive = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Allow master audio output volume above 100% (up to 150%).";
      };
    };

    notifications = {
      wakeScreenOnLock = lib.mkOption {
        type = lib.types.nullOr lib.types.bool;
        default = null;
        description = "Briefly wake the lock screen (Stage-1 cover peek) on new notifications while locked with DPMS off (null defaults to true on tablet, false on desktop/laptop).";
      };

      peekDurationSec = lib.mkOption {
        type = lib.types.ints.between 2 30;
        default = 6;
        description = "Seconds to keep the display lit during a lock-screen notification peek.";
      };

      chimeEnabled = lib.mkOption {
        type = lib.types.nullOr lib.types.bool;
        default = null;
        description = "Play a notification chime via pale-flint-notify-chime when non-low notifications arrive (null defaults to true on tablet, false on desktop/laptop).";
      };

      chimeSoundPath = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Optional custom sound file path for notification chimes (empty uses bundled notify-chime.wav).";
      };
    };

    idle = {
      lockAfterSec = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.positive;
        default = 600;
        description = "Seconds of inactivity before engaging the lock screen (null disables automatic locking).";
      };

      screenOffAfterSec = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.positive;
        default = 660;
        description = "Seconds of inactivity before turning off displays via DPMS (null disables).";
      };

      lockScreenOffAfterSec = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.unsigned;
        default = null;
        example = 30;
        description = "Seconds of inactivity on the lock screen before turning off displays via DPMS (null uses profile default: 30 on tablet, 0 otherwise; 0 disables).";
      };

      suspendAfterSec = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.positive;
        default = null;
        description = "Seconds of inactivity before suspending the system (null disables automatic suspend).";
      };

      respectInhibitors = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Respect Wayland idle inhibitors (e.g. fullscreen video playback).";
      };

      suspendOnAc = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Allow automatic idle suspend while charging / on AC power.";
      };

      lidStatePath = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional path to a stateful lid cover file (\"closed\" suppresses lock-screen notification wake). When null, falls back to /proc/acpi/button/lid/*/state.";
      };
    };

    lockScreen = {
      pamService = lib.mkOption {
        type = lib.types.str;
        default = "pale-flint";
        description = "PAM service name used for lock screen authentication (registered by services.pale-flint; override to \"login\" for custom login-pin stacks).";
      };

      avatarPath = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional path to a user avatar image displayed on the lock screen (null falls back to ~/.face and AccountsService).";
      };

      blurredDesktop = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Use a static blurred desktop snapshot behind a dark scrim on PC lock screens (always disabled on tablet/Turnip GPU).";
      };

      keypadMode = lib.mkOption {
        type = lib.types.enum [
          "auto"
          "pin-pad"
          "pin"
          "input"
          "password"
        ];
        default = "auto";
        description = "Authentication input mode on the lock screen (auto defaults to password unless lockScreen.enablePinPad is true on tablet).";
      };

      enablePinPad = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Allow keypadMode = \"auto\" on tablet to present the numeric PIN pad instead of password input.";
      };

      maxPinLength = lib.mkOption {
        type = lib.types.ints.between 0 32;
        default = 6;
        description = "Maximum PIN length when numeric PIN pad mode is active (0 disables the length cap).";
      };

      autoSubmitPin = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Automatically submit PIN input when maxPinLength digits are entered (false requires pressing the confirm key to avoid accidental pam_faillock lockouts).";
      };

      twoStage = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Use a 2-stage iPadOS lock screen on tablet (cover stage with clock/media/notifications transitioning to auth stage on swipe-up, tap, or keypress).";
      };

      user = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Optional explicit username for PAM authentication (empty uses current user).";
      };

      showMedia = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Show compact MPRIS media playback controls on the lock screen when a media player is active.";
      };

      showNotifications = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Show a compact notification summary stack on the lock screen when notifications are present.";
      };

      hideNotificationContent = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Mask notification summary and body text on the lock screen for privacy, showing only app names and count.";
      };

      isolatedProcess = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Run LockScreen in an isolated pale-flint-lock Quickshell process so a shell restart cannot drop an active ext-session-lock-v1 lock.";
      };
    };

    nightlight = {
      enabled = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether nightlight color temperature adjustment is enabled by default.";
      };

      force = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Always apply nightTemp continuously regardless of time of day (ignores daytime/nighttime schedule).";
      };

      dayTemp = lib.mkOption {
        type = lib.types.ints.positive;
        default = 6500;
        description = "Daytime color temperature in Kelvin.";
      };

      nightTemp = lib.mkOption {
        type = lib.types.ints.positive;
        default = 4500;
        description = "Nighttime color temperature in Kelvin.";
      };

      nightStart = lib.mkOption {
        type = lib.types.str;
        default = "18:00";
        description = "Local time (HH:MM) when scheduled nighttime color temperature begins (ignored when force = true).";
      };

      nightEnd = lib.mkOption {
        type = lib.types.str;
        default = "06:00";
        description = "Local time (HH:MM) when scheduled daytime color temperature resumes (ignored when force = true).";
      };

      disableOnHdr = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Skip applying nightlight when an HDR monitor is active.";
      };

      backend = lib.mkOption {
        type = lib.types.enum [
          "auto"
          "hyprsunset"
          "wlsunset"
        ];
        default = "auto";
        description = "Nightlight backend binary preference.";
      };
    };

    location = {
      address = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional location string used for sun schedule or weather lookups.";
      };
    };

    integrations = {
      inhibitors = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Monitor systemd-logind shutdown inhibitors (ListInhibitors / systemd-inhibit --list) when attosJobs is disabled.";
        };
      };

      attosJobs = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Enable attos-jobs background job and shutdown-hold monitoring.";
        };

        statusFile = lib.mkOption {
          type = lib.types.str;
          default = "/run/attos-jobs/status.json";
          description = "Path to the attos-jobs runtime JSON status file.";
        };

        bin = lib.mkOption {
          type = lib.types.str;
          default = "attos-jobs";
          description = "Executable name or path for invoking attos-jobs actions.";
        };

        loginGraceSec = lib.mkOption {
          type = lib.types.ints.unsigned;
          default = 20;
          description = "Grace period in seconds after login during which shutdown-hold auto-open is latched.";
        };

        pollIntervalMs = lib.mkOption {
          type = lib.types.ints.positive;
          default = 2500;
          description = "Polling interval in milliseconds for reading attos-jobs status.json.";
        };
      };

      tailscale = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Enable the Tailscale status indicator and exit-node popup.";
        };

        pollIntervalSec = lib.mkOption {
          type = lib.types.ints.positive;
          default = 10;
          description = "Polling interval in seconds for Tailscale status updates.";
        };
      };

      systemdUnits = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable the /svc launcher mode for viewing and controlling systemd units.";
        };
      };

      caldav = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Enable CalDAV calendar event fetching (automatically enabled when accounts are configured).";
        };

        pollIntervalSec = lib.mkOption {
          type = lib.types.ints.positive;
          default = 300;
          description = "Polling interval in seconds for refreshing CalDAV events.";
        };

        accounts = lib.mkOption {
          type = lib.types.attrsOf caldavAccountSubmodule;
          default = { };
          description = "CalDAV calendar accounts. Passwords are read at runtime from passwordFile and never copied into the Nix store.";
        };
      };

      screenRecorder = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Enable the screen recorder integration (gpu-screen-recorder).";
        };

        source = lib.mkOption {
          type = lib.types.str;
          default = "focused";
          description = "Capture source passed to pale-flint-recorder-run (e.g. focused, portal, or output name).";
        };

        codec = lib.mkOption {
          type = lib.types.str;
          default = "hevc";
          description = "Video codec passed to gpu-screen-recorder.";
        };

        directory = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "Output directory for recordings (empty uses ~/Videos/Recordings).";
        };
      };

      screenshot = {
        directory = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "Output directory for screenshots (empty uses ~/Pictures/Screenshots).";
        };

        annotator = lib.mkOption {
          type = lib.types.str;
          default = "auto";
          description = "Annotation tool used for screenshot annotate mode (auto, satty, swappy, or none).";
        };

        previewToast = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Show a floating screenshot preview toast with quick actions after capture.";
        };

        previewAutoHideMs = lib.mkOption {
          type = lib.types.ints.positive;
          default = 6000;
          description = "Auto-hide duration in milliseconds for the screenshot preview toast.";
        };
      };

      quickNote = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable the floating Quick Note markdown scratchpad panel.";
        };

        filePath = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional path to the Quick Note markdown file (null uses XDG_DATA_HOME/pale-flint/quick-notes.md).";
        };

        autoSaveMs = lib.mkOption {
          type = lib.types.ints.positive;
          default = 800;
          description = "Debounce delay in milliseconds before auto-saving Quick Note edits.";
        };
      };
    };

    files = {
      opencloud = {
        serverUrl = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Default OpenCloud server URL pre-filled in the Connect OpenCloud dialog (e.g. \"https://cloud.attodao.cc\").";
        };

        syncMode = lib.mkOption {
          type = lib.types.enum [
            "virtual"
            "selective"
          ];
          default = "virtual";
          description = "OpenCloud sync mode: \"virtual\" (on-demand browsing + offline pins) or \"selective\" (continuous two-way folder sync).";
        };

        cacheLimitMiB = lib.mkOption {
          type = lib.types.ints.positive;
          default = 8192;
          description = "Maximum on-demand preview cache size in MiB for unpinned OpenCloud items.";
        };
      };

      sync = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = config.programs.pale-flint.systemd.enable;
          defaultText = lib.literalExpression "config.programs.pale-flint.systemd.enable";
          description = "Whether to enable the always-on pale-flint-files-sync systemd user service.";
        };

        intervalSec = lib.mkOption {
          type = lib.types.ints.positive;
          default = 30;
          description = "Background OpenCloud sync polling interval in seconds.";
        };
      };
    };

    extraSettings = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      description = "Arbitrary extra settings deep-merged into the generated ~/.config/pale-flint/config.json.";
    };

    hyprland = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Generate Hyprland configuration fragment(s) under ~/.config/pale-flint/ (hyprland.conf and/or hyprland.lua depending on `format`) with pale-flint-ctl keybinds, optional hyprgrass tablet gestures, and floating window rules.";
      };

      format = lib.mkOption {
        type = lib.types.enum [
          "conf"
          "lua"
          "both"
        ];
        default = "both";
        description = "Hyprland configuration fragment format(s) to generate under ~/.config/pale-flint/: \"conf\" (classic Hyprlang hyprland.conf, Hyprland < 0.57), \"lua\" (hyprland.lua, Hyprland 0.55+ / 0.57+ Lua-only), or \"both\".";
      };

      autoWire = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "When true and wayland.windowManager.hyprland.enable is true, append `source = ~/.config/pale-flint/hyprland.conf` to wayland.windowManager.hyprland.extraConfig. Requires format to be \"conf\" or \"both\".";
      };

      enableTabletGestures = lib.mkOption {
        type = lib.types.nullOr lib.types.bool;
        default = null;
        description = "Emit hyprgrass tablet edge/swipe gesture bindings in generated Hyprland config (null defaults to true when profile == \"tablet\").";
      };

      enableDefaultMaximizedRule = lib.mkOption {
        type = lib.types.nullOr lib.types.bool;
        default = null;
        description = "Metadata flag indicating default-maximized tablet policy in generated Hyprland config (null defaults to true when profile == \"tablet\" and tablet.defaultWindowMode == \"maximized\").";
      };
    };
  };
}
