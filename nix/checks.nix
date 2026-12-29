# SPDX-License-Identifier: GPL-3.0-or-later
{
  self,
  nixpkgs,
  system,
}:

let
  pkgs = nixpkgs.legacyPackages.${system};
  lib = nixpkgs.lib;

  hmStubModule =
    { lib, ... }:
    {
      options = {
        home.packages = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [ ];
        };
        xdg.configFile = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                source = lib.mkOption {
                  type = lib.types.nullOr lib.types.path;
                  default = null;
                };
                text = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                };
              };
            }
          );
          default = { };
        };
        systemd.user.services = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = { };
        };
      };
    };

  evalHm =
    targetSystem: userModule:
    let
      targetPkgs = nixpkgs.legacyPackages.${targetSystem};
    in
    lib.evalModules {
      specialArgs = {
        pkgs = targetPkgs;
      };
      modules = [
        hmStubModule
        self.homeManagerModules.default
        userModule
      ];
    };

  evalNixos =
    targetSystem: hostModule:
    nixpkgs.lib.nixosSystem {
      system = targetSystem;
      modules = [
        self.nixosModules.default
        self.nixosModules.greeter
        {
          system.stateVersion = "25.05";
          boot.loader.grub.enable = false;
          fileSystems."/" = {
            device = "/dev/null";
            fsType = "ext4";
          };
          networking.hostName = "pale-flint-test";
        }
        hostModule
      ];
    };

  tabletHm = evalHm system {
    programs.pale-flint = {
      enable = true;
      profile = "tablet";
      shell = {
        launchAppsAsSystemdServices = "auto";
      };
      convergence = {
        autoSwitch = true;
        keepTabletGestures = true;
      };
      theme = {
        palette = "monochrome-indigo";
        mode = "dark";
        style = "soft-glass";
        blur = false;
        syncFutaba = true;
        reducedMotion = true;
        fonts = {
          sans = "Noto Sans CJK JP";
          mono = "JetBrainsMono Nerd Font";
        };
        fontScale = 1.1;
        radiusStyle = "pill";
        density = "spacious";
        surfaceOpacity = 0.88;
        colorOverrides = {
          accent = "#211E55";
        };
        customPalettes.custom-night = {
          accent = "#211E55";
          canvas = "#0e0e10";
        };
      };
      wallpaper = {
        mode = "builtin";
        path = "/home/alice/Pictures/wall.png";
      };
      tablet = {
        defaultWindowMode = "maximized";
        navBarMode = "buttons";
        autoRotate = true;
        homeGrid = {
          columnsLandscape = 6;
          columnsPortrait = 4;
        };
        android = {
          enable = true;
          provider = "waydroid";
          multiWindows = true;
          displayPreset = "balanced";
          displayWidth = 1280;
          displayHeight = 800;
          autoStartOnLaunch = true;
          unitName = "waydroid-container.service";
          showAndroidBadge = true;
        };
        quickSwitch = {
          enable = true;
          swipeThresholdPx = 48;
        };
        gameMode = {
          enable = true;
          autoOnFullscreen = false;
          requireDoubleSwipe = true;
          doubleSwipeWindowMs = 2500;
          suppressToasts = true;
        };
        split = {
          defaultRatio = 0.5;
          presets = [
            0.33
            0.5
            0.67
          ];
        };
        freeform = {
          snapMargin = 16;
          stashEdge = "right";
        };
        osk = {
          autoShow = true;
          hideOnPhysicalKeyboard = true;
          hideDelayMs = 250;
        };
        slideOver = {
          enable = true;
          edge = "right";
          widthRatio = 0.28;
          minWidth = 340;
          maxWidth = 440;
          margin = 16;
        };
        display = {
          refreshControl = true;
          refreshPresets = [
            60
            90
            120
            144
          ];
        };
        power = {
          chargeLimitEnable = true;
          chargeLimitPercent = 80;
          sysfsPath = null;
        };
        snapPreview = {
          enable = true;
          durationMs = 420;
        };
        gestures = {
          swipe3Up = "panel toggle recents";
          swipe4Up = "exec:footclient";
          edgeLeft = "notifications";
          edgeBottom = "dock";
          bottomLeftCorner = "none";
          bottomRightCorner = "note";
        };
      };
      display = {
        extraDim = {
          enable = true;
          intensity = 0.4;
        };
      };
      audio = {
        overdrive = true;
      };
      bar = {
        privacyIndicator = true;
        hideClockOnHome = true;
        customModules.batteryTemp = {
          exec = "echo 34C";
          intervalSec = 15;
          format = "{text}";
          icon = "󰔏";
        };
      };
      quickSettings = {
        tiles = [
          "wifi"
          "bluetooth"
          "nightlight"
          "custom:vpn"
        ];
        customTiles.vpn = {
          label = "WireGuard";
          icon = "󰖂";
          execStatus = "true";
          execToggle = "true";
          intervalSec = 20;
        };
      };
      dock = {
        hideMissingPinned = false;
      };
      integrations = {
        screenshot = {
          previewToast = true;
          previewAutoHideMs = 6000;
        };
        quickNote = {
          enable = true;
          filePath = null;
          autoSaveMs = 800;
        };
      };
      lockScreen = {
        pamService = "login";
        keypadMode = "pin-pad";
      };
      hyprland = {
        enable = true;
      };
    };
  };

  tabletGestureHm = evalHm system {
    programs.pale-flint = {
      enable = true;
      profile = "tablet";
      tablet = {
        navBarMode = "gesture";
        gestures = {
          edgeLeft = "notifications";
          edgeRight = "quick-settings";
          edgeTop = "bar peek";
          edgeBottom = "home";
          bottomLeftCorner = "launcher";
          bottomRightCorner = "note";
          swipe3Up = "panel toggle recents";
        };
      };
      hyprland.enable = true;
    };
  };

  tabletGesturesPluralHm = evalHm system {
    programs.pale-flint = {
      enable = true;
      profile = "tablet";
      tablet = {
        navBarMode = "gestures";
        gestures = {
          edgeBottom = "home";
          bottomLeftCorner = "launcher";
          bottomRightCorner = "note";
        };
      };
      hyprland.enable = true;
    };
  };

  tabletNixos = evalNixos system {
    services.pale-flint = {
      enable = true;
      session.enable = true;
      sensors.enable = true;
    };
    services.pale-flint-greeter = {
      enable = true;
      profile = "tablet";
      defaultUser = "alice";
      defaultSession = "Hyprland (pale-flint)";
      theme = {
        palette = "monochrome-indigo";
        mode = "dark";
        colorOverrides.accent = "#211E55";
      };
    };
  };

  desktopHm = evalHm system {
    programs.pale-flint = {
      enable = true;
      profile = "desktop";
      theme = {
        palette = "monochrome-indigo";
        mode = "dark";
        fonts = {
          sans = "Inter";
          mono = "Inconsolata Nerd Font Mono";
        };
        fontScale = 1.0;
        radiusStyle = "sharp";
        density = "compact";
        surfaceOpacity = 0.95;
        colorOverrides.accent = "#211E55";
      };
      bar = {
        hotCorners = {
          topLeft = "launcher";
          topRight = "panel toggle control-center";
          bottomLeft = "exec:footclient";
          bottomRight = "note toggle";
          delayMs = 120;
        };
        modules = {
          left = [
            "launcher"
            "workspaces"
            "windowTitle"
          ];
          center = [ "clock" ];
          right = [
            "sysmon"
            "clipboard"
            "brightness"
            "custom:cpu"
            "notifications"
            "systemCluster"
            "power"
          ];
        };
        sysmon = {
          intervalMs = 2000;
          showCpu = true;
          showMemory = true;
          showTemp = false;
          thermalZone = "thermal_zone0";
        };
        customModules.cpu = {
          exec = "echo 12%";
          intervalSec = 5;
          format = "CPU {text}";
          icon = "󰻠";
          onClick = "pale-flint-ctl panel toggle control-center";
        };
      };
      quickSettings = {
        tiles = [
          "wifi"
          "bluetooth"
          "custom:caffeine"
        ];
        customTiles.caffeine = {
          label = "Caffeine";
          icon = "󰅶";
          execStatus = "true";
          execToggle = "true";
        };
      };
      launcher = {
        customCommands = {
          web = {
            label = "NixOS Search";
            icon = "󰖟";
            mode = "url";
            urlTemplate = "https://search.nixos.org/packages?query={query}";
          };
          ssh = {
            label = "SSH Host";
            icon = "󰣀";
            mode = "exec";
            command = "footclient ssh {query}";
          };
        };
        snippets = [
          {
            name = "Work Email";
            text = "alice@example.org";
            tags = [ "mail" ];
          }
        ];
      };
      monitors = {
        "DP-1" = {
          bar = true;
          dock = true;
          compactBar = false;
          workspaceFilter = "all";
        };
        "HDMI-A-1" = {
          bar = true;
          dock = false;
          compactBar = true;
          workspaceFilter = "monitor";
        };
      };
      wallpaper.mode = "external";
      dock = {
        enabled = true;
        smartAutoHide = true;
        reserveSpace = false;
      };
      lockScreen = {
        avatarPath = "/home/alice/.face";
        blurredDesktop = true;
        showMedia = true;
        showNotifications = true;
        hideNotificationContent = false;
      };
      nightlight = {
        enabled = true;
        dayTemp = 6500;
        nightTemp = 4500;
        disableOnHdr = true;
      };
      integrations = {
        attosJobs = {
          enable = true;
          statusFile = "/run/attos-jobs/status.json";
          bin = "attos-jobs";
          loginGraceSec = 20;
        };
        tailscale.enable = true;
        systemdUnits.enable = true;
        caldav.accounts.personal = {
          name = "Personal";
          color = "#211E55";
          serverUrl = "https://cal.example.test/alice/";
          username = "alice";
          calendars = [ "main" ];
          passwordFile = "/run/secrets/radicale-password";
        };
        screenRecorder = {
          enable = true;
          source = "DP-1";
          codec = "hevc";
          directory = "/home/alice/Videos/Recordings";
        };
        screenshot.directory = "/home/alice/Pictures/Screenshots";
      };
      hyprland.enable = true;
    };
  };

  desktopNixos = evalNixos system {
    services.pale-flint = {
      enable = true;
      session.enable = true;
      screenRecorder.enableGsr = true;
    };
    services.pale-flint-greeter = {
      enable = true;
      profile = "desktop";
      output = "DP-1";
      defaultUser = "alice";
      defaultSession = "Hyprland (pale-flint)";
      avatarPath = "/var/lib/AccountsService/icons/alice";
      idle = {
        screenOffAfterSec = 45;
        suspendAfterSec = 180;
      };
      cursor = {
        theme = "Adwaita";
        size = 24;
      };
    };
  };

  laptopHm = evalHm system {
    programs.pale-flint = {
      enable = true;
      profile = "laptop";
      theme = {
        palette = "monochrome-indigo";
        mode = "light";
        style = "flat-matte";
      };
      idle = {
        lockAfterSec = 300;
        screenOffAfterSec = 360;
        lockScreenOffAfterSec = 30;
        suspendAfterSec = 900;
      };
      tablet.display.battery60Hz = true;
      tablet.power.chargeLimitActive = true;
      location.address = "Seoul";
      extraSettings = {
        notifications.dnd = true;
      };
    };
  };

  laptopNixos = evalNixos system {
    services.pale-flint = {
      enable = true;
      session.enable = true;
      power.enableChargeLimitUdev = true;
      backlight.enableUdev = true;
    };
    services.pale-flint-greeter = {
      enable = true;
      profile = "laptop";
      defaultSession = "Hyprland (pale-flint)";
    };
  };

  noSuspendGreeterNixos = evalNixos system {
    services.pale-flint-greeter = {
      enable = true;
      profile = "tablet";
      output = "DSI-1";
      scale = 1.5;
      transform = 3;
      powerButtonSuspend = false;
      lidSwitch.enable = false;
    };
  };

  noSuspendOnAcGreeterNixos = evalNixos system {
    services.pale-flint-greeter = {
      enable = true;
      profile = "tablet";
      idle.suspendOnAc = false;
    };
  };

  pinGreeterNixos = evalNixos system {
    services.pale-flint-greeter = {
      enable = true;
      profile = "tablet";
      keypadMode = "auto";
      enablePinPad = true;
      maxPinLength = 6;
      autoSubmitPin = true;
    };
  };

  providedSessionsOf =
    nixosCfg:
    lib.concatLists (
      map (p: p.passthru.providedSessions or [ ]) nixosCfg.services.displayManager.sessionPackages
    );

  filesSyncHm = evalHm system {
    programs.pale-flint = {
      enable = true;
      profile = "tablet";
      files = {
        opencloud = {
          serverUrl = "https://cloud.attodao.cc";
          syncMode = "selective";
          cacheLimitMiB = 4096;
        };
        sync = {
          enable = true;
          intervalSec = 45;
        };
      };
    };
  };
in
{
  module-eval-tablet =
    assert tabletNixos.config.services.greetd.enable;
    assert tabletNixos.config.systemd.services.greetd.restartIfChanged == false;
    assert tabletNixos.config.hardware.sensor.iio.enable;
    assert tabletNixos.config.security.pam.services ? pale-flint;
    assert lib.elem "pale-flint" (providedSessionsOf tabletNixos.config);
    assert tabletHm.config.systemd.user.services ? pale-flint;
    assert tabletHm.config.systemd.user.services.pale-flint.Service ? ExecStartPre;
    assert !(tabletHm.config.systemd.user.services.pale-flint.Service ? KillMode);
    assert tabletHm.config.systemd.user.services.pale-flint.Unit.StartLimitIntervalSec == 30;
    assert tabletHm.config.systemd.user.services.pale-flint.Unit.StartLimitBurst == 5;
    assert tabletHm.config.systemd.user.services ? pale-flint-lock;
    assert lib.elem "graphical-session-pre.target"
      tabletHm.config.systemd.user.services.pale-flint-lock.Unit.Before;
    assert lib.elem "wayland-session-shutdown.target"
      tabletHm.config.systemd.user.services.pale-flint-lock.Unit.Before;
    assert lib.elem "wayland-session-shutdown.target"
      tabletHm.config.systemd.user.services.pale-flint-lock.Unit.Conflicts;
    assert !(tabletHm.config.systemd.user.services.pale-flint-lock.Install or { } ? WantedBy);
    assert
      !(lib.elem "graphical-session.target" (
        tabletHm.config.systemd.user.services.pale-flint-lock.Unit.After or [ ]
      ));
    assert
      !(lib.elem "graphical-session.target" (
        tabletHm.config.systemd.user.services.pale-flint-lock.Unit.PartOf or [ ]
      ));
    assert
      tabletHm.config.systemd.user.services.pale-flint-lock.Service.SuccessExitStatus == "0 1 SIGTERM";
    assert tabletHm.config.systemd.user.services.pale-flint-lock.Service.Restart == "no";
    assert tabletHm.config.systemd.user.services.pale-flint-lock.Service.TimeoutStopSec == 3;
    assert
      tabletNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_POWER_SUSPEND == "1";
    assert
      tabletNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_SUSPEND_ON_AC == "1";
    assert
      tabletNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE
      == "1";
    assert tabletNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_LID_SWITCH == "1";
    assert
      noSuspendGreeterNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_POWER_SUSPEND
      == "0";
    assert
      noSuspendGreeterNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_LID_SWITCH
      == "0";
    assert
      noSuspendOnAcGreeterNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_POWER_SUSPEND
      == "1";
    assert
      noSuspendOnAcGreeterNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_SUSPEND_ON_AC
      == "0";
    assert
      tabletNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_STATE
      == "/var/lib/pale-flint-greeter/ui-state.json";
    assert lib.any (r: lib.hasInfix "greeter greeter" r) tabletNixos.config.systemd.tmpfiles.rules;
    assert !(tabletNixos.config.systemd.services.greetd.serviceConfig or { } ? StateDirectory);
    assert
      !(lib.hasInfix "origin = \"down\""
        tabletGesturesPluralHm.config.xdg.configFile."pale-flint/hyprland.lua".text
      );
    pkgs.runCommand "pale-flint-module-eval-tablet"
      {
        nativeBuildInputs = [ pkgs.jq ];
        hyprLua = tabletHm.config.xdg.configFile."pale-flint/hyprland.lua".text;
        hyprGestureLua = tabletGestureHm.config.xdg.configFile."pale-flint/hyprland.lua".text;
        passAsFile = [
          "hyprLua"
          "hyprGestureLua"
        ];
      }
      ''
        set -euo pipefail
        cfg="${tabletHm.config.xdg.configFile."pale-flint/config.json".source}"
        greeterCfg="${tabletNixos.config.environment.etc."pale-flint/greeter.json".source}"
        noSuspendGreeterCfg="${
          noSuspendGreeterNixos.config.environment.etc."pale-flint/greeter.json".source
        }"
        noSuspendOnAcGreeterCfg="${
          noSuspendOnAcGreeterNixos.config.environment.etc."pale-flint/greeter.json".source
        }"
        pinGreeterCfg="${pinGreeterNixos.config.environment.etc."pale-flint/greeter.json".source}"
        paletteCfg="${tabletHm.config.xdg.configFile."pale-flint/palettes/custom-night.json".source}"

        jq -e '
          .profile == "tablet" and
          .convergence.autoSwitch == true and
          .convergence.tabletTargetMode == "windowed" and
          .convergence.keepTabletGestures == true and
          .tablet.displayMode == "fullscreen" and
          .tablet.defaultWindowMode == "maximized" and
          .tablet.legacyFreeformHeader == false and
          .tablet.navBarMode == "buttons" and
          .tablet.muteHiddenApps == true and
          .tablet.homeGrid.columnsLandscape == 6 and
          .tablet.homeGrid.columnsPortrait == 4 and
          .tablet.android.enable == true and
          .tablet.android.provider == "waydroid" and
          .tablet.android.multiWindows == true and
          .tablet.android.displayPreset == "balanced" and
          .tablet.android.displayWidth == 1280 and
          .tablet.android.displayHeight == 800 and
          .tablet.android.autoStartOnLaunch == true and
          .tablet.android.unitName == "waydroid-container.service" and
          .tablet.android.showAndroidBadge == true and
          (.tablet | has("droidloom") | not) and
          .tablet.quickSwitch.enable == true and
          .tablet.quickSwitch.swipeThresholdPx == 48 and
          .tablet.gameMode.enable == true and
          (.tablet.gameMode.autoAppPatterns | index("arcaea") != null) and
          .tablet.gameMode.requireDoubleSwipe == true and
          .tablet.gameMode.blockFullscreenGestures == true and
          .tablet.gameMode.suppressTouchGestures == true and
          .tablet.gameMode.doubleSwipeWindowMs == 2500 and
          .tablet.gameMode.suppressToasts == true and
          .tablet.split.defaultRatio == 0.5 and
          (.tablet.split.presets | length == 3) and
          .tablet.freeform.snapMargin == 16 and
          .tablet.freeform.stashEdge == "right" and
          .tablet.osk.autoShow == true and
          .tablet.osk.hideOnPhysicalKeyboard == true and
          .tablet.osk.hideDelayMs == 250 and
          .tablet.slideOver.enable == true and
          .tablet.slideOver.edge == "right" and
          .tablet.slideOver.widthRatio == 0.28 and
          .tablet.slideOver.minWidth == 340 and
          .tablet.slideOver.maxWidth == 440 and
          .tablet.slideOver.margin == 16 and
          .tablet.display.refreshControl == true and
          (.tablet.display.refreshPresets | length == 4) and
          .tablet.display.refreshRate == null and
          .tablet.display.battery60Hz == false and
          .tablet.power.powerProfile == null and
          .tablet.power.chargeLimitEnable == true and
          .tablet.power.chargeLimitActive == false and
          .tablet.power.chargeLimitPercent == 80 and
          .tablet.power.sysfsPath == "" and
          .tablet.snapPreview.enable == true and
          .tablet.snapPreview.durationMs == 420 and
          .display.extraDim.enable == true and
          .display.extraDim.intensity == 0.4 and
          .audio.overdrive == true and
          .bar.height == null and
          .bar.privacyIndicator == true and
          .bar.hideClockOnHome == true and
          .bar.tabletAlwaysVisible == false and
          .bar.tabletSlimHeight == 28 and
          .bar.tabletHorizontalMargin == 20 and
          .bar.tabletReserveSpace == true and
          .dock.peekTimeoutMs == 5000 and
          .dock.showRecentsDivider == true and
          .dock.maxRecentApps == 3 and
          .dock.showAppLibraryButton == true and
          .bar.customModules.batteryTemp.exec == "echo 34C" and
          .bar.customModules.batteryTemp.intervalSec == 15 and
          .quickSettings.layout == "auto" and
          (.quickSettings.tiles | length == 4) and
          .quickSettings.customTiles.vpn.label == "WireGuard" and
          .theme.fonts.mono == "JetBrainsMono Nerd Font" and
          .theme.fontScale == 1.1 and
          .theme.radiusStyle == "pill" and
          .theme.density == "spacious" and
          .theme.surfaceOpacity == 0.88 and
          .theme.badgeStyle == "alert" and
          .dock.hideMissingPinned == false and
          .theme.reducedMotion == true and
          .integrations.screenshot.previewToast == true and
          .integrations.screenshot.previewAutoHideMs == 6000 and
          .integrations.quickNote.enable == true and
          .integrations.quickNote.filePath == "" and
          .integrations.quickNote.autoSaveMs == 800 and
          .theme.colorOverrides.accent == "#211E55" and
          .theme.blur == false and
          .lockScreen.pamService == "login" and
          .lockScreen.keypadMode == "pin-pad" and
          .lockScreen.twoStage == true and
          .tablet.gestures.swipe3Up == "panel toggle recents" and
          .tablet.gestures.swipe4Up == "exec:footclient" and
          .tablet.gestures.edgeLeft == "notifications" and
          .tablet.gestures.edgeTop == "bar peek" and
          .tablet.gestures.edgeBottom == "dock" and
          .tablet.gestures.bottomRightCorner == "note" and
          .idle.lockScreenOffAfterSec == null and
          .idle.suspendOnAc == true and
          .idle.lidStatePath == null and
          .notifications.wakeScreenOnLock == true and
          .notifications.peekDurationSec == 6 and
          .notifications.chimeEnabled == true and
          .notifications.chimeSoundPath == "" and
          .shell.launchAppsAsSystemdServices == "auto"
        ' "$cfg" > /dev/null

        jq -e '.accent == "#211E55"' "$paletteCfg" > /dev/null

        jq -e '
          .profile == "tablet" and
          .greeter.scale == "auto" and
          .greeter.transform == 0 and
          .greeter.powerButtonSuspend == true and
          .greeter.disableInputDpmsWake == true and
          .greeter.lidSwitch.enable == true and
          .greeter.defaultSession == "Hyprland (pale-flint)" and
          .greeter.stateFile == "/var/lib/pale-flint-greeter/last-session.json" and
          .greeter.keypadMode == "auto" and
          .greeter.enablePinPad == false and
          .greeter.maxPinLength == 6 and
          .greeter.autoSubmitPin == false and
          .greeter.screenOffAfterSec == null and
          .greeter.suspendAfterSec == null and
          .greeter.suspendOnAc == true and
          .theme.colorOverrides.accent == "#211E55"
        ' "$greeterCfg" > /dev/null

        jq -e '
          .profile == "tablet" and
          .greeter.output == "DSI-1" and
          .greeter.scale == 1.5 and
          .greeter.transform == 3 and
          .greeter.powerButtonSuspend == false and
          .greeter.disableInputDpmsWake == true and
          .greeter.lidSwitch.enable == false
        ' "$noSuspendGreeterCfg" > /dev/null

        jq -e '
          .profile == "tablet" and
          .greeter.powerButtonSuspend == true and
          .greeter.suspendOnAc == false
        ' "$noSuspendOnAcGreeterCfg" > /dev/null

        jq -e '
          .profile == "tablet" and
          .greeter.keypadMode == "auto" and
          .greeter.enablePinPad == true and
          .greeter.maxPinLength == 6 and
          .greeter.autoSubmitPin == true
        ' "$pinGreeterCfg" > /dev/null

        grep -q 'hl.dsp.exec_cmd' "$hyprLuaPath"
        grep -q '{ "SUPER_L", M.ctl .. " switcher confirm", { release = true } }' "$hyprLuaPath"
        grep -q '{ "SUPER + F", M.ctl .. " window maximize" }' "$hyprLuaPath"
        grep -q '{ "SUPER + R", M.ctl .. " window float" }' "$hyprLuaPath"
        grep -q '{ "SUPER + S", M.ctl .. " window split" }' "$hyprLuaPath"
        grep -q '{ "SUPER + Backslash", M.ctl .. " slideover toggle" }' "$hyprLuaPath"
        grep -q '{ "SUPER + ALT + R", M.ctl .. " recorder toggle" }' "$hyprLuaPath"
        ! grep -q '"SUPER + SHIFT + R"' "$hyprLuaPath"
        grep -q 'M.tablet_gestures_enabled = true' "$hyprLuaPath"
        grep -q 'M.default_maximized_enabled = true' "$hyprLuaPath"
        grep -q 'M.window_rule = {' "$hyprLuaPath"
        grep -q 'match = { class = M.floating_class_regex }, float = true' "$hyprLuaPath"
        grep -q 'Picture-in-Picture|ピクチャーインピクチャー' "$hyprLuaPath"
        grep -q 'pattern = { kind = "edge", origin = "left", direction = "right" }, cmd = M.ctl .. " panel toggle notifications"' "$hyprLuaPath"
        grep -q 'pattern = { kind = "edge", origin = "right", direction = "left" }, cmd = M.ctl .. " slideover edge-swipe right"' "$hyprLuaPath"
        grep -q 'pattern = { kind = "edge", origin = "up", direction = "down" }, cmd = M.ctl .. " bar peek"' "$hyprLuaPath"
        grep -q 'pattern = { kind = "edge", origin = "down", direction = "up" }, cmd = M.ctl .. " dock peek"' "$hyprLuaPath"
        grep -q 'pattern = { kind = "swipe", fingers = 3, direction = "down" }, cmd = M.ctl .. " gesture home-3f"' "$hyprLuaPath"
        grep -q 'pattern = { kind = "swipe", fingers = 3, direction = "left" }, cmd = M.ctl .. " gesture swipe-h next"' "$hyprLuaPath"
        grep -q 'pattern = { kind = "swipe", fingers = 3, direction = "right" }, cmd = M.ctl .. " gesture swipe-h prev"' "$hyprLuaPath"
        grep -q 'pattern = { kind = "swipe", fingers = 4, direction = "up" }, cmd = "footclient"' "$hyprLuaPath"
        grep -q 'pattern = { kind = "edge", origin = "down", direction = "right" }, cmd = M.ctl .. " note toggle"' "$hyprLuaPath"
        ! grep -q 'origin = "down", direction = "left"' "$hyprLuaPath"
        ! grep -qE 'from = "[lrud]"|to = "[lrud]"' "$hyprLuaPath"
        ! grep -q 'maximize, floating:0' "$hyprLuaPath"

        grep -q 'M.tablet_gestures_enabled = true' "$hyprGestureLuaPath"
        grep -q 'pattern = { kind = "edge", origin = "left", direction = "right" }' "$hyprGestureLuaPath"
        grep -q 'pattern = { kind = "edge", origin = "right", direction = "left" }' "$hyprGestureLuaPath"
        grep -q 'pattern = { kind = "edge", origin = "up", direction = "down" }' "$hyprGestureLuaPath"
        grep -q 'pattern = { kind = "swipe", fingers = 3, direction = "up" }' "$hyprGestureLuaPath"
        ! grep -q 'origin = "down"' "$hyprGestureLuaPath"

        touch "$out"
      '';

  module-eval-desktop =
    assert desktopNixos.config.services.greetd.enable;
    assert desktopNixos.config.systemd.services.greetd.restartIfChanged == false;
    assert desktopNixos.config.programs.gpu-screen-recorder.enable;
    assert lib.elem "pale-flint" (providedSessionsOf desktopNixos.config);
    assert !(desktopHm.config.systemd.user.services.pale-flint.Service ? KillMode);
    assert desktopHm.config.systemd.user.services.pale-flint.Unit.StartLimitIntervalSec == 30;
    assert desktopHm.config.systemd.user.services.pale-flint.Unit.StartLimitBurst == 5;
    assert
      desktopNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_POWER_SUSPEND == "1";
    assert
      desktopNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE
      == "0";
    assert desktopNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_LID_SWITCH == "1";
    pkgs.runCommand "pale-flint-module-eval-desktop"
      {
        nativeBuildInputs = [ pkgs.jq ];
        hyprLua = desktopHm.config.xdg.configFile."pale-flint/hyprland.lua".text;
        passAsFile = [ "hyprLua" ];
      }
      ''
        set -euo pipefail
        cfg="${desktopHm.config.xdg.configFile."pale-flint/config.json".source}"
        greeterCfg="${desktopNixos.config.environment.etc."pale-flint/greeter.json".source}"

        jq -e '
          .profile == "desktop" and
          .shell.launchAppsAsSystemdServices == "auto" and
          .audio.overdrive == false and
          .wallpaper.mode == "external" and
          .nightlight.enabled == true and
          .nightlight.disableOnHdr == true and
          .theme.colorOverrides.accent == "#211E55" and
          .theme.fonts.sans == "Inter" and
          .theme.fontScale == 1.0 and
          .theme.radiusStyle == "sharp" and
          .theme.density == "compact" and
          .theme.surfaceOpacity == 0.95 and
          .bar.customModules.cpu.format == "CPU {text}" and
          (.bar.modules.right | index("sysmon") != null) and
          (.bar.modules.right | index("clipboard") != null) and
          (.bar.modules.right | index("brightness") != null) and
          (.bar.modules.right | index("custom:cpu") != null) and
          .bar.sysmon.intervalMs == 2000 and
          .bar.sysmon.showCpu == true and
          .bar.sysmon.showMemory == true and
          .bar.sysmon.showTemp == false and
          .bar.sysmon.thermalZone == "thermal_zone0" and
          .dock.enabled == true and
          .dock.smartAutoHide == true and
          .dock.reserveSpace == false and
          .lockScreen.avatarPath == "/home/alice/.face" and
          .lockScreen.blurredDesktop == true and
          .lockScreen.twoStage == true and
          .lockScreen.showMedia == true and
          .lockScreen.showNotifications == true and
          .lockScreen.hideNotificationContent == false and
          .quickSettings.layout == "auto" and
          (.quickSettings.tiles | index("custom:caffeine") != null) and
          .quickSettings.customTiles.caffeine.label == "Caffeine" and
          .bar.hotCorners.topLeft == "launcher" and
          .bar.hotCorners.topRight == "panel toggle control-center" and
          .bar.hotCorners.bottomLeft == "exec:footclient" and
          .bar.hotCorners.bottomRight == "note toggle" and
          .bar.hotCorners.delayMs == 120 and
          .bar.height == null and
          .dock.peekTimeoutMs == 5000 and
          .launcher.customCommands.web.mode == "url" and
          .launcher.customCommands.ssh.command == "footclient ssh {query}" and
          .launcher.snippets[0].name == "Work Email" and
          .monitors."DP-1".dock == true and
          .monitors."HDMI-A-1".dock == false and
          .monitors."HDMI-A-1".compactBar == true and
          .monitors."HDMI-A-1".workspaceFilter == "monitor" and
          .integrations.caldav.enabled == true and
          .integrations.caldav.sources[0].passwordFile == "/run/secrets/radicale-password" and
          (.integrations.caldav.sources[0].passwordFile | startswith("/nix/store/") | not) and
          .integrations.recorder.source == "DP-1"
        ' "$cfg" > /dev/null

        jq -e '
          .profile == "desktop" and
          .greeter.output == "DP-1" and
          .greeter.scale == "auto" and
          .greeter.transform == 0 and
          .greeter.powerButtonSuspend == true and
          .greeter.disableInputDpmsWake == false and
          .greeter.lidSwitch.enable == true and
          .greeter.avatarPath == "/var/lib/AccountsService/icons/alice" and
          .greeter.defaultSession == "Hyprland (pale-flint)" and
          .greeter.keypadMode == "auto" and
          .greeter.enablePinPad == false and
          .greeter.maxPinLength == 6 and
          .greeter.autoSubmitPin == false and
          .greeter.screenOffAfterSec == 45 and
          .greeter.suspendAfterSec == 180
        ' "$greeterCfg" > /dev/null

        grep -q 'M.tablet_gestures_enabled = false' "$hyprLuaPath"
        grep -q 'M.default_maximized_enabled = false' "$hyprLuaPath"
        grep -q 'hl.dsp.exec_cmd' "$hyprLuaPath"
        grep -q '{ "SUPER_L", M.ctl .. " switcher confirm", { release = true } }' "$hyprLuaPath"
        grep -q 'match = { class = M.floating_class_regex }, float = true' "$hyprLuaPath"
        grep -q 'Picture-in-Picture|ピクチャーインピクチャー' "$hyprLuaPath"

        touch "$out"
      '';

  module-eval-laptop =
    assert laptopNixos.config.services.greetd.enable;
    assert laptopNixos.config.systemd.services.greetd.restartIfChanged == false;
    assert laptopNixos.config.security.pam.services ? pale-flint;
    assert lib.elem "pale-flint" (providedSessionsOf laptopNixos.config);
    assert !(laptopHm.config.systemd.user.services.pale-flint.Service ? KillMode);
    assert laptopHm.config.systemd.user.services.pale-flint.Unit.StartLimitIntervalSec == 30;
    assert laptopHm.config.systemd.user.services.pale-flint.Unit.StartLimitBurst == 5;
    assert
      laptopNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_POWER_SUSPEND == "1";
    assert
      laptopNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE
      == "0";
    assert laptopNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_LID_SWITCH == "1";
    assert
      laptopNixos.config.systemd.services.greetd.environment.PALE_FLINT_GREETER_STATE
      == "/var/lib/pale-flint-greeter/ui-state.json";
    assert lib.any (r: lib.hasInfix "greeter greeter" r) laptopNixos.config.systemd.tmpfiles.rules;
    assert lib.hasInfix "charge_control_end_threshold" laptopNixos.config.services.udev.extraRules;
    assert lib.hasInfix "conservation_mode" laptopNixos.config.services.udev.extraRules;
    assert lib.hasInfix "SUBSYSTEM==\"backlight\"" laptopNixos.config.services.udev.extraRules;
    pkgs.runCommand "pale-flint-module-eval-laptop"
      {
        nativeBuildInputs = [ pkgs.jq ];
      }
      ''
        set -euo pipefail
        cfg="${laptopHm.config.xdg.configFile."pale-flint/config.json".source}"
        greeterCfg="${laptopNixos.config.environment.etc."pale-flint/greeter.json".source}"

        jq -e '
          .profile == "laptop" and
          .shell.launchAppsAsSystemdServices == "auto" and
          .audio.overdrive == false and
          .wallpaper.mode == "external" and
          .bar.modules.left == ["launcher", "workspaces", "windowTitle"] and
          .bar.modules.center == ["clock"] and
          .bar.modules.right == ["mpris", "recording", "tailscale", "tray", "privacy", "notifications", "systemCluster", "power"] and
          .dock.pinnedApps == [] and
          .dock.hideMissingPinned == true and
          .tablet.android.enable == false and
          .integrations.attosJobs.enabled == false and
          .integrations.tailscale.enabled == false and
          .integrations.recorder.enabled == false and
          .lockScreen.pamService == "pale-flint" and
          .lockScreen.enablePinPad == false and
          .lockScreen.maxPinLength == 6 and
          .lockScreen.autoSubmitPin == false and
          .tablet.gestures.edgeTop == "bar peek" and
          .tablet.gestures.edgeBottom == "home show" and
          .theme.mode == "light" and
          .theme.style == "flat-matte" and
          .lockScreen.twoStage == true and
          .lockScreen.showMedia == true and
          .lockScreen.showNotifications == true and
          .lockScreen.hideNotificationContent == true and
          .quickSettings.layout == "auto" and
          .idle.lockScreenOffAfterSec == 30 and
          .idle.suspendAfterSec == 900 and
          .idle.suspendOnAc == true and
          .tablet.display.battery60Hz == true and
          .tablet.power.chargeLimitActive == true and
          .idle.lidStatePath == null and
          .notifications.wakeScreenOnLock == false and
          .notifications.peekDurationSec == 6 and
          .notifications.chimeEnabled == false and
          .notifications.chimeSoundPath == "" and
          .location.address == "Seoul" and
          .notifications.dnd == true
        ' "$cfg" > /dev/null

        jq -e '
          .profile == "laptop" and
          .greeter.scale == "auto" and
          .greeter.transform == 0 and
          .greeter.powerButtonSuspend == true and
          .greeter.disableInputDpmsWake == false and
          .greeter.lidSwitch.enable == true and
          .greeter.defaultUser == "" and
          .greeter.stateFile == "/var/lib/pale-flint-greeter/last-session.json" and
          .greeter.defaultSession == "Hyprland (pale-flint)" and
          .greeter.keypadMode == "auto" and
          .greeter.enablePinPad == false and
          .greeter.maxPinLength == 6 and
          .greeter.autoSubmitPin == false
        ' "$greeterCfg" > /dev/null

        jq -e --slurpfile g "${self}/shell/data/gestures.json" '
          .bar.hotCorners.topLeft == $g[0].defaultHotCorners.topLeft and
          .bar.hotCorners.topRight == $g[0].defaultHotCorners.topRight and
          .bar.hotCorners.bottomLeft == $g[0].defaultHotCorners.bottomLeft and
          .bar.hotCorners.bottomRight == $g[0].defaultHotCorners.bottomRight and
          .tablet.gestures == $g[0].defaultTabletGestures
        ' "$cfg" > /dev/null

        touch "$out"
      '';

  greeter-hyprland-lua =
    let
      greeterPkg = self.packages.${system}.greeter;
    in
    pkgs.runCommand "pale-flint-greeter-hyprland-lua"
      {
        nativeBuildInputs = [
          pkgs.lua5_5
          pkgs.hyprland
        ];
      }
      ''
        set -euo pipefail
        export HOME="$TMPDIR/home"
        export XDG_CONFIG_HOME="$TMPDIR/config"
        export XDG_CACHE_HOME="$TMPDIR/cache"
        export XDG_DATA_HOME="$TMPDIR/data"
        export XDG_STATE_HOME="$TMPDIR/state"
        export XDG_RUNTIME_DIR="$TMPDIR/run"
        mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_RUNTIME_DIR"
        chmod 0700 "$XDG_RUNTIME_DIR"

        greeterBin="${greeterPkg}/bin/pale-flint-greeter"
        grep -rq 'hyprland\.lua' "${greeterPkg}/bin"
        grep -rq 'hyprland\.conf' "${greeterPkg}/bin"
        grep -rq 'command -v start-hyprland' "${greeterPkg}/bin"
        grep -rq 'exec start-hyprland -- -c' "${greeterPkg}/bin"
        grep -rq 'exec-once' "${greeterPkg}/bin"

        check_cfg() {
          local label="$1"
          local power_release_cmd="''${2:-pale-flint-power-toggle --release --suspend}"
          local expect_no_wake="''${3:-0}"
          local expect_lid="''${4:-1}"
          local cfg="$TMPDIR/hyprland-$label.lua"
          cat > "$cfg"
          luac -p "$cfg"
          Hyprland --verify-config -c "$cfg"
          grep -q 'hl\.config(' "$cfg"
          grep -q 'hl\.monitor(' "$cfg"
          grep -q 'hl\.env(' "$cfg"
          grep -q 'hl\.bind(' "$cfg"
          grep -q 'hl\.on("hyprland\.start"' "$cfg"
          grep -q 'hl\.exec_cmd(' "$cfg"
          grep -q 'hl\.dsp\.exec_cmd(' "$cfg"
          grep -qF 'hl.bind("XF86PowerOff", hl.dsp.exec_cmd("pale-flint-power-toggle --press --wake"), { locked = true })' "$cfg"
          grep -qF "hl.bind(\"XF86PowerOff\", hl.dsp.exec_cmd(\"$power_release_cmd\"), { locked = true, release = true })" "$cfg"
          grep -qF 'hl.bind("XF86Sleep", hl.dsp.exec_cmd("pale-flint-power-toggle --press --wake"), { locked = true })' "$cfg"
          grep -qF "hl.bind(\"XF86Sleep\", hl.dsp.exec_cmd(\"$power_release_cmd\"), { locked = true, release = true })" "$cfg"
          if [ "$expect_lid" = "1" ]; then
            grep -qF 'hl.bind("switch:on:Lid Switch", hl.dsp.dpms({ action = "off" }), { locked = true })' "$cfg"
            grep -qF 'hl.bind("switch:off:Lid Switch", hl.dsp.dpms({ action = "on" }), { locked = true })' "$cfg"
          else
            ! grep -q 'switch:on:Lid Switch' "$cfg"
            ! grep -q 'switch:off:Lid Switch' "$cfg"
          fi
          grep -qF "hl.exec_cmd(\"pale-flint-greeter-ui; hyprctl dispatch 'hl.dsp.exit()'\")" "$cfg"
          ! grep -q 'hyprctl dispatch dpms' "$cfg"
          ! grep -q 'hyprctl dispatch exit' "$cfg"
          ! grep -q 'hl\.dsp\.dpms("' "$cfg"
          if [ "$expect_no_wake" = "1" ]; then
            grep -qF 'mouse_move_enables_dpms = false,' "$cfg"
            grep -qF 'key_press_enables_dpms = false,' "$cfg"
          else
            ! grep -q 'mouse_move_enables_dpms' "$cfg"
            ! grep -q 'key_press_enables_dpms' "$cfg"
          fi
          ! grep -qE 'misc[[:space:]]*\{|animations[[:space:]]*\{|input[[:space:]]*\{|exec-once[[:space:]]*=|^[[:space:]]*monitor[[:space:]]*=|^[[:space:]]*env[[:space:]]*=' "$cfg"
        }

        [ -x "${self.packages.${system}.default}/bin/pale-flint-power-toggle" ]
        [ -L "${greeterPkg}/bin/pale-flint-greeter-ui" ]
        [ "$(readlink "${greeterPkg}/bin/pale-flint-greeter-ui")" = "${
          self.packages.${system}.default
        }/bin/pale-flint-greeter-ui" ]

        PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_SCALE=auto \
          "$greeterBin" > "$TMPDIR/raw-auto.lua"
        check_cfg auto < "$TMPDIR/raw-auto.lua"
        grep -q 'scale = "auto", transform = 0' "$TMPDIR/raw-auto.lua"
        ! grep -q -- '--no-suspend-on-ac' "$TMPDIR/raw-auto.lua"
        grep -q 'hl\.env("XCURSOR_SIZE", "24")' "$TMPDIR/raw-auto.lua"
        grep -q 'hl\.env("HYPRCURSOR_SIZE", "24")' "$TMPDIR/raw-auto.lua"

        PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_SCALE=2 \
          XCURSOR_THEME="yanfei-cursors" XCURSOR_SIZE=32 \
          "$greeterBin" > "$TMPDIR/raw-scale2.lua"
        check_cfg scale2 < "$TMPDIR/raw-scale2.lua"
        grep -q 'scale = 2, transform = 0' "$TMPDIR/raw-scale2.lua"
        grep -q 'hl\.env("XCURSOR_THEME", "yanfei-cursors")' "$TMPDIR/raw-scale2.lua"
        grep -q 'hl\.env("HYPRCURSOR_THEME", "yanfei-cursors")' "$TMPDIR/raw-scale2.lua"
        grep -q 'hl\.env("XCURSOR_SIZE", "32")' "$TMPDIR/raw-scale2.lua"
        grep -q 'hl\.env("HYPRCURSOR_SIZE", "32")' "$TMPDIR/raw-scale2.lua"

        PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_OUTPUT="DP-1" \
          PALE_FLINT_GREETER_SCALE=1.5 PALE_FLINT_GREETER_TRANSFORM=1 \
          XCURSOR_THEME='my "quoted"\theme' \
          "$greeterBin" > "$TMPDIR/raw-explicit.lua"
        check_cfg explicit < "$TMPDIR/raw-explicit.lua"
        grep -q 'output = "DP-1", mode = "preferred", position = "auto", scale = 1.5, transform = 1' "$TMPDIR/raw-explicit.lua"
        grep -q 'output = "", mode = "preferred", position = "auto", scale = "auto"' "$TMPDIR/raw-explicit.lua"
        grep -qF 'hl.env("XCURSOR_THEME", "my \"quoted\"\\theme")' "$TMPDIR/raw-explicit.lua"

        PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_POWER_SUSPEND=0 \
          "$greeterBin" > "$TMPDIR/raw-nosuspend.lua"
        check_cfg nosuspend "pale-flint-power-toggle --release" < "$TMPDIR/raw-nosuspend.lua"
        ! grep -q -- '--suspend' "$TMPDIR/raw-nosuspend.lua"

        PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_SUSPEND_ON_AC=0 \
          "$greeterBin" > "$TMPDIR/raw-nosuspend-on-ac.lua"
        check_cfg nosuspend-on-ac "pale-flint-power-toggle --release --suspend --no-suspend-on-ac" < "$TMPDIR/raw-nosuspend-on-ac.lua"

        PALE_FLINT_GREETER_PRINT_CONFIG=1 \
          PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE=1 \
          PALE_FLINT_GREETER_LID_SWITCH=0 \
          "$greeterBin" > "$TMPDIR/raw-tablet-nolid.lua"
        check_cfg tablet-nolid "pale-flint-power-toggle --release --suspend" 1 0 < "$TMPDIR/raw-tablet-nolid.lua"

        if PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_POWER_SUSPEND=maybe "$greeterBin" >/dev/null 2>&1; then
          echo "ERROR: expected invalid PALE_FLINT_GREETER_POWER_SUSPEND=maybe to fail" >&2
          exit 1
        fi

        if PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_SUSPEND_ON_AC=maybe "$greeterBin" >/dev/null 2>&1; then
          echo "ERROR: expected invalid PALE_FLINT_GREETER_SUSPEND_ON_AC=maybe to fail" >&2
          exit 1
        fi

        if PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE=maybe "$greeterBin" >/dev/null 2>&1; then
          echo "ERROR: expected invalid PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE=maybe to fail" >&2
          exit 1
        fi

        if PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_LID_SWITCH=maybe "$greeterBin" >/dev/null 2>&1; then
          echo "ERROR: expected invalid PALE_FLINT_GREETER_LID_SWITCH=maybe to fail" >&2
          exit 1
        fi

        if PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_TRANSFORM=9 "$greeterBin" >/dev/null 2>&1; then
          echo "ERROR: expected invalid PALE_FLINT_GREETER_TRANSFORM=9 to fail" >&2
          exit 1
        fi

        # JSON config defaults (all PALE_FLINT_GREETER_* override vars unset)
        cat > "$TMPDIR/greeter.json" <<'EOF'
        {
          "greeter": {
            "output": "DSI-1",
            "scale": 1.5,
            "transform": 3,
            "powerButtonSuspend": false,
            "disableInputDpmsWake": true,
            "lidSwitch": {
              "enable": false
            }
          }
        }
        EOF

        PALE_FLINT_GREETER_PRINT_CONFIG=1 \
          PALE_FLINT_GREETER_CONFIG="$TMPDIR/greeter.json" \
          "$greeterBin" > "$TMPDIR/raw-from-json.lua"
        check_cfg from-json "pale-flint-power-toggle --release" 1 0 < "$TMPDIR/raw-from-json.lua"
        grep -q 'output = "DSI-1", mode = "preferred", position = "auto", scale = 1.5, transform = 3' "$TMPDIR/raw-from-json.lua"
        ! grep -q -- '--suspend' "$TMPDIR/raw-from-json.lua"

        # Env vars take precedence over JSON config values
        PALE_FLINT_GREETER_PRINT_CONFIG=1 \
          PALE_FLINT_GREETER_CONFIG="$TMPDIR/greeter.json" \
          PALE_FLINT_GREETER_OUTPUT="DP-2" \
          PALE_FLINT_GREETER_SCALE=2 \
          PALE_FLINT_GREETER_TRANSFORM=1 \
          PALE_FLINT_GREETER_POWER_SUSPEND=1 \
          PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE=0 \
          PALE_FLINT_GREETER_LID_SWITCH=1 \
          "$greeterBin" > "$TMPDIR/raw-env-overrides-json.lua"
        check_cfg env-overrides-json "pale-flint-power-toggle --release --suspend" 0 1 < "$TMPDIR/raw-env-overrides-json.lua"
        grep -q 'output = "DP-2", mode = "preferred", position = "auto", scale = 2, transform = 1' "$TMPDIR/raw-env-overrides-json.lua"

        # Explicit empty PALE_FLINT_GREETER_OUTPUT clears JSON output
        PALE_FLINT_GREETER_PRINT_CONFIG=1 \
          PALE_FLINT_GREETER_CONFIG="$TMPDIR/greeter.json" \
          PALE_FLINT_GREETER_OUTPUT="" \
          "$greeterBin" > "$TMPDIR/raw-empty-output-override.lua"
        check_cfg empty-output-override "pale-flint-power-toggle --release" 1 0 < "$TMPDIR/raw-empty-output-override.lua"
        grep -q 'output = "", mode = "preferred", position = "auto", scale = 1.5, transform = 3' "$TMPDIR/raw-empty-output-override.lua"

        # JSON suspendOnAc=false propagates --no-suspend-on-ac and env=1 overrides it
        cat > "$TMPDIR/greeter-no-ac.json" <<'EOF'
        {
          "greeter": {
            "powerButtonSuspend": true,
            "suspendOnAc": false
          }
        }
        EOF
        PALE_FLINT_GREETER_PRINT_CONFIG=1 \
          PALE_FLINT_GREETER_CONFIG="$TMPDIR/greeter-no-ac.json" \
          "$greeterBin" > "$TMPDIR/raw-no-ac-json.lua"
        check_cfg no-ac-json "pale-flint-power-toggle --release --suspend --no-suspend-on-ac" < "$TMPDIR/raw-no-ac-json.lua"

        PALE_FLINT_GREETER_PRINT_CONFIG=1 \
          PALE_FLINT_GREETER_CONFIG="$TMPDIR/greeter-no-ac.json" \
          PALE_FLINT_GREETER_SUSPEND_ON_AC=1 \
          "$greeterBin" > "$TMPDIR/raw-ac-env-override.lua"
        check_cfg ac-env-override "pale-flint-power-toggle --release --suspend" < "$TMPDIR/raw-ac-env-override.lua"
        ! grep -q -- '--no-suspend-on-ac' "$TMPDIR/raw-ac-env-override.lua"

        # NixOS module-generated greeter.json end-to-end check
        PALE_FLINT_GREETER_PRINT_CONFIG=1 \
          PALE_FLINT_GREETER_CONFIG="${
            noSuspendOnAcGreeterNixos.config.environment.etc."pale-flint/greeter.json".source
          }" \
          "$greeterBin" > "$TMPDIR/raw-nixos-no-ac.lua"
        check_cfg nixos-no-ac "pale-flint-power-toggle --release --suspend --no-suspend-on-ac" 1 1 < "$TMPDIR/raw-nixos-no-ac.lua"

        PALE_FLINT_GREETER_PRINT_CONFIG=1 \
          PALE_FLINT_GREETER_CONFIG="${
            tabletNixos.config.environment.etc."pale-flint/greeter.json".source
          }" \
          "$greeterBin" > "$TMPDIR/raw-nixos-default-ac.lua"
        check_cfg nixos-default-ac "pale-flint-power-toggle --release --suspend" 1 1 < "$TMPDIR/raw-nixos-default-ac.lua"
        ! grep -q -- '--no-suspend-on-ac' "$TMPDIR/raw-nixos-default-ac.lua"

        check_conf_cfg() {
          local label="$1"
          local power_release_cmd="''${2:-pale-flint-power-toggle --release --suspend}"
          local expect_no_wake="''${3:-0}"
          local expect_lid="''${4:-1}"
          local cfg="$TMPDIR/hyprland-$label.conf"
          cat > "$cfg"
          grep -q '^misc {$' "$cfg"
          grep -q '^animations {$' "$cfg"
          grep -q '^input {$' "$cfg"
          grep -q '^monitor = ' "$cfg"
          grep -q '^env = XCURSOR_SIZE,24$' "$cfg"
          grep -q '^env = HYPRCURSOR_SIZE,24$' "$cfg"
          grep -qF 'bindl = , XF86PowerOff, exec, pale-flint-power-toggle --press --wake' "$cfg"
          grep -qF "bindlr = , XF86PowerOff, exec, $power_release_cmd" "$cfg"
          grep -qF 'bindl = , XF86Sleep, exec, pale-flint-power-toggle --press --wake' "$cfg"
          grep -qF "bindlr = , XF86Sleep, exec, $power_release_cmd" "$cfg"
          if [ "$expect_lid" = "1" ]; then
            grep -qF 'bindl = , switch:on:Lid Switch, dpms, off' "$cfg"
            grep -qF 'bindl = , switch:off:Lid Switch, dpms, on' "$cfg"
          else
            ! grep -q 'switch:on:Lid Switch' "$cfg"
            ! grep -q 'switch:off:Lid Switch' "$cfg"
          fi
          grep -qF 'exec-once = pale-flint-greeter-ui; hyprctl dispatch exit' "$cfg"
          if [ "$expect_no_wake" = "1" ]; then
            grep -qF 'mouse_move_enables_dpms = false' "$cfg"
            grep -qF 'key_press_enables_dpms = false' "$cfg"
          else
            ! grep -q 'mouse_move_enables_dpms' "$cfg"
            ! grep -q 'key_press_enables_dpms' "$cfg"
          fi
          ! grep -q 'hl\.' "$cfg"
        }

        PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_CONFIG_FORMAT=conf \
          PALE_FLINT_GREETER_SCALE=auto "$greeterBin" > "$TMPDIR/raw-auto.conf"
        check_conf_cfg auto < "$TMPDIR/raw-auto.conf"
        grep -q '^monitor = ,preferred,auto,auto,transform,0$' "$TMPDIR/raw-auto.conf"

        PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_CONFIG_FORMAT=conf \
          PALE_FLINT_GREETER_OUTPUT="DSI-1" PALE_FLINT_GREETER_SCALE=1.5 PALE_FLINT_GREETER_TRANSFORM=3 \
          PALE_FLINT_GREETER_POWER_SUSPEND=0 PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE=1 \
          PALE_FLINT_GREETER_LID_SWITCH=0 "$greeterBin" > "$TMPDIR/raw-explicit.conf"
        check_conf_cfg explicit "pale-flint-power-toggle --release" 1 0 < "$TMPDIR/raw-explicit.conf"
        grep -q '^monitor = DSI-1,preferred,auto,1.5,transform,3$' "$TMPDIR/raw-explicit.conf"

        if PALE_FLINT_GREETER_PRINT_CONFIG=1 PALE_FLINT_GREETER_CONFIG_FORMAT=yaml "$greeterBin" >/dev/null 2>&1; then
          echo "ERROR: expected invalid PALE_FLINT_GREETER_CONFIG_FORMAT=yaml to fail" >&2
          exit 1
        fi

        # Auto-detection chooses .conf for Hyprland < 0.55 and .lua for >= 0.55
        mkdir -p "$TMPDIR/mock-hl-54" "$TMPDIR/mock-hl-55"
        cat > "$TMPDIR/mock-hl-54/Hyprland" <<'EOF'
        #!/bin/sh
        printf 'Hyprland 0.54.3 built from branch main\n'
        EOF
        cat > "$TMPDIR/mock-hl-55/Hyprland" <<'EOF'
        #!/bin/sh
        printf 'Hyprland 0.55.0 built from branch main\n'
        EOF
        chmod 0755 "$TMPDIR/mock-hl-54/Hyprland" "$TMPDIR/mock-hl-55/Hyprland"

        PALE_FLINT_GREETER_HYPRLAND_BIN="$TMPDIR/mock-hl-54/Hyprland" PALE_FLINT_GREETER_PRINT_CONFIG=1 \
          "$greeterBin" > "$TMPDIR/raw-detect-54.conf"
        check_conf_cfg detect-54 < "$TMPDIR/raw-detect-54.conf"

        PALE_FLINT_GREETER_HYPRLAND_BIN="$TMPDIR/mock-hl-55/Hyprland" PALE_FLINT_GREETER_PRINT_CONFIG=1 \
          "$greeterBin" > "$TMPDIR/raw-detect-55.lua"
        check_cfg detect-55 < "$TMPDIR/raw-detect-55.lua"

        touch "$out"
      '';

  power-toggle =
    let
      pkg = self.packages.${system}.default;
    in
    pkgs.runCommand "pale-flint-power-toggle-test" { } ''
      set -euo pipefail
      export HOME="$TMPDIR/home"
      export XDG_RUNTIME_DIR="$TMPDIR/run"
      mkdir -p "$HOME" "$XDG_RUNTIME_DIR" "$TMPDIR/mocks" "$TMPDIR/stats"
      chmod 0700 "$XDG_RUNTIME_DIR"

      cat > "$TMPDIR/mocks/hyprctl" <<'EOF'
      #!/bin/sh
      if [ "''${1:-}" = "monitors" ] && [ "''${2:-}" = "-j" ]; then
        if [ "''${MOCK_DPMS_STATE:-on}" = "on" ]; then
          printf '[{"name":"DSI-1","dpmsStatus":true}]\n'
        else
          printf '[{"name":"DSI-1","dpmsStatus":false}]\n'
        fi
        exit 0
      fi
      if [ "''${1:-}" = "eval" ]; then
        if [ "''${MOCK_HYPRLAND_IPC:-lua}" = "legacy" ]; then
          printf 'eval is only supported with the lua config manager\n'
        else
          printf 'ok\n'
        fi
        exit 0
      fi
      printf 'hyprctl %s\n' "$*" >> "$MOCK_LOG"
      exit 0
      EOF

      cat > "$TMPDIR/mocks/systemctl" <<'EOF'
      #!/bin/sh
      printf 'systemctl %s\n' "$*" >> "$MOCK_LOG"
      exit "''${MOCK_SUSPEND_RC:-0}"
      EOF

      cat > "$TMPDIR/mocks/pale-flint-ctl" <<'EOF'
      #!/bin/sh
      printf 'pale-flint-ctl %s\n' "$*" >> "$MOCK_LOG"
      exit 0
      EOF

      chmod 0755 "$TMPDIR/mocks/hyprctl" "$TMPDIR/mocks/systemctl" "$TMPDIR/mocks/pale-flint-ctl"
      export PATH="$TMPDIR/mocks:$PATH"
      bin="${pkg}/bin/pale-flint-power-toggle"

      assert_log() {
        local label="$1"
        local expected="$2"
        local actual
        actual="$(cat "$MOCK_LOG")"
        if [ "$actual" != "$expected" ]; then
          echo "FAIL [$label]: expected:" >&2
          printf '%s\n' "$expected" >&2
          echo "actual:" >&2
          printf '%s\n' "$actual" >&2
          exit 1
        fi
      }

      reset_case() {
        local name="$1"
        export MOCK_LOG="$TMPDIR/log-$name"
        export PALE_FLINT_POWER_LOCK_FILE="$TMPDIR/lock-$name"
        export PALE_FLINT_POWER_STATE_FILE="$TMPDIR/state-$name"
        export PALE_FLINT_POWER_HOLD_FILE="$TMPDIR/hold-$name"
        export PALE_FLINT_POWER_STAMP_FILE="$TMPDIR/stamp-$name"
        export PALE_FLINT_USER_WAKE_FILE="$TMPDIR/user-wake-$name"
        export PALE_FLINT_WAKE_REASON_FILE="$TMPDIR/wake-reason-$name"
        export PALE_FLINT_LID_STATE_FILE="$TMPDIR/lid-state-$name"
        export PALE_FLINT_POWER_SUPPLY_DIR="$TMPDIR/ps-$name"
        export PALE_FLINT_DRM_SYSFS_DIR="$TMPDIR/drm-$name"
        export PALE_FLINT_UDC_SYSFS_DIR="$TMPDIR/udc-$name"
        export PALE_FLINT_USB_NET_SYSFS_DIR="$TMPDIR/net-$name"
        export PALE_FLINT_SUSPEND_STATS_DIR="$TMPDIR/stats-$name"
        export MOCK_BOOT_DELTA_FILE="$TMPDIR/boot-delta-$name"
        export PALE_FLINT_BOOT_DELTA_MS_CMD="cat $MOCK_BOOT_DELTA_FILE"
        mkdir -p "$PALE_FLINT_SUSPEND_STATS_DIR" "$PALE_FLINT_POWER_SUPPLY_DIR" "$PALE_FLINT_DRM_SYSFS_DIR" "$PALE_FLINT_UDC_SYSFS_DIR" "$PALE_FLINT_USB_NET_SYSFS_DIR"
        printf '10\n' > "$PALE_FLINT_SUSPEND_STATS_DIR/success"
        printf '2\n' > "$PALE_FLINT_SUSPEND_STATS_DIR/fail"
        printf '1000\n' > "$MOCK_BOOT_DELTA_FILE"
        rm -f "$PALE_FLINT_POWER_STATE_FILE" "$PALE_FLINT_POWER_HOLD_FILE" "$PALE_FLINT_POWER_STAMP_FILE" "$PALE_FLINT_USER_WAKE_FILE" "$PALE_FLINT_WAKE_REASON_FILE" "$PALE_FLINT_LID_STATE_FILE"
        : > "$MOCK_LOG"
      }

      # 1. Screen ON -> --lock --suspend with systemctl suspend failing removes state, re-asserts DPMS off, no stamp
      reset_case "fail"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=1 "$bin" --lock --suspend
      assert_log "on-lock-suspend-fail" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend\nhyprctl dispatch hl.dsp.dpms({ action = "off" })')"
      ! grep -q 'action = "on"' "$MOCK_LOG"
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test ! -e "$PALE_FLINT_POWER_STAMP_FILE"

      # 2. Screen ON -> async systemctl suspend exit 0 writes pending state, does NOT write stamp or turn DPMS ON
      reset_case "async-ok"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --suspend
      assert_log "on-suspend-async-ok" "$(printf 'hyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"
      ! grep -q 'action = "on"' "$MOCK_LOG"
      test ! -e "$PALE_FLINT_POWER_STAMP_FILE"
      test -f "$PALE_FLINT_POWER_STATE_FILE"
      grep -q '^pending=1$' "$PALE_FLINT_POWER_STATE_FILE"
      grep -q '^before_success=10$' "$PALE_FLINT_POWER_STATE_FILE"
      grep -q '^before_fail=2$' "$PALE_FLINT_POWER_STATE_FILE"
      grep -q '^before_boot_delta_ms=1000$' "$PALE_FLINT_POWER_STATE_FILE"

      # 3. --on-sleep preserves existing pending=1 snapshot and re-asserts DPMS OFF
      printf '11\n' > "$PALE_FLINT_SUSPEND_STATS_DIR/success"
      "$bin" --on-sleep
      grep -q '^before_success=10$' "$PALE_FLINT_POWER_STATE_FILE"
      assert_log "on-sleep-preserve" "$(printf 'hyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend\nhyprctl dispatch hl.dsp.dpms({ action = "off" })')"

      # 4. --on-resume real resume clears state, writes ms stamp, turns DPMS ON
      : > "$MOCK_LOG"
      "$bin" --on-resume
      assert_log "on-resume-real" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test -f "$PALE_FLINT_POWER_STAMP_FILE"
      stamp_val="$(cat "$PALE_FLINT_POWER_STAMP_FILE")"
      test "$stamp_val" -ge 1000000000000

      # 5. --on-sleep without pending state records snapshot; --on-resume abort removes state and keeps DPMS OFF
      reset_case "abort"
      "$bin" --on-sleep
      assert_log "on-sleep-fresh" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'
      test -f "$PALE_FLINT_POWER_STATE_FILE"
      grep -q '^pending=1$' "$PALE_FLINT_POWER_STATE_FILE"
      : > "$MOCK_LOG"
      printf '3\n' > "$PALE_FLINT_SUSPEND_STATS_DIR/fail"
      printf '1050\n' > "$MOCK_BOOT_DELTA_FILE"
      "$bin" --on-resume
      assert_log "on-resume-abort" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test ! -e "$PALE_FLINT_POWER_STAMP_FILE"

      # 6. Wake press clears completed pending sleep (via success counter) and does NOT re-sleep
      reset_case "wake-success"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --suspend
      : > "$MOCK_LOG"
      printf '11\n' > "$PALE_FLINT_SUSPEND_STATS_DIR/success"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --release --lock --suspend
      assert_log "wake-clears-pending-success" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test -f "$PALE_FLINT_POWER_STAMP_FILE"
      test "$(cat "$PALE_FLINT_POWER_STAMP_FILE")" -ge 1000000000000

      # 7. Wake press clears completed pending sleep (via boot_delta_ms >= 200) and does NOT re-sleep
      reset_case "wake-delta"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --suspend
      : > "$MOCK_LOG"
      printf '1250\n' > "$MOCK_BOOT_DELTA_FILE"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --release --lock --suspend
      assert_log "wake-clears-pending-delta" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test -f "$PALE_FLINT_POWER_STAMP_FILE"

      # 8. In-flight bounce (< 5s, fail unchanged, not resumed) is ignored
      reset_case "bounce"
      cat > "$PALE_FLINT_POWER_STATE_FILE" <<EOF
      pending=1
      before_success=10
      before_fail=2
      before_boot_delta_ms=1000
      started_ms=$(date +%s%3N)
      EOF
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --release --lock --suspend
      assert_log "inflight-bounce-ignore" ""
      test -f "$PALE_FLINT_POWER_STATE_FILE"

      # 9. Post-resume debounce: ms stamp & legacy seconds stamp (active vs expired)
      reset_case "debounce"
      date +%s%3N > "$PALE_FLINT_POWER_STAMP_FILE"
      PALE_FLINT_POWER_DEBOUNCE_SEC=60 MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --suspend
      assert_log "debounce-ms-on-ignore" ""
      PALE_FLINT_POWER_DEBOUNCE_SEC=60 MOCK_DPMS_STATE=off MOCK_SUSPEND_RC=0 "$bin" --suspend
      assert_log "debounce-ms-off-wake" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'
      : > "$MOCK_LOG"
      date +%s > "$PALE_FLINT_POWER_STAMP_FILE"
      PALE_FLINT_POWER_DEBOUNCE_SEC=60 MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --suspend
      assert_log "debounce-legacy-sec-ignore" ""
      printf '%s\n' "$(( $(date +%s) - 10 ))" > "$PALE_FLINT_POWER_STAMP_FILE"
      PALE_FLINT_POWER_DEBOUNCE_SEC=3 MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --suspend
      assert_log "debounce-legacy-sec-expired" "$(printf 'hyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"

      # 10. Short tap: --press --menu canceled by --release --lock --suspend
      reset_case "short-tap"
      PALE_FLINT_POWER_LONG_PRESS_MS=400 "$bin" --press --menu &
      press_pid=$!
      for _ in $(seq 1 100); do
        if [ -f "$PALE_FLINT_POWER_HOLD_FILE" ]; then
          break
        fi
        sleep 0.02
      done
      test -f "$PALE_FLINT_POWER_HOLD_FILE"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --release --lock --suspend
      wait "$press_pid"
      assert_log "short-tap-suspend" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"
      ! grep -q 'session menu' "$MOCK_LOG"
      test ! -e "$PALE_FLINT_POWER_HOLD_FILE"

      # 11. Long-press --menu clears completed pending sleep, wakes DPMS, opens menu; release is no-op
      reset_case "long-menu"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --suspend
      : > "$MOCK_LOG"
      printf '11\n' > "$PALE_FLINT_SUSPEND_STATS_DIR/success"
      PALE_FLINT_POWER_LONG_PRESS_MS=100 "$bin" --press --menu
      assert_log "long-press-menu" "$(printf 'hyprctl dispatch hl.dsp.dpms({ action = "on" })\npale-flint-ctl session menu')"
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test -f "$PALE_FLINT_POWER_STAMP_FILE"
      grep -q 'fired=1' "$PALE_FLINT_POWER_HOLD_FILE"
      : > "$MOCK_LOG"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --release --lock --suspend
      assert_log "long-press-release-noop" ""
      test ! -e "$PALE_FLINT_POWER_HOLD_FILE"

      # 12. Long-press --wake wakes DPMS and clears pending sleep without opening menu
      reset_case "long-wake"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --suspend
      : > "$MOCK_LOG"
      printf '11\n' > "$PALE_FLINT_SUSPEND_STATS_DIR/success"
      PALE_FLINT_POWER_LONG_PRESS_MS=100 "$bin" --press --wake
      assert_log "long-press-wake" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test -f "$PALE_FLINT_POWER_STAMP_FILE"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --release --suspend
      assert_log "long-press-wake-release-noop" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'
      test ! -e "$PALE_FLINT_POWER_HOLD_FILE"

      # 13. Orphan-release race guard: --release arrives before --press within 250 ms
      reset_case "orphan"
      MOCK_DPMS_STATE=off MOCK_SUSPEND_RC=0 "$bin" --release --lock --suspend
      grep -q '^orphan_release_ms=' "$PALE_FLINT_POWER_HOLD_FILE"
      PALE_FLINT_POWER_LONG_PRESS_MS=50 "$bin" --press --menu
      assert_log "orphan-release-guards-press" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'
      test ! -e "$PALE_FLINT_POWER_HOLD_FILE"

      # 14. Standalone --menu wakes DPMS, clears completed pending sleep, opens menu
      reset_case "menu-standalone"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --suspend
      : > "$MOCK_LOG"
      printf '11\n' > "$PALE_FLINT_SUSPEND_STATS_DIR/success"
      "$bin" --menu
      assert_log "menu-standalone" "$(printf 'hyprctl dispatch hl.dsp.dpms({ action = "on" })\npale-flint-ctl session menu')"
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test -f "$PALE_FLINT_POWER_STAMP_FILE"

      # 15. Legacy screen OFF -> turns DPMS on and does not lock or suspend
      reset_case "legacy-off"
      MOCK_DPMS_STATE=off MOCK_SUSPEND_RC=0 "$bin" --lock --suspend
      assert_log "off-wake" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'

      # 16. Wrapper appends $out/bin to PATH so pale-flint-ctl resolves outside user PATH
      grep -qF -- "${pkg}/bin" "$bin"
      test -x "${pkg}/bin/pale-flint-ctl"

      # 17. --on-resume --dark skips dpms_on, clears pending state, writes stamp, no user-wake
      reset_case "resume-dark"
      "$bin" --on-sleep
      : > "$MOCK_LOG"
      printf '11\n' > "$PALE_FLINT_SUSPEND_STATS_DIR/success"
      "$bin" --on-resume --dark
      assert_log "on-resume-dark" ""
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test -f "$PALE_FLINT_POWER_STAMP_FILE"
      test ! -e "$PALE_FLINT_USER_WAKE_FILE"

      # 18. Auto-dark detection inside --on-resume for wowlan/rtc/dark; user still wakes
      for reason in wowlan rtc dark; do
        reset_case "autowake-$reason"
        printf '  %s \n' "$reason" > "$PALE_FLINT_WAKE_REASON_FILE"
        "$bin" --on-resume
        assert_log "auto-dark-$reason" ""
        test -f "$PALE_FLINT_POWER_STAMP_FILE"
        test ! -e "$PALE_FLINT_USER_WAKE_FILE"
      done
      reset_case "autowake-user"
      printf 'user\n' > "$PALE_FLINT_WAKE_REASON_FILE"
      "$bin" --on-resume
      assert_log "auto-wake-user" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'
      test ! -e "$PALE_FLINT_USER_WAKE_FILE"

      # 19. Stateful --lid-close locks, turns DPMS off, and suspends even while monitors already off
      reset_case "lid-close-dark"
      MOCK_DPMS_STATE=off MOCK_SUSPEND_RC=0 "$bin" --lid-close --lock --suspend
      assert_log "lid-close-dark" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"
      ! grep -q 'action = "on"' "$MOCK_LOG"
      test -f "$PALE_FLINT_POWER_STATE_FILE"

      # 20. --no-suspend-on-ac and PALE_FLINT_SUSPEND_ON_AC=0 skip suspend when AC online
      reset_case "lid-close-ac-flag"
      mkdir -p "$PALE_FLINT_POWER_SUPPLY_DIR/usb-pd"
      printf 'USB_PD\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/usb-pd/type"
      printf '1\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/usb-pd/online"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --lid-close --lock --suspend --no-suspend-on-ac
      assert_log "lid-close-ac-flag" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })')"
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"

      reset_case "lid-close-ac-env"
      mkdir -p "$PALE_FLINT_POWER_SUPPLY_DIR/ac0"
      printf 'Mains\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/ac0/type"
      printf '1\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/ac0/online"
      PALE_FLINT_SUSPEND_ON_AC=0 MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --release --lock --suspend
      assert_log "release-ac-env" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })')"

      reset_case "lid-close-ac-offline"
      mkdir -p "$PALE_FLINT_POWER_SUPPLY_DIR/ac0"
      printf 'Mains\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/ac0/type"
      printf '0\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/ac0/online"
      PALE_FLINT_SUSPEND_ON_AC=0 MOCK_DPMS_STATE=off MOCK_SUSPEND_RC=0 "$bin" --lid-close --lock --suspend
      assert_log "lid-close-ac-offline" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"

      # 21. --lid-open clears state, writes resume stamp + user-wake stamp, calls dpms_on
      reset_case "lid-open"
      "$bin" --on-sleep
      : > "$MOCK_LOG"
      "$bin" --lid-open
      assert_log "lid-open" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test -f "$PALE_FLINT_POWER_STAMP_FILE"
      test -f "$PALE_FLINT_USER_WAKE_FILE"

      # 22. --notify-peek respects lid state and never writes user-wake; --notify-peek-end turns DPMS off
      reset_case "peek-closed"
      printf 'closed\n' > "$PALE_FLINT_LID_STATE_FILE"
      MOCK_DPMS_STATE=off "$bin" --notify-peek
      assert_log "peek-closed" ""
      test ! -e "$PALE_FLINT_USER_WAKE_FILE"

      reset_case "peek-open-off"
      printf 'open\n' > "$PALE_FLINT_LID_STATE_FILE"
      MOCK_DPMS_STATE=off "$bin" --notify-peek
      assert_log "peek-open-off" 'hyprctl dispatch hl.dsp.dpms({ action = "on" })'
      test ! -e "$PALE_FLINT_USER_WAKE_FILE"

      reset_case "peek-open-on"
      printf 'open\n' > "$PALE_FLINT_LID_STATE_FILE"
      MOCK_DPMS_STATE=on "$bin" --notify-peek
      assert_log "peek-open-on" ""
      test ! -e "$PALE_FLINT_USER_WAKE_FILE"

      reset_case "peek-end"
      "$bin" --notify-peek-end
      assert_log "peek-end" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'

      # 23. --user-wake and human wake paths write user-wake stamp
      reset_case "user-wake"
      "$bin" --user-wake
      assert_log "user-wake" ""
      test "$(cat "$PALE_FLINT_USER_WAKE_FILE")" -ge 1000000000000

      reset_case "wake-release-user-wake"
      MOCK_DPMS_STATE=off "$bin" --release --lock --suspend
      test -f "$PALE_FLINT_USER_WAKE_FILE"
      reset_case "wake-menu-user-wake"
      "$bin" --menu
      test -f "$PALE_FLINT_USER_WAKE_FILE"
      reset_case "wake-press-user-wake"
      PALE_FLINT_POWER_LONG_PRESS_MS=50 "$bin" --press --wake
      test -f "$PALE_FLINT_USER_WAKE_FILE"

      # 24. --idle-suspend respects --no-suspend-on-ac and PALE_FLINT_SUSPEND_ON_AC=0
      reset_case "idle-suspend-ac-flag"
      mkdir -p "$PALE_FLINT_POWER_SUPPLY_DIR/usb-pd"
      printf 'USB_PD\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/usb-pd/type"
      printf '1\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/usb-pd/online"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --idle-suspend --no-suspend-on-ac
      assert_log "idle-suspend-ac-flag" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"
      test ! -e "$PALE_FLINT_USER_WAKE_FILE"

      reset_case "idle-suspend-battery-flag"
      mkdir -p "$PALE_FLINT_POWER_SUPPLY_DIR/ac0"
      printf 'Mains\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/ac0/type"
      printf '0\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/ac0/online"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --idle-suspend --no-suspend-on-ac
      assert_log "idle-suspend-battery-flag" "$(printf 'hyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"
      test -f "$PALE_FLINT_POWER_STATE_FILE"
      test ! -e "$PALE_FLINT_USER_WAKE_FILE"

      reset_case "idle-suspend-ac-env"
      mkdir -p "$PALE_FLINT_POWER_SUPPLY_DIR/ac0"
      printf 'Mains\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/ac0/type"
      printf '1\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/ac0/online"
      PALE_FLINT_SUSPEND_ON_AC=0 MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --idle-suspend
      assert_log "idle-suspend-ac-env" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"

      reset_case "idle-suspend-ac-default"
      mkdir -p "$PALE_FLINT_POWER_SUPPLY_DIR/ac0"
      printf 'Mains\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/ac0/type"
      printf '1\n' > "$PALE_FLINT_POWER_SUPPLY_DIR/ac0/online"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --idle-suspend
      assert_log "idle-suspend-ac-default" "$(printf 'hyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"
      test -f "$PALE_FLINT_POWER_STATE_FILE"

      reset_case "idle-suspend-fail"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=1 "$bin" --idle-suspend
      assert_log "idle-suspend-fail" "$(printf 'hyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend\nhyprctl dispatch hl.dsp.dpms({ action = "off" })')"
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"

      # 25. Reject invalid flag combinations
      ! "$bin" --dark 2>/dev/null
      ! "$bin" --on-resume --lock 2>/dev/null
      ! "$bin" --lid-close --menu 2>/dev/null
      ! "$bin" --notify-peek --notify-peek-end 2>/dev/null
      for bad_flag in --on-sleep --on-resume --dark --menu --press --wake --release --lid-close --lid-open --notify-peek --notify-peek-end --user-wake --lock --suspend; do
        ! "$bin" --idle-suspend "$bad_flag" 2>/dev/null
        ! "$bin" "$bad_flag" --idle-suspend 2>/dev/null
      done

      # 26. Synchronous DRM dpms == Off barrier waits for On -> Off transition before suspend
      reset_case "drm-wait-transition"
      mkdir -p "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1"
      printf 'connected\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/status"
      printf 'On\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/dpms"
      (
        sleep 0.1
        printf 'Off\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/dpms"
      ) &
      flip_pid=$!
      t0_ms="$(date +%s%3N)"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --lid-close --lock --suspend
      t1_ms="$(date +%s%3N)"
      wait "$flip_pid"
      elapsed_ms=$((t1_ms - t0_ms))
      test "$elapsed_ms" -ge 80
      assert_log "drm-wait-transition" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"

      # 27. Stuck On DRM dpms times out gracefully (~600ms) without blocking idle-suspend
      reset_case "drm-wait-timeout"
      mkdir -p "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1"
      printf 'connected\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/status"
      printf 'On\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/dpms"
      t0_ms="$(date +%s%3N)"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --idle-suspend
      t1_ms="$(date +%s%3N)"
      elapsed_ms=$((t1_ms - t0_ms))
      test "$elapsed_ms" -ge 550
      assert_log "drm-wait-timeout" "$(printf 'hyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"

      # 28. --on-resume --dark enforces dpms_off when connected DSI reads On, skips when Off or disconnected
      reset_case "drm-dark-on"
      mkdir -p "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1"
      printf 'connected\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/status"
      printf 'On\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/dpms"
      "$bin" --on-resume --dark
      assert_log "drm-dark-on" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'

      reset_case "drm-dark-off"
      mkdir -p "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1"
      printf 'connected\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/status"
      printf 'Off\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/dpms"
      "$bin" --on-resume --dark
      assert_log "drm-dark-off" ""

      reset_case "drm-dark-disconnected"
      mkdir -p "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1"
      printf 'disconnected\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/status"
      printf 'On\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-DSI-1/dpms"
      "$bin" --on-resume --dark
      assert_log "drm-dark-disconnected" ""

      # 29. --on-resume --dark also detects connected eDP panel reading On
      reset_case "drm-edp-dark-on"
      mkdir -p "$PALE_FLINT_DRM_SYSFS_DIR/card1-eDP-1"
      printf 'connected\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-eDP-1/status"
      printf 'On\n' > "$PALE_FLINT_DRM_SYSFS_DIR/card1-eDP-1/dpms"
      "$bin" --on-resume --dark
      assert_log "drm-edp-dark-on" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'

      # 30. --notify-peek honors standard ACPI "state: closed" lid file format
      reset_case "acpi-lid-closed"
      printf 'state:      closed\n' > "$PALE_FLINT_LID_STATE_FILE"
      MOCK_DPMS_STATE=off "$bin" --notify-peek
      assert_log "acpi-lid-closed" ""

      # 31. Legacy Hyprlang IPC auto-detection emits classic `dpms on` / `dpms off`
      reset_case "legacy-ipc-off"
      MOCK_HYPRLAND_IPC=legacy MOCK_DPMS_STATE=on "$bin"
      assert_log "legacy-ipc-off" 'hyprctl dispatch dpms off'
      reset_case "legacy-ipc-on"
      MOCK_HYPRLAND_IPC=legacy MOCK_DPMS_STATE=off "$bin"
      assert_log "legacy-ipc-on" 'hyprctl dispatch dpms on'

      # 32. Explicit PALE_FLINT_HYPRLAND_IPC overrides probe result
      reset_case "ipc-override-lua"
      MOCK_HYPRLAND_IPC=legacy PALE_FLINT_HYPRLAND_IPC=lua MOCK_DPMS_STATE=on "$bin"
      assert_log "ipc-override-lua" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'
      reset_case "ipc-override-legacy"
      MOCK_HYPRLAND_IPC=lua PALE_FLINT_HYPRLAND_IPC=legacy MOCK_DPMS_STATE=off "$bin"
      assert_log "ipc-override-legacy" 'hyprctl dispatch dpms on'

      # 33. USB gadget host connection skips systemctl suspend after lock + dpms_off
      reset_case "usb-udc-configured-release"
      mkdir -p "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb"
      printf 'configured\n' > "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb/state"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --release --lock --suspend
      assert_log "usb-udc-configured-release" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })')"
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"

      reset_case "usb-udc-configured-lid-close"
      mkdir -p "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb"
      printf 'configured\n' > "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb/state"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --lid-close --lock --suspend
      assert_log "usb-udc-configured-lid-close" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })')"
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"

      reset_case "usb-udc-configured-idle"
      mkdir -p "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb"
      printf 'configured\n' > "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb/state"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --idle-suspend
      assert_log "usb-udc-configured-idle" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"

      reset_case "usb-udc-addressed-idle"
      mkdir -p "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb"
      printf 'addressed\n' > "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb/state"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --idle-suspend
      assert_log "usb-udc-addressed-idle" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"

      reset_case "usb0-carrier-release"
      mkdir -p "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb" "$PALE_FLINT_USB_NET_SYSFS_DIR/usb0"
      printf 'not attached\n' > "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb/state"
      printf '1\n' > "$PALE_FLINT_USB_NET_SYSFS_DIR/usb0/carrier"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --release --lock --suspend
      assert_log "usb0-carrier-release" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })')"
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"

      reset_case "usb0-carrier-lid-close"
      mkdir -p "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb" "$PALE_FLINT_USB_NET_SYSFS_DIR/usb0"
      printf 'not attached\n' > "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb/state"
      printf '1\n' > "$PALE_FLINT_USB_NET_SYSFS_DIR/usb0/carrier"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --lid-close --lock --suspend
      assert_log "usb0-carrier-lid-close" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })')"
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"

      reset_case "usb0-carrier-idle"
      mkdir -p "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb" "$PALE_FLINT_USB_NET_SYSFS_DIR/usb0"
      printf 'not attached\n' > "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb/state"
      printf '1\n' > "$PALE_FLINT_USB_NET_SYSFS_DIR/usb0/carrier"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --idle-suspend
      assert_log "usb0-carrier-idle" 'hyprctl dispatch hl.dsp.dpms({ action = "off" })'
      test ! -e "$PALE_FLINT_POWER_STATE_FILE"

      reset_case "usb-unplugged-battery-suspends"
      mkdir -p "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb" "$PALE_FLINT_USB_NET_SYSFS_DIR/usb0"
      printf 'not attached\n' > "$PALE_FLINT_UDC_SYSFS_DIR/a600000.usb/state"
      printf '0\n' > "$PALE_FLINT_USB_NET_SYSFS_DIR/usb0/carrier"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --release --lock --suspend --no-suspend-on-ac
      assert_log "usb-unplugged-release" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"
      : > "$MOCK_LOG"
      rm -f "$PALE_FLINT_POWER_STATE_FILE"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --lid-close --lock --suspend --no-suspend-on-ac
      assert_log "usb-unplugged-lid-close" "$(printf 'pale-flint-ctl session lock\nhyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"
      : > "$MOCK_LOG"
      rm -f "$PALE_FLINT_POWER_STATE_FILE"
      MOCK_DPMS_STATE=on MOCK_SUSPEND_RC=0 "$bin" --idle-suspend --no-suspend-on-ac
      assert_log "usb-unplugged-idle" "$(printf 'hyprctl dispatch hl.dsp.dpms({ action = "off" })\nsystemctl suspend')"

      touch "$out"
    '';

  sleep-watch =
    let
      pkg = self.packages.${system}.default;
    in
    pkgs.runCommand "pale-flint-sleep-watch-test"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.gnugrep
        ];
      }
      ''
        set -euo pipefail
        mkdir -p "$TMPDIR/mocks"
        [ -x "${pkg}/bin/pale-flint-sleep-watch" ]

        # 1. Missing system bus socket exits cleanly with informative stderr
        env -u DBUS_SYSTEM_BUS_ADDRESS "${pkg}/bin/pale-flint-sleep-watch" >"$TMPDIR/nobus.out" 2>"$TMPDIR/nobus.err"
        test ! -s "$TMPDIR/nobus.out"
        test -s "$TMPDIR/nobus.err"

        # 2. Unreachable DBUS_SYSTEM_BUS_ADDRESS exits cleanly with stderr
        DBUS_SYSTEM_BUS_ADDRESS="unix:path=$TMPDIR/nonexistent-bus" \
          "${pkg}/bin/pale-flint-sleep-watch" >"$TMPDIR/badbus.out" 2>"$TMPDIR/badbus.err"
        test ! -s "$TMPDIR/badbus.out"
        test -s "$TMPDIR/badbus.err"

        # 3. Parse PrepareForSleep true/false signals and ignore unrelated signals
        cat > "$TMPDIR/mocks/dbus-monitor" <<'EOF'
        #!/bin/sh
        printf '%s\n' "$*" > "$MOCK_ARGS"
        cat <<'DBUS'
        signal time=1.0 sender=org.freedesktop.DBus -> destination=:1.9 serial=2 path=/org/freedesktop/DBus; interface=org.freedesktop.DBus; member=NameAcquired
           string ":1.9"
        signal time=1.5 sender=:1.1 -> destination=(null destination) serial=3 path=/org/example; interface=org.example.Other; member=OtherBool
           boolean true
        signal time=2.0 sender=:1.2 -> destination=(null destination) serial=4 path=/org/freedesktop/login1; interface=org.freedesktop.login1.Manager; member=PrepareForSleep
           boolean true
        signal time=3.0 sender=:1.2 -> destination=(null destination) serial=5 path=/org/freedesktop/login1; interface=org.freedesktop.login1.Manager; member=PrepareForSleep
           boolean false
        signal time=4.0 sender=:1.2 -> destination=(null destination) serial=6 path=/org/freedesktop/login1; interface=org.freedesktop.login1.Manager; member=PrepareForSleep
           boolean true
        DBUS
        EOF
        chmod 0755 "$TMPDIR/mocks/dbus-monitor"

        export MOCK_ARGS="$TMPDIR/dbus-args"
        actual="$(DBUS_SYSTEM_BUS_ADDRESS="unix:path=/tmp/mock-bus" PATH="$TMPDIR/mocks:$PATH" bash "${self}/helpers/sleep-watch")"
        expected="$(printf '{"sleeping":true}\n{"sleeping":false,"dark":false,"reason":"user"}\n{"sleeping":true}')"
        if [ "$actual" != "$expected" ]; then
          echo "FAIL [sleep-watch]: expected:" >&2
          printf '%s\n' "$expected" >&2
          echo "actual:" >&2
          printf '%s\n' "$actual" >&2
          exit 1
        fi
        grep -qF -- "--system type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'" "$MOCK_ARGS"

        # 4. Wake-reason dark resume events (wowlan, rtc, dark, trimmed uppercase, unknown -> user)
        for pair in "wowlan:true:wowlan" "rtc:true:rtc" "dark:true:dark" "  WoWLAN :true:wowlan" "powerbtn:false:user"; do
          IFS=: read -r raw_val exp_dark exp_reason <<< "$pair"
          printf '%s\n' "$raw_val" > "$TMPDIR/wake-reason"
          actual="$(PALE_FLINT_WAKE_REASON_FILE="$TMPDIR/wake-reason" DBUS_SYSTEM_BUS_ADDRESS="unix:path=/tmp/mock-bus" PATH="$TMPDIR/mocks:$PATH" bash "${self}/helpers/sleep-watch")"
          expected="$(printf '{"sleeping":true}\n{"sleeping":false,"dark":%s,"reason":"%s"}\n{"sleeping":true}' "$exp_dark" "$exp_reason")"
          if [ "$actual" != "$expected" ]; then
            echo "FAIL [sleep-watch:$raw_val]: expected:" >&2
            printf '%s\n' "$expected" >&2
            echo "actual:" >&2
            printf '%s\n' "$actual" >&2
            exit 1
          fi
        done

        touch "$out"
      '';

  notify-chime =
    let
      pkg = self.packages.${system}.default;
    in
    pkgs.runCommand "pale-flint-notify-chime-test"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.python3
          pkgs.util-linux
        ];
      }
      ''
        set -euo pipefail
        mkdir -p "$TMPDIR/mocks"
        bin="${pkg}/bin/pale-flint-notify-chime"
        wav="${pkg}/share/pale-flint/notify-chime.wav"
        [ -x "$bin" ]
        [ -f "$wav" ]
        grep -qF -- "pipewire" "$bin"

        # 1. Verify synthesized WAV header, format, duration (~320ms), and peak (~-10 dBFS)
        python3 - "$wav" <<'PY'
        import math, struct, sys, wave
        with wave.open(sys.argv[1], "rb") as wf:
            assert wf.getnchannels() == 2, f"channels={wf.getnchannels()}"
            assert wf.getsampwidth() == 2, f"sampwidth={wf.getsampwidth()}"
            assert wf.getframerate() == 48000, f"rate={wf.getframerate()}"
            n = wf.getnframes()
            assert 14000 <= n <= 16500, f"frames={n}"
            raw = wf.readframes(n)
        samples = struct.unpack(f"<{len(raw)//2}h", raw)
        peak = max(abs(s) for s in samples)
        dbfs = 20.0 * math.log10(peak / 32767.0)
        assert -12.0 <= dbfs <= -8.0, f"peak={peak} dbfs={dbfs:.2f}"
        PY

        cat > "$TMPDIR/mocks/pw-play" <<'EOF'
        #!/bin/sh
        printf '%s\n' "$*" >> "$MOCK_PW_LOG"
        exit 0
        EOF
        chmod 0755 "$TMPDIR/mocks/pw-play"

        export MOCK_PW_LOG="$TMPDIR/pw.log"
        export PALE_FLINT_CHIME_STAMP_FILE="$TMPDIR/chime-ts"
        : > "$MOCK_PW_LOG"

        # 2. PALE_FLINT_NO_AUDIO=1 is a clean no-op
        PALE_FLINT_NO_AUDIO=1 PATH="$TMPDIR/mocks:$PATH" "$bin"
        test ! -s "$MOCK_PW_LOG"

        # 3. Missing custom sound file is a clean no-op
        PATH="$TMPDIR/mocks:$PATH" "$bin" "$TMPDIR/missing.wav"
        test ! -s "$MOCK_PW_LOG"

        # 4. First chime invokes pw-play with Notification role and application.name
        PATH="$TMPDIR/mocks:$PATH" "$bin"
        test "$(wc -l < "$MOCK_PW_LOG")" -eq 1
        grep -qF -- '--media-role=Notification --properties { application.name = "pale-flint-notify" } '"$wav" "$MOCK_PW_LOG"

        # 5. Immediate second chime is rate-limited (< 1.5s)
        PATH="$TMPDIR/mocks:$PATH" "$bin"
        test "$(wc -l < "$MOCK_PW_LOG")" -eq 1

        # 6. Backdating stamp by 2s allows next chime
        printf '%s\n' "$(( $(date +%s%3N) - 2000 ))" > "$PALE_FLINT_CHIME_STAMP_FILE"
        PATH="$TMPDIR/mocks:$PATH" "$bin"
        test "$(wc -l < "$MOCK_PW_LOG")" -eq 2

        touch "$out"
      '';

  osk-focus-watch =
    let
      pkg = self.packages.${system}.default;
    in
    pkgs.runCommand "pale-flint-osk-focus-watch-test"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
        ];
      }
      ''
        set -euo pipefail
        mkdir -p "$TMPDIR/mocks"

        cat > "$TMPDIR/mocks/dbus-send" <<'EOF'
        #!/bin/sh
        if [ -n "''${MOCK_SEND_LOG:-}" ]; then
          printf 'send\n' >> "$MOCK_SEND_LOG"
        fi
        case "$*" in
          *"org.freedesktop.DBus.NameHasOwner"*"org.freedesktop.IBus"*)
            if [ "''${MOCK_IBUS_AVAILABLE:-0}" = "1" ]; then
              printf 'boolean true\n'
            else
              printf 'boolean false\n'
            fi
            exit 0
            ;;
        esac
        if [ "''${MOCK_DBUS_FAIL:-0}" = "1" ]; then
          exit 1
        fi
        cat "$MOCK_DEBUG_FILE"
        EOF

        cat > "$TMPDIR/mocks/dbus-monitor" <<'EOF'
        #!/bin/sh
        if [ "''${MOCK_MONITOR_MODE:-events}" = "ibus" ]; then
          printf 'signal member=FocusIn\n'
          sleep 0.1
          printf 'signal member=FocusOut\n'
          sleep 0.1
          printf 'signal member=FocusIn\n'
          sleep 0.1
          printf 'signal member=Destroy\n'
          sleep 0.1
          exit 0
        fi
        if [ "''${MOCK_MONITOR_MODE:-events}" = "silent" ]; then
          # Stay open briefly so read -t triggers periodic polling, then swap fixture and EOF.
          sleep 0.25
          cat "$MOCK_DEBUG_PHASE2" > "$MOCK_DEBUG_FILE"
          sleep 0.3
          exit 0
        fi
        if [ "''${MOCK_MONITOR_MODE:-events}" = "longsilent" ]; then
          sleep 1.1
          exit 0
        fi
        if [ "''${MOCK_MONITOR_MODE:-events}" = "destroy" ]; then
          printf 'signal member=FocusIn\n'
          sleep 0.1
          cat "$MOCK_DEBUG_PHASE3" > "$MOCK_DEBUG_FILE"
          printf 'signal member=DestroyIC\n'
          sleep 0.1
          exit 0
        fi
        printf 'signal member=FocusIn\n'
        sleep 0.15
        cat "$MOCK_DEBUG_PHASE2" > "$MOCK_DEBUG_FILE"
        printf 'signal member=NewIcon\n'
        sleep 0.15
        cat "$MOCK_DEBUG_PHASE3" > "$MOCK_DEBUG_FILE"
        printf 'signal member=FocusOut\n'
        sleep 0.1
        EOF

        chmod 0755 "$TMPDIR/mocks/dbus-send" "$TMPDIR/mocks/dbus-monitor"
        export PATH="$TMPDIR/mocks:$PATH"
        export DBUS_SESSION_BUS_ADDRESS="unix:path=/tmp/mock-bus"
        [ -x "${pkg}/bin/pale-flint-osk-focus-watch" ]
        bin="${self}/helpers/osk-focus-watch"

        # 1. Unavailable fcitx5/ibus, missing DBUS, or futaba native auto_show all exit 0 cleanly
        export MOCK_DEBUG_FILE="$TMPDIR/dbg-empty"
        : > "$MOCK_DEBUG_FILE"
        if ! MOCK_DBUS_FAIL=1 MOCK_IBUS_AVAILABLE=0 bash "$bin" >/dev/null 2>&1; then
          echo "FAIL: expected exit 0 when fcitx5 and ibus unavailable" >&2
          exit 1
        fi
        if ! env -u DBUS_SESSION_BUS_ADDRESS "${pkg}/bin/pale-flint-osk-focus-watch" >/dev/null 2>&1; then
          echo "FAIL: expected wrapped binary exit 0 without DBUS_SESSION_BUS_ADDRESS" >&2
          exit 1
        fi
        : > "$TMPDIR/auto-show-send-log"
        if ! MOCK_SEND_LOG="$TMPDIR/auto-show-send-log" PALE_FLINT_FUTABA_AUTO_SHOW=1 bash "$bin" >/dev/null 2>&1; then
          echo "FAIL: expected exit 0 when PALE_FLINT_FUTABA_AUTO_SHOW=1" >&2
          exit 1
        fi
        [ ! -s "$TMPDIR/auto-show-send-log" ] || { echo "FAIL: must skip dbus-send when futaba auto_show active" >&2; exit 1; }

        # 1b. IBus fallback emits focused true/false on FocusIn/FocusOut/Destroy
        out_ibus="$(MOCK_DBUS_FAIL=1 MOCK_IBUS_AVAILABLE=1 MOCK_MONITOR_MODE=ibus bash "$bin")"
        expected_ibus="$(printf '{"focused":false}\n{"focused":true}\n{"focused":false}\n{"focused":true}\n{"focused":false}')"
        if [ "$out_ibus" != "$expected_ibus" ]; then
          echo "FAIL [ibus]: expected:" >&2
          printf '%s\n' "$expected_ibus" >&2
          echo "actual:" >&2
          printf '%s\n' "$out_ibus" >&2
          exit 1
        fi

        # 2. Startup ignores .quickshell-wrapped focus:1, ignores raw FocusIn without external IC,
        #    emits true for floorp wayland_v2 focus:1, emits false when focus returns to 0.
        cat > "$TMPDIR/dbg1" <<'EOF'
        Group [wayland:] has 3 InputContext(s)
          IC [0193a48e306f42d0a2ce84b1024dc47f] program:.quickshell-wrapped frontend:dbus cap:1e001800032 focus:1
          IC [26006ea0df0b4fa6a2fa2165d74dd21c] program:floorp frontend:wayland_v2 cap:72 focus:0
          IC [d1fd5a17ffd046feaeaa9e6d8d822449] program: frontend:dbus cap:72 focus:1
        EOF
        cat > "$TMPDIR/dbg2" <<'EOF'
        Group [wayland:] has 2 InputContext(s)
          IC [0193a48e306f42d0a2ce84b1024dc47f] program:.quickshell-wrapped frontend:dbus cap:1e001800032 focus:1
          IC [26006ea0df0b4fa6a2fa2165d74dd21c] program:floorp frontend:wayland_v2 cap:72 focus:1
        EOF
        cat > "$TMPDIR/dbg3" <<'EOF'
        Group [wayland:] has 2 InputContext(s)
          IC [0193a48e306f42d0a2ce84b1024dc47f] program:quickshell frontend:dbus cap:1e001800032 focus:1
          IC [26006ea0df0b4fa6a2fa2165d74dd21c] program:floorp frontend:wayland_v2 cap:72 focus:0
        EOF
        cp "$TMPDIR/dbg1" "$TMPDIR/dbg-live"
        out1="$(PALE_FLINT_OSK_POLL_SEC=0.5 MOCK_MONITOR_MODE=events MOCK_DEBUG_FILE="$TMPDIR/dbg-live" MOCK_DEBUG_PHASE2="$TMPDIR/dbg2" MOCK_DEBUG_PHASE3="$TMPDIR/dbg3" bash "$bin")"
        expected1="$(printf '{"focused":false}\n{"focused":true}\n{"focused":false}')"
        if [ "$out1" != "$expected1" ]; then
          echo "FAIL [events]: expected:" >&2
          printf '%s\n' "$expected1" >&2
          echo "actual:" >&2
          printf '%s\n' "$out1" >&2
          exit 1
        fi

        # 3. Periodic poll catches empty program: with frontend:wayland_v2 and focus:1 without D-Bus signals
        cat > "$TMPDIR/dbg-poll2" <<'EOF'
        Group [wayland:] has 2 InputContext(s)
          IC [0193a48e306f42d0a2ce84b1024dc47f] program:pale-flint frontend:dbus cap:1e001800032 focus:1
          IC [d1fd5a17ffd046feaeaa9e6d8d822449] program: frontend:wayland_v2 cap:72 focus:1
        EOF
        cp "$TMPDIR/dbg1" "$TMPDIR/dbg-poll"
        out2="$(PALE_FLINT_OSK_POLL_SEC=0.1 MOCK_MONITOR_MODE=silent MOCK_DEBUG_FILE="$TMPDIR/dbg-poll" MOCK_DEBUG_PHASE2="$TMPDIR/dbg-poll2" bash "$bin")"
        expected2="$(printf '{"focused":false}\n{"focused":true}')"
        if [ "$out2" != "$expected2" ]; then
          echo "FAIL [poll]: expected:" >&2
          printf '%s\n' "$expected2" >&2
          echo "actual:" >&2
          printf '%s\n' "$out2" >&2
          exit 1
        fi

        # 4. Default unset PALE_FLINT_OSK_POLL_SEC uses 5s fallback (only 1 startup dbus-send in 1.1s silent window)
        : > "$TMPDIR/send-log"
        MOCK_SEND_LOG="$TMPDIR/send-log" MOCK_MONITOR_MODE=longsilent MOCK_DEBUG_FILE="$TMPDIR/dbg1" bash "$bin" >/dev/null
        send_count="$(wc -l < "$TMPDIR/send-log")"
        if [ "$send_count" -ne 1 ]; then
          echo "FAIL [default-poll]: expected 1 startup dbus-send in 1.1s, got $send_count" >&2
          exit 1
        fi

        # 5. DestroyIC triggers refresh and emits focused:false
        cp "$TMPDIR/dbg2" "$TMPDIR/dbg-destroy"
        out3="$(MOCK_MONITOR_MODE=destroy MOCK_DEBUG_FILE="$TMPDIR/dbg-destroy" MOCK_DEBUG_PHASE3="$TMPDIR/dbg3" bash "$bin")"
        expected3="$(printf '{"focused":false}\n{"focused":true}\n{"focused":false}')"
        if [ "$out3" != "$expected3" ]; then
          echo "FAIL [destroy]: expected:" >&2
          printf '%s\n' "$expected3" >&2
          echo "actual:" >&2
          printf '%s\n' "$out3" >&2
          exit 1
        fi

        touch "$out"
      '';

  bt-pair =
    let
      pkg = self.packages.${system}.default;
    in
    pkgs.runCommand "pale-flint-bt-pair-test"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.gnused
        ];
      }
      ''
        set -euo pipefail
        mkdir -p "$TMPDIR/mocks"

        cat > "$TMPDIR/mocks/bluetoothctl" <<'EOF'
        #!/bin/sh
        if [ "''${1:-}" != "--agent" ] || [ "''${2:-}" != "NoInputNoOutput" ]; then
          echo "unexpected bluetoothctl args: $*" >&2
          exit 99
        fi
        echo "Agent registered"
        while IFS= read -r cmd; do
          printf '%s\n' "$cmd" >> "$MOCK_BT_LOG"
          case "$cmd" in
            "default-agent")
              echo "Default agent request successful"
              ;;
            "pairable on")
              echo "Changing pairable on succeeded"
              ;;
            "scan on")
              echo "Discovery started"
              if [ -n "''${MOCK_SCAN_MAC:-}" ]; then
                echo "[NEW] Device ''${MOCK_SCAN_MAC} Nothing Headphone"
              fi
              ;;
            "scan off")
              echo "Discovery stopped"
              ;;
            "pair "*)
              case "''${MOCK_PAIR_MODE:-ok}" in
                ok) echo "Pairing successful" ;;
                exists) echo "Failed to pair: org.bluez.Error.AlreadyExists" ;;
                fail) echo "Failed to pair: org.bluez.Error.AuthenticationFailed" ;;
                not_avail_then_ok)
                  if [ ! -e "$MOCK_PAIR_STAMP" ]; then
                    : > "$MOCK_PAIR_STAMP"
                    target="''${cmd#pair }"
                    echo "Device $target not available"
                  else
                    echo "Pairing successful"
                  fi
                  ;;
              esac
              ;;
            "trust "*)
              echo "Changing device trust succeeded"
              ;;
            "connect "*)
              case "''${MOCK_CONN_MODE:-ok}" in
                ok) echo "Connection successful" ;;
                connected_yes) echo "Connected: yes" ;;
                other_mac_chg_then_fail)
                  echo "[CHG] Device 11:22:33:44:55:66 Connected: yes"
                  echo "Failed to connect: org.bluez.Error.Failed"
                  ;;
                other_mac_info_then_fail)
                  echo "Device 11:22:33:44:55:66 Other Device"
                  echo "    Connected: yes"
                  echo "Failed to connect: org.bluez.Error.Failed"
                  ;;
                other_mac_then_target_chg)
                  echo "[CHG] Device 11:22:33:44:55:66 Connected: yes"
                  target="''${cmd#connect }"
                  echo "[CHG] Device $target Connected: yes"
                  ;;
                fail) echo "Failed to connect: org.bluez.Error.Failed" ;;
              esac
              ;;
            "quit")
              exit 0
              ;;
          esac
        done
        EOF

        chmod 0755 "$TMPDIR/mocks/bluetoothctl"
        export PATH="$TMPDIR/mocks:$PATH"
        [ -x "${pkg}/bin/pale-flint-bt-pair" ]
        bin="${self}/helpers/bt-pair"
        mac="AA:BB:CC:DD:EE:FF"

        # 1. Invalid args / MAC exit 2 (including wrapped binary)
        if "${pkg}/bin/pale-flint-bt-pair" >/dev/null 2>&1; then
          echo "FAIL: expected wrapped missing arg to exit 2" >&2
          exit 1
        else
          [ $? -eq 2 ] || exit 1
        fi
        if "${pkg}/bin/pale-flint-bt-pair" "not-a-mac" >/dev/null 2>&1; then
          echo "FAIL: expected wrapped invalid MAC to exit 2" >&2
          exit 1
        else
          [ $? -eq 2 ] || exit 1
        fi

        # 2. Happy path
        export MOCK_BT_LOG="$TMPDIR/bt1.log"
        : > "$MOCK_BT_LOG"
        MOCK_PAIR_MODE=ok MOCK_CONN_MODE=ok bash "$bin" "$mac"
        expected_bt="$(printf 'default-agent\npairable on\npair %s\ntrust %s\nconnect %s\nquit' "$mac" "$mac" "$mac")"
        actual_bt="$(cat "$MOCK_BT_LOG")"
        if [ "$actual_bt" != "$expected_bt" ]; then
          echo "FAIL [bt-happy]: expected:" >&2
          printf '%s\n' "$expected_bt" >&2
          echo "actual:" >&2
          printf '%s\n' "$actual_bt" >&2
          exit 1
        fi

        # 3. AlreadyExists + Connected: yes -> exit 0
        export MOCK_BT_LOG="$TMPDIR/bt2.log"
        : > "$MOCK_BT_LOG"
        MOCK_PAIR_MODE=exists MOCK_CONN_MODE=connected_yes bash "$bin" "$mac"

        # 4. Device not available -> scan on -> [NEW] Device -> retry pair -> scan off -> trust -> connect -> quit
        export MOCK_BT_LOG="$TMPDIR/bt_scan.log"
        export MOCK_PAIR_STAMP="$TMPDIR/bt_scan.stamp"
        : > "$MOCK_BT_LOG"
        rm -f "$MOCK_PAIR_STAMP"
        MOCK_PAIR_MODE=not_avail_then_ok MOCK_SCAN_MAC="$mac" MOCK_CONN_MODE=ok bash "$bin" "$mac"
        expected_scan="$(printf 'default-agent\npairable on\npair %s\nscan on\npair %s\nscan off\ntrust %s\nconnect %s\nquit' "$mac" "$mac" "$mac" "$mac")"
        actual_scan="$(cat "$MOCK_BT_LOG")"
        if [ "$actual_scan" != "$expected_scan" ]; then
          echo "FAIL [bt-scan-retry]: expected:" >&2
          printf '%s\n' "$expected_scan" >&2
          echo "actual:" >&2
          printf '%s\n' "$actual_scan" >&2
          exit 1
        fi

        # 5. Pair failure -> exit 1 with stderr error
        export MOCK_BT_LOG="$TMPDIR/bt3.log"
        : > "$MOCK_BT_LOG"
        if MOCK_PAIR_MODE=fail MOCK_CONN_MODE=ok bash "$bin" "$mac" 2>"$TMPDIR/bt3.err"; then
          echo "FAIL: expected pair failure to exit 1" >&2
          exit 1
        fi
        grep -q 'AuthenticationFailed' "$TMPDIR/bt3.err"

        # 6. Connect failure -> exit 1 with stderr error
        export MOCK_BT_LOG="$TMPDIR/bt4.log"
        : > "$MOCK_BT_LOG"
        if MOCK_PAIR_MODE=ok MOCK_CONN_MODE=fail bash "$bin" "$mac" 2>"$TMPDIR/bt4.err"; then
          echo "FAIL: expected connect failure to exit 1" >&2
          exit 1
        fi
        grep -q 'Failed to connect' "$TMPDIR/bt4.err"

        # 7. Ignore [CHG] Connected: yes from another MAC -> exit 1
        export MOCK_BT_LOG="$TMPDIR/bt5.log"
        : > "$MOCK_BT_LOG"
        if MOCK_PAIR_MODE=ok MOCK_CONN_MODE=other_mac_chg_then_fail bash "$bin" "$mac" 2>"$TMPDIR/bt5.err"; then
          echo "FAIL: expected other-MAC [CHG] Connected: yes to NOT confirm target" >&2
          exit 1
        fi
        grep -q 'Failed to connect' "$TMPDIR/bt5.err"

        # 8. Ignore info Connected: yes from another MAC -> exit 1
        export MOCK_BT_LOG="$TMPDIR/bt6.log"
        : > "$MOCK_BT_LOG"
        if MOCK_PAIR_MODE=ok MOCK_CONN_MODE=other_mac_info_then_fail bash "$bin" "$mac" 2>"$TMPDIR/bt6.err"; then
          echo "FAIL: expected other-MAC info Connected: yes to NOT confirm target" >&2
          exit 1
        fi
        grep -q 'Failed to connect' "$TMPDIR/bt6.err"

        # 9. Ignore other MAC [CHG], then succeed on target MAC [CHG] Connected: yes
        export MOCK_BT_LOG="$TMPDIR/bt7.log"
        : > "$MOCK_BT_LOG"
        MOCK_PAIR_MODE=ok MOCK_CONN_MODE=other_mac_then_target_chg bash "$bin" "$mac"

        touch "$out"
      '';

  clipboard-daemon =
    let
      pkg = self.packages.${system}.default;
    in
    pkgs.runCommand "pale-flint-clipboard-daemon-test"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.jq
          pkgs.python3
          pkgs.util-linux
        ];
      }
      ''
        set -euo pipefail
        [ -x "${pkg}/bin/pale-flint-clipboard-daemon" ]
        grep -q 'util-linux' "${pkg}/bin/pale-flint-clipboard-daemon"

        mkdir -p "$TMPDIR/mocks" "$TMPDIR/clip"
        cat > "$TMPDIR/mocks/wl-paste" <<'EOF'
        #!/bin/sh
        if [ "''${1:-}" = "--list-types" ]; then
          printf '%s\n' "''${MOCK_MIME:-text/plain}"
          exit 0
        fi
        if [ "''${1:-}" = "--type" ]; then
          printf '%s' "''${MOCK_IMG_BYTES:-fakepng}"
          exit 0
        fi
        exit 0
        EOF
        cat > "$TMPDIR/mocks/wl-copy" <<'EOF'
        #!/bin/sh
        cat > "$MOCK_COPY_OUT"
        EOF
        chmod 0755 "$TMPDIR/mocks/wl-paste" "$TMPDIR/mocks/wl-copy"

        export PATH="$TMPDIR/mocks:$PATH"
        export PALE_FLINT_CLIPBOARD_DIR="$TMPDIR/clip"
        export PALE_FLINT_CLIPBOARD_MAX=2
        export MOCK_COPY_OUT="$TMPDIR/copied.bin"
        bin="${self}/helpers/clipboard-daemon"

        # 1. Trailing newline preservation on store + single-jq copy
        printf 'hello world\n\n' | MOCK_MIME=text/plain bash "$bin" store
        first_id="$(bash "$bin" list | jq -r '.[0].id')"
        bash "$bin" copy "$first_id"
        python3 - "$MOCK_COPY_OUT" <<'PY'
        import sys
        data = open(sys.argv[1], "rb").read()
        assert data == b"hello world\n\n", f"unexpected copied bytes: {data!r}"
        PY

        # Single jq invocation check inside cmd_copy
        copy_jq_count="$(awk '/^cmd_copy\(\)/,/^}/' "$bin" | grep -c '\bjq ')"
        [ "$copy_jq_count" -eq 1 ]

        # 2. Image pruning when overflowing MAX_ITEMS=2
        MOCK_MIME=image/png MOCK_IMG_BYTES="img1" bash "$bin" store
        img_path="$(bash "$bin" list | jq -r '.[0].imagePath')"
        [ -f "$img_path" ]
        sleep 0.01
        printf 'second\n' | MOCK_MIME=text/plain bash "$bin" store
        sleep 0.01
        printf 'third\n' | MOCK_MIME=text/plain bash "$bin" store
        [ "$(bash "$bin" list | jq 'length')" -eq 2 ]
        [ ! -e "$img_path" ]

        # 3. Concurrent store safety under flock
        export PALE_FLINT_CLIPBOARD_MAX=20
        for i in $(seq 1 8); do
          (printf 'item-%s\n' "$i" | MOCK_MIME=text/plain bash "$bin" store) &
        done
        wait
        bash "$bin" list | jq -e 'type == "array" and length >= 8' >/dev/null

        # 4. Strict 0700 / 0600 permissions on clipboard state, images, and history.json
        dir_mode="$(stat -c '%a' "$TMPDIR/clip")"
        img_dir_mode="$(stat -c '%a' "$TMPDIR/clip/images")"
        db_mode="$(stat -c '%a' "$TMPDIR/clip/history.json")"
        [ "$dir_mode" = "700" ]
        [ "$img_dir_mode" = "700" ]
        [ "$db_mode" = "600" ]

        # 5. Password manager and secret MIME hints are skipped cleanly
        before_count="$(bash "$bin" list | jq 'length')"
        printf 'super-secret\n' | MOCK_MIME="$(printf 'text/plain\nx-kde-passwordManagerHint')" bash "$bin" store
        printf 'another-secret\n' | MOCK_MIME="application/x-secret" bash "$bin" store
        after_secret_count="$(bash "$bin" list | jq 'length')"
        [ "$before_count" -eq "$after_secret_count" ]

        # 6. Oversized text and image payloads are rejected without persisting
        PALE_FLINT_CLIPBOARD_MAX_TEXT_BYTES=16 bash -c "printf '12345678901234567' | MOCK_MIME=text/plain bash '$bin' store"
        [ "$(bash "$bin" list | jq 'length')" -eq "$before_count" ]
        PALE_FLINT_CLIPBOARD_MAX_IMAGE_BYTES=4 MOCK_MIME=image/png MOCK_IMG_BYTES="12345" bash "$bin" store
        [ "$(bash "$bin" list | jq 'length')" -eq "$before_count" ]
        [ -z "$(ls -A "$TMPDIR/clip/images")" ]

        # Stored image file gets mode 0600
        PALE_FLINT_CLIPBOARD_MAX_IMAGE_BYTES=100 MOCK_MIME=image/png MOCK_IMG_BYTES="ok" bash "$bin" store
        ok_img="$(bash "$bin" list | jq -r '.[0].imagePath')"
        [ "$(stat -c '%a' "$ok_img")" = "600" ]

        touch "$out"
      '';

  caldav-fetch =
    pkgs.runCommand "pale-flint-caldav-fetch-test"
      {
        nativeBuildInputs = [ pkgs.python3 ];
      }
      ''
        set -euo pipefail
        python3 - "${self}/helpers/caldav-fetch" <<'PY'
        import importlib.machinery
        import importlib.util
        import sys

        loader = importlib.machinery.SourceFileLoader("caldav_fetch", sys.argv[1])
        spec = importlib.util.spec_from_loader(loader.name, loader)
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)

        ics = "\r\n".join([
            "BEGIN:VCALENDAR",
            "BEGIN:VEVENT",
            "UID:evt-1",
            "SUMMARY:Design Review",
            "DTSTART:20261220T100000",
            "DTEND:20261220T110000",
            "BEGIN:VALARM",
            "ACTION:DISPLAY",
            "SUMMARY:Alarm reminder should not overwrite",
            "TRIGGER:-PT15M",
            "END:VALARM",
            "END:VEVENT",
            "END:VCALENDAR",
        ])
        events = mod.parse_vevents(ics, "work")
        assert len(events) == 1, f"expected 1 event, got {events}"
        assert events[0]["title"] == "Design Review", f"VALARM overwrote title: {events[0]}"

        # URL validation: reject non-loopback http:// and non-http(s) schemes
        for bad_url in ("http://cal.example.org/alice/", "file:///etc/passwd", "ftp://cal.example.org/"):
            try:
                mod.validate_url(bad_url)
                raise AssertionError(f"expected ValueError for {bad_url}")
            except ValueError:
                pass
        mod.validate_url("https://cal.example.org/alice/")
        mod.validate_url("http://localhost:5232/alice/")
        mod.validate_url("http://127.0.0.1:5232/alice/")
        mod.validate_url("http://[::1]:5232/alice/")
        mod.validate_url("http://cal.example.org/alice/", allow_insecure_http=True)

        # Redirect handler: strip Authorization cross-origin and reject https->http downgrade
        import urllib.request
        handler = mod._SafeRedirectHandler(allow_insecure_http=False)
        req = urllib.request.Request("https://cal.example.org/a", headers={"Authorization": "Basic abc"})
        redirected = handler.redirect_request(req, None, 302, "Found", {}, "https://other.example.org/b")
        assert redirected is not None
        assert "authorization" not in {k.lower() for k in redirected.headers}
        assert "authorization" not in {k.lower() for k in redirected.unredirected_hdrs}
        try:
            handler.redirect_request(req, None, 302, "Found", {}, "http://cal.example.org/b")
            raise AssertionError("expected ValueError for https->http downgrade")
        except ValueError:
            pass

        # XML safety: reject DOCTYPE, ENTITY, UTF-16 DOCTYPE, and oversized responses
        good_xml = (
            '<?xml version="1.0" encoding="utf-8"?>'
            '<D:multistatus xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">'
            '<D:response><D:propstat><D:prop><C:calendar-data>' + ics + '</C:calendar-data></D:prop></D:propstat></D:response>'
            '</D:multistatus>'
        ).encode("utf-8")
        assert len(mod.parse_caldav_xml(good_xml, "work")) == 1
        for bad_xml in (
            b'<!DOCTYPE foo [<!ENTITY xxe "boom">]><r/>',
            b'<?xml version="1.0"?><!ENTITY x "y"><r/>',
            '<?xml version="1.0" encoding="utf-16"?><!DOCTYPE foo><r/>'.encode("utf-16"),
            b"x" * (mod.MAX_RESPONSE_BYTES + 1),
        ):
            try:
                mod.parse_caldav_xml(bad_xml, "work")
                raise AssertionError(f"expected ValueError for bad xml len={len(bad_xml)}")
            except ValueError:
                pass
        PY
        touch "$out"
      '';

  recorder-run =
    pkgs.runCommand "pale-flint-recorder-run-test"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
        ];
      }
      ''
        set -euo pipefail
        mkdir -p "$TMPDIR/mocks" "$TMPDIR/runtime" "$TMPDIR/out"
        cat > "$TMPDIR/mocks/gpu-screen-recorder" <<'EOF'
        #!/bin/sh
        exit 1
        EOF
        chmod 0755 "$TMPDIR/mocks/gpu-screen-recorder"

        export PATH="$TMPDIR/mocks:$PATH"
        export XDG_RUNTIME_DIR="$TMPDIR/runtime"
        if bash "${self}/helpers/recorder-run" start focused hevc "$TMPDIR/out" >"$TMPDIR/rec.out" 2>"$TMPDIR/rec.err"; then
          echo "FAIL: expected recorder-run to fail when gpu-screen-recorder exits immediately" >&2
          exit 1
        fi
        [ ! -e "$XDG_RUNTIME_DIR/pale-flint/recorder.pid" ]
        [ ! -e "$XDG_RUNTIME_DIR/pale-flint/recorder.out" ]
        grep -q 'exited immediately' "$TMPDIR/rec.err"
        touch "$out"
      '';

  screenshot-run =
    pkgs.runCommand "pale-flint-screenshot-run-test"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.gnugrep
        ];
      }
      ''
        set -euo pipefail
        mkdir -p "$TMPDIR/mocks"
        touch "$TMPDIR/shot.png"
        cat > "$TMPDIR/mocks/satty" <<'EOF'
        #!/bin/sh
        printf 'satty %s\n' "$*" > "$MOCK_ANNOT_LOG"
        EOF
        cat > "$TMPDIR/mocks/swappy" <<'EOF'
        #!/bin/sh
        printf 'swappy %s\n' "$*" > "$MOCK_ANNOT_LOG"
        EOF
        chmod 0755 "$TMPDIR/mocks/satty" "$TMPDIR/mocks/swappy"

        export PATH="$TMPDIR/mocks:$PATH"
        export MOCK_ANNOT_LOG="$TMPDIR/annot.log"

        out_swappy="$(bash "${self}/helpers/screenshot-run" annotate-file "$TMPDIR/shot.png" swappy)"
        [ "$out_swappy" = "$TMPDIR/shot.png" ]
        grep -q "^swappy -f $TMPDIR/shot.png -o $TMPDIR/shot.png$" "$MOCK_ANNOT_LOG"

        out_satty="$(bash "${self}/helpers/screenshot-run" annotate-file "$TMPDIR/shot.png" satty)"
        [ "$out_satty" = "$TMPDIR/shot.png" ]
        grep -q "^satty --filename $TMPDIR/shot.png --output-filename $TMPDIR/shot.png" "$MOCK_ANNOT_LOG"

        touch "$out"
      '';

  sensor-watch =
    let
      pkg = self.packages.${system}.default;
    in
    pkgs.runCommand "pale-flint-sensor-watch-test"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.python3
          pkgs.shellcheck
        ];
      }
      ''
        set -euo pipefail

        # 1. Static lint with shellcheck
        shellcheck "${self}/helpers/sensor-watch"

        mkdir -p "$TMPDIR/mocks-steiner" "$TMPDIR/mocks-iio"
        bin="${pkg}/bin/pale-flint-sensor-watch"
        [ -x "$bin" ]

        # 2. Mock steinerctl (PTY check, initial status + streamed changes + dedup + SIGTERM cleanup)
        cat > "$TMPDIR/mocks-steiner/steinerctl" <<EOF
        #!${pkgs.python3}/bin/python3
        import os
        import signal
        import sys
        import time

        args = sys.argv[1:]
        if args == ["status"]:
            if os.environ.get("MOCK_STEINER_FAIL") == "1":
                sys.exit(1)
            print("Sensor=accel Active=true")
            print("Brightness=75 Orientation=normal")
            sys.exit(0)

        if args == ["watch", "orientation"]:
            term_marker = os.environ.get("MOCK_TERM_MARKER", "")
            pid_file = os.environ.get("MOCK_PID_FILE", "")
            if pid_file:
                with open(pid_file, "w", encoding="utf-8") as fh:
                    fh.write(str(os.getpid()))
            if not sys.stdout.isatty():
                sys.stderr.write("ERROR: expected PTY stdout\n")
                sys.exit(42)

            def on_term(_signum, _frame):
                if term_marker:
                    with open(term_marker, "w", encoding="utf-8") as fh:
                        fh.write("terminated\n")
                sys.exit(0)

            signal.signal(signal.SIGTERM, on_term)
            # Duplicate of initial status (must be deduplicated)
            print("Orientation=normal")
            print("Orientation=right-up Brightness=50")
            print("Brightness=55")
            print("Orientation=bottom-up")
            print("Orientation=left-up")
            # Intentionally do NOT call sys.stdout.flush() to rely on PTY line buffering
            while True:
                time.sleep(0.05)

        sys.exit(2)
        EOF
        chmod 0755 "$TMPDIR/mocks-steiner/steinerctl"

        # 3. Mock monitor-sensor for iio-sensor-proxy fallback
        printf '#!%s\n' "${pkgs.bash}/bin/bash" > "$TMPDIR/mocks-iio/monitor-sensor"
        cat >> "$TMPDIR/mocks-iio/monitor-sensor" <<'EOF'
        if [ "''${1:-}" != "--accel" ]; then
          echo "unexpected monitor-sensor args: $*" >&2
          exit 99
        fi
        printf '    Waiting for iio-sensor-proxy to appear\n'
        printf '+++ iio-sensor-proxy appeared\n'
        printf '=== Has accelerometer (orientation: right-up)\n'
        printf '    Accelerometer orientation changed: left-up\n'
        EOF
        chmod 0755 "$TMPDIR/mocks-iio/monitor-sensor"

        # Test A: steinerctl PTY streaming, dedup, and SIGTERM child propagation
        export MOCK_TERM_MARKER="$TMPDIR/steiner.terminated"
        export MOCK_PID_FILE="$TMPDIR/steiner.pid"
        out_log="$TMPDIR/steiner.out"
        : > "$out_log"
        rm -f "$MOCK_TERM_MARKER" "$MOCK_PID_FILE"

        PATH="$TMPDIR/mocks-steiner:$PATH" "$bin" >"$out_log" 2>"$TMPDIR/steiner.err" &
        watcher_pid=$!

        expected_steiner="$(printf '{"orientation":"normal"}\n{"orientation":"right-up"}\n{"orientation":"bottom-up"}\n{"orientation":"left-up"}')"
        ready=0
        for _ in $(seq 1 100); do
          if [ "$(wc -l < "$out_log")" -ge 4 ]; then
            ready=1
            break
          fi
          if ! kill -0 "$watcher_pid" 2>/dev/null; then
            break
          fi
          sleep 0.05
        done

        if [ "$ready" -ne 1 ]; then
          echo "FAIL [steiner-ready]: did not receive 4 orientation lines in time" >&2
          cat "$out_log" >&2 || true
          cat "$TMPDIR/steiner.err" >&2 || true
          kill "$watcher_pid" 2>/dev/null || true
          wait "$watcher_pid" 2>/dev/null || true
          exit 1
        fi

        actual_steiner="$(cat "$out_log")"
        if [ "$actual_steiner" != "$expected_steiner" ]; then
          echo "FAIL [steiner-output]: expected:" >&2
          printf '%s\n' "$expected_steiner" >&2
          echo "actual:" >&2
          printf '%s\n' "$actual_steiner" >&2
          kill "$watcher_pid" 2>/dev/null || true
          wait "$watcher_pid" 2>/dev/null || true
          exit 1
        fi

        kill -TERM "$watcher_pid"
        wait "$watcher_pid"

        for _ in $(seq 1 40); do
          if [ -f "$MOCK_TERM_MARKER" ]; then
            break
          fi
          sleep 0.05
        done
        if [ ! -f "$MOCK_TERM_MARKER" ]; then
          echo "FAIL [steiner-sigterm]: mock steinerctl did not receive SIGTERM" >&2
          exit 1
        fi
        if [ -f "$MOCK_PID_FILE" ]; then
          child_pid="$(cat "$MOCK_PID_FILE")"
          if kill -0 "$child_pid" 2>/dev/null; then
            echo "FAIL [steiner-sigterm]: mock steinerctl PID $child_pid still alive" >&2
            exit 1
          fi
        fi

        # Test B: fallback to monitor-sensor when steinerctl status fails
        # (Run unwrapped helper so mock monitor-sensor is not shadowed by wrapProgram's iio-sensor-proxy PATH prefix.)
        actual_fallback="$(MOCK_STEINER_FAIL=1 PATH="$TMPDIR/mocks-steiner:$TMPDIR/mocks-iio:$PATH" bash "${self}/helpers/sensor-watch")"
        expected_fallback="$(printf '{"orientation":"right-up"}\n{"orientation":"left-up"}')"
        if [ "$actual_fallback" != "$expected_fallback" ]; then
          echo "FAIL [fallback-iio]: expected:" >&2
          printf '%s\n' "$expected_fallback" >&2
          echo "actual:" >&2
          printf '%s\n' "$actual_fallback" >&2
          exit 1
        fi

        touch "$out"
      '';

  network-nmcli-script =
    pkgs.runCommand "pale-flint-network-nmcli-script-test"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.python3
        ];
      }
      ''
        set -euo pipefail
        export HOME="$TMPDIR"
        export XDG_RUNTIME_DIR="$TMPDIR/run"
        mkdir -p "$XDG_RUNTIME_DIR" "$TMPDIR/mocks"
        chmod 0700 "$XDG_RUNTIME_DIR"

        cat > "$TMPDIR/mocks/nmcli" <<'EOF'
        #!/bin/sh
        if [ "''${1:-}" = "connection" ] && [ "''${2:-}" = "up" ]; then
          prev=""
          pf=""
          for arg in "$@"; do
            if [ "$prev" = "passwd-file" ]; then
              pf="$arg"
            fi
            prev="$arg"
          done
          if [ -z "$pf" ] || [ ! -f "$pf" ]; then
            echo "missing passwd-file" >&2
            exit 99
          fi
          mode="$(stat -c '%a' "$pf")"
          [ "$mode" = "600" ] || { echo "bad mode $mode" >&2; exit 98; }
          printf '%s' "$pf" > "$MOCK_PF_PATH_FILE"
          cat "$pf" > "$MOCK_PF_COPY"
          printf 'nmcli %s\n' "$*" >> "$MOCK_NMCLI_LOG"
          exit "''${MOCK_NMCLI_UP_RC:-0}"
        fi
        printf 'nmcli %s\n' "$*" >> "$MOCK_NMCLI_LOG"
        exit 0
        EOF
        chmod 0755 "$TMPDIR/mocks/nmcli"

        python3 - "${self}/shell/core/NetworkListModel.js" "$TMPDIR/run-test.sh" <<'PY'
        import json, re, sys
        src = open(sys.argv[1], "r", encoding="utf-8").read()
        m = re.search(r"var script = (\[.*?\])\.join\(\"\\n\"\);", src, re.S)
        assert m, "could not locate buildConnectArgv script array"
        lines = json.loads(m.group(1))
        open(sys.argv[2], "w", encoding="utf-8").write("\n".join(lines) + "\n")
        PY

        export PATH="$TMPDIR/mocks:$PATH"
        export MOCK_NMCLI_LOG="$TMPDIR/nmcli.log"
        export MOCK_PF_PATH_FILE="$TMPDIR/pf.path"
        export MOCK_PF_COPY="$TMPDIR/pf.copy"
        secret='my$super-secret;pw'

        # Success case
        : > "$MOCK_NMCLI_LOG"
        printf '%s\n' "$secret" | sh "$TMPDIR/run-test.sh" "-weird;ssid" "1" "wpa-psk"
        ! grep -qF "$secret" "$MOCK_NMCLI_LOG"
        [ "$(cat "$MOCK_PF_COPY")" = "802-11-wireless-security.psk:$secret" ]
        [ ! -e "$(cat "$MOCK_PF_PATH_FILE")" ]

        # Failure case still cleans up passwd-file immediately
        : > "$MOCK_NMCLI_LOG"
        if printf '%s\n' "$secret" | MOCK_NMCLI_UP_RC=1 sh "$TMPDIR/run-test.sh" "CafeNet" "0" "sae"; then
          exit 1
        fi
        ! grep -qF "$secret" "$MOCK_NMCLI_LOG"
        [ ! -e "$(cat "$MOCK_PF_PATH_FILE")" ]

        touch "$out"
      '';

  hyprland-formats =
    let
      hmHyprStub =
        { lib, ... }:
        {
          options = {
            assertions = lib.mkOption {
              type = lib.types.listOf (lib.types.attrsOf lib.types.anything);
              default = [ ];
            };
            wayland.windowManager.hyprland = {
              enable = lib.mkEnableOption "Hyprland";
              extraConfig = lib.mkOption {
                type = lib.types.lines;
                default = "";
              };
            };
          };
        };
      evalWithHmHypr =
        userModule:
        lib.evalModules {
          specialArgs = {
            inherit pkgs;
          };
          modules = [
            hmStubModule
            hmHyprStub
            self.homeManagerModules.default
            userModule
          ];
        };

      bothDefaultHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
          hyprland.enable = true;
        };
      };
      confOnlyHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "desktop";
          hyprland = {
            enable = true;
            format = "conf";
          };
        };
      };
      luaOnlyHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
          hyprland = {
            enable = true;
            format = "lua";
          };
        };
      };
      autoWireOnHm = evalWithHmHypr {
        wayland.windowManager.hyprland = {
          enable = true;
          extraConfig = "general { gaps_in = 6 }";
        };
        programs.pale-flint = {
          enable = true;
          profile = "desktop";
          hyprland = {
            enable = true;
            format = "conf";
            autoWire = true;
          };
        };
      };
      autoWireOffHm = evalWithHmHypr {
        wayland.windowManager.hyprland = {
          enable = true;
          extraConfig = "general { gaps_in = 6 }";
        };
        programs.pale-flint = {
          enable = true;
          profile = "desktop";
          hyprland = {
            enable = true;
            format = "both";
            autoWire = false;
          };
        };
      };
      autoWireHyprDisabledHm = evalWithHmHypr {
        wayland.windowManager.hyprland = {
          enable = false;
          extraConfig = "";
        };
        programs.pale-flint = {
          enable = true;
          profile = "desktop";
          hyprland = {
            enable = true;
            format = "both";
            autoWire = true;
          };
        };
      };
      autoWireLuaOnlyHm = evalWithHmHypr {
        wayland.windowManager.hyprland.enable = true;
        programs.pale-flint = {
          enable = true;
          profile = "desktop";
          hyprland = {
            enable = true;
            format = "lua";
            autoWire = true;
          };
        };
      };
    in
    assert bothDefaultHm.config.programs.pale-flint.hyprland.format == "both";
    assert bothDefaultHm.config.programs.pale-flint.hyprland.autoWire == false;
    assert bothDefaultHm.config.xdg.configFile ? "pale-flint/hyprland.lua";
    assert bothDefaultHm.config.xdg.configFile ? "pale-flint/hyprland.conf";
    assert confOnlyHm.config.xdg.configFile ? "pale-flint/hyprland.conf";
    assert !(confOnlyHm.config.xdg.configFile ? "pale-flint/hyprland.lua");
    assert luaOnlyHm.config.xdg.configFile ? "pale-flint/hyprland.lua";
    assert !(luaOnlyHm.config.xdg.configFile ? "pale-flint/hyprland.conf");
    assert lib.hasInfix "general { gaps_in = 6 }"
      autoWireOnHm.config.wayland.windowManager.hyprland.extraConfig;
    assert lib.hasInfix "source = ~/.config/pale-flint/hyprland.conf"
      autoWireOnHm.config.wayland.windowManager.hyprland.extraConfig;
    assert
      !(lib.hasInfix "source = ~/.config/pale-flint/hyprland.conf" autoWireOffHm.config.wayland.windowManager.hyprland.extraConfig);
    assert
      !(lib.hasInfix "source = ~/.config/pale-flint/hyprland.conf" autoWireHyprDisabledHm.config.wayland.windowManager.hyprland.extraConfig);
    assert lib.any (a: !a.assertion) autoWireLuaOnlyHm.config.assertions;
    pkgs.runCommand "pale-flint-hyprland-formats"
      {
        nativeBuildInputs = [ pkgs.lua5_5 ];
        bothLua = bothDefaultHm.config.xdg.configFile."pale-flint/hyprland.lua".text;
        bothConf = bothDefaultHm.config.xdg.configFile."pale-flint/hyprland.conf".text;
        desktopConf = confOnlyHm.config.xdg.configFile."pale-flint/hyprland.conf".text;
        passAsFile = [
          "bothLua"
          "bothConf"
          "desktopConf"
        ];
      }
      ''
        set -euo pipefail
        luac -p "$bothLuaPath"

        grep -q '^bind = SUPER, SPACE, exec, .*/pale-flint-ctl launcher open apps$' "$bothConfPath"
        grep -q '^bindl = SUPER, L, exec, .*/pale-flint-ctl session lock$' "$bothConfPath"
        grep -q '^bindr = , SUPER_L, exec, .*/pale-flint-ctl switcher confirm$' "$bothConfPath"
        grep -q '^bind = SUPER, F, exec, .*/pale-flint-ctl window maximize$' "$bothConfPath"
        grep -q '^bind = SUPER, R, exec, .*/pale-flint-ctl window float$' "$bothConfPath"
        grep -q '^bind = SUPER, S, exec, .*/pale-flint-ctl window split$' "$bothConfPath"
        grep -q '^bind = SUPER, Backslash, exec, .*/pale-flint-ctl slideover toggle$' "$bothConfPath"
        grep -q '^bind = SUPER ALT, R, exec, .*/pale-flint-ctl recorder toggle$' "$bothConfPath"
        grep -q '^plugin {$' "$bothConfPath"
        grep -q 'touch_gestures {' "$bothConfPath"
        grep -q 'hyprgrass-bind = , edge:l:r, exec,' "$bothConfPath"
        grep -q '^windowrule = float 1, match:class ' "$bothConfPath"
        grep -q '^windowrule = float 1, pin 1, match:title \^(Picture-in-Picture|ピクチャーインピクチャー)\$$' "$bothConfPath"
        ! grep -q 'hl\.' "$bothConfPath"

        ! grep -q 'plugin {' "$desktopConfPath"
        ! grep -q 'touch_gestures' "$desktopConfPath"
        ! grep -q 'hyprgrass-bind' "$desktopConfPath"
        grep -q '^windowrule = float 1, match:class ' "$desktopConfPath"

        grep -q '^bind = SUPER, SLASH, exec, .*/pale-flint-ctl panel toggle help$' "$bothConfPath"
        grep -q '{ "SUPER + SLASH", M.ctl .. " panel toggle help" }' "$bothLuaPath"

        touch "$out"
      '';

  wave-pf3-polish =
    let
      overlayPkgs = self.overlays.default pkgs pkgs;
      tooOldQsRes = builtins.tryEval (
        pkgs.callPackage ./package.nix {
          quickshell = pkgs.quickshell // {
            version = "0.3.1";
          };
        }
      );
      minQsRes = builtins.tryEval (
        (pkgs.callPackage ./package.nix {
          quickshell = pkgs.quickshell // {
            version = "0.3.2";
          };
        }).drvPath
      );
      localeEnHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "desktop";
          shell.locale = "en";
        };
      };
      localeJaHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "desktop";
          shell.locale = "ja";
        };
      };
      localeAutoHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "desktop";
        };
      };
      pfPkg = self.packages.${system}.default;
    in
    assert overlayPkgs ? pale-flint;
    assert overlayPkgs ? pale-flint-greeter;
    assert overlayPkgs ? pale-flint-session;
    assert !tooOldQsRes.success;
    assert minQsRes.success;
    pkgs.runCommand "pale-flint-wave-pf3-polish"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.gnumake
          pkgs.gnugrep
          pkgs.jq
        ];
        localeEnPath = localeEnHm.config.xdg.configFile."pale-flint/config.json".source;
        localeJaPath = localeJaHm.config.xdg.configFile."pale-flint/config.json".source;
        localeAutoPath = localeAutoHm.config.xdg.configFile."pale-flint/config.json".source;
      }
      ''
        set -euo pipefail

        # 1. Fontconfig includes nerd-fonts.inconsolata, symbols-only, and XDG user fonts.
        fc="${pfPkg}/share/pale-flint/fonts.conf"
        grep -q '<dir prefix="xdg">fonts</dir>' "$fc"
        grep -q 'nerd-fonts-symbols-only' "$fc"
        grep -q 'nerd-fonts-inconsolata' "$fc"

        # 2. Wrapper preserves pre-wrapper FONTCONFIG_FILE before setting default.
        wrap="${pfPkg}/bin/pale-flint"
        grep -q 'PALE_FLINT_FONTCONFIG_SAVED' "$wrap"
        grep -q 'PALE_FLINT_ORIG_FONTCONFIG_FILE' "$wrap"
        grep -q 'PALE_FLINT_ORIG_FONTCONFIG_UNSET' "$wrap"
        saved_line="$(grep -n 'PALE_FLINT_FONTCONFIG_SAVED' "$wrap" | head -n 1 | cut -d: -f1)"
        fc_line="$(grep -n 'FONTCONFIG_FILE=.*fonts.conf' "$wrap" | head -n 1 | cut -d: -f1)"
        test -n "$saved_line" && test -n "$fc_line" && test "$saved_line" -lt "$fc_line"

        # 3. shell.locale emits properly in HM config.json.
        jq -e '.shell.locale == "en"' "$localeEnPath" >/dev/null
        jq -e '.shell.locale == "ja"' "$localeJaPath" >/dev/null
        jq -e '.shell.locale == "auto"' "$localeAutoPath" >/dev/null

        # 4. pale-flint-ctl resilient instance discovery (mock qs).
        mkdir -p "$TMPDIR/mockbin"
        cat > "$TMPDIR/mockbin/qs" <<'MOCK'
        #!${pkgs.bash}/bin/bash
        set -euo pipefail
        if [[ "''${1:-}" == "list" ]]; then
          printf '%s\n' "''${MOCK_QS_LIST:-[]}"
          exit 0
        fi
        printf 'QS_ARGS:%s\n' "$*"
        MOCK
        chmod +x "$TMPDIR/mockbin/qs"

        ctl="${self}/bin/pale-flint-ctl"

        # 4a. Explicit PALE_FLINT_QS_CONFIG wins.
        res="$(PATH="$TMPDIR/mockbin:$PATH" PALE_FLINT_QS_CONFIG=custom PALE_FLINT_QS_PATH=/nix/store/new/share/pale-flint/shell/shell.qml bash "$ctl" panel toggle help)"
        [[ "$res" == "QS_ARGS:-c custom ipc call -- panel toggle help" ]]

        # 4b. Store-path drift falls back to running older pale-flint instance (ignoring greeter.qml).
        drift_json='[{"id":"greeter99","config_path":"/nix/store/old/share/pale-flint/shell/greeter.qml"},{"id":"old123","config_path":"/nix/store/old/share/pale-flint/shell/shell.qml"}]'
        mkdir -p "$TMPDIR/mockbin2"
        cat > "$TMPDIR/mockbin2/qs" <<'MOCK2'
        #!${pkgs.bash}/bin/bash
        set -euo pipefail
        if [[ "$1" == "list" && "$2" == "-p" ]]; then printf '%s\n' "''${MOCK_QS_EXACT:-[]}"; exit 0; fi
        if [[ "$1" == "list" && "$2" == "-a" ]]; then printf '%s\n' "''${MOCK_QS_ALL:-[]}"; exit 0; fi
        if [[ "$1" == "list" && "$2" == "-c" ]]; then printf '%s\n' "''${MOCK_QS_CFG:-[]}"; exit 0; fi
        printf 'QS_ARGS:%s\n' "$*"
        MOCK2
        chmod +x "$TMPDIR/mockbin2/qs"

        res="$(PATH="$TMPDIR/mockbin2:$PATH" MOCK_QS_EXACT='[{"id":"exact1"}]' MOCK_QS_ALL="$drift_json" PALE_FLINT_QS_PATH=/nix/store/new/share/pale-flint/shell/shell.qml bash "$ctl" panel toggle help)"
        [[ "$res" == "QS_ARGS:-p /nix/store/new/share/pale-flint/shell/shell.qml ipc call -- panel toggle help" ]]

        res="$(PATH="$TMPDIR/mockbin2:$PATH" MOCK_QS_EXACT='[]' MOCK_QS_ALL="$drift_json" PALE_FLINT_QS_PATH=/nix/store/new/share/pale-flint/shell/shell.qml bash "$ctl" panel toggle help)"
        [[ "$res" == "QS_ARGS:ipc -i old123 call -- panel toggle help" ]]

        dev_json='[{"id":"dev456","config_path":"/home/alice/work/shell/shell.qml"}]'
        res="$(PATH="$TMPDIR/mockbin2:$PATH" MOCK_QS_EXACT='[]' MOCK_QS_ALL="$dev_json" PALE_FLINT_QS_PATH=/nix/store/new/share/pale-flint/shell/shell.qml bash "$ctl" panel toggle help)"
        [[ "$res" == "QS_ARGS:ipc -i dev456 call -- panel toggle help" ]]

        res="$(PATH="$TMPDIR/mockbin2:$PATH" MOCK_QS_EXACT='[]' MOCK_QS_ALL='[]' MOCK_QS_CFG='[{"id":"cfg789"}]' PALE_FLINT_QS_PATH=/nix/store/new/share/pale-flint/shell/shell.qml bash "$ctl" panel toggle help)"
        [[ "$res" == "QS_ARGS:-c pale-flint ipc call -- panel toggle help" ]]

        res="$(PATH="$TMPDIR/mockbin2:$PATH" MOCK_QS_EXACT='[]' MOCK_QS_ALL='[]' MOCK_QS_CFG='[]' PALE_FLINT_QS_PATH=/nix/store/new/share/pale-flint/shell/shell.qml bash "$ctl" panel toggle help)"
        [[ "$res" == "QS_ARGS:-p /nix/store/new/share/pale-flint/shell/shell.qml ipc call -- panel toggle help" ]]

        # 4c. Regression: 'show' actions must be passed after '--' so qs does not hijack them as 'qs ipc show'.
        res="$(PATH="$TMPDIR/mockbin:$PATH" PALE_FLINT_QS_CONFIG=custom bash "$ctl" home show)"
        [[ "$res" == "QS_ARGS:-c custom ipc call -- home show" ]]

        res="$(PATH="$TMPDIR/mockbin2:$PATH" MOCK_QS_EXACT='[{"id":"exact1"}]' PALE_FLINT_QS_PATH=/nix/store/new/share/pale-flint/shell/shell.qml bash "$ctl" home show)"
        [[ "$res" == "QS_ARGS:-p /nix/store/new/share/pale-flint/shell/shell.qml ipc call -- home show" ]]

        res="$(PATH="$TMPDIR/mockbin2:$PATH" MOCK_QS_EXACT='[]' MOCK_QS_ALL="$drift_json" PALE_FLINT_QS_PATH=/nix/store/new/share/pale-flint/shell/shell.qml bash "$ctl" home show)"
        [[ "$res" == "QS_ARGS:ipc -i old123 call -- home show" ]]

        res="$(PATH="$TMPDIR/mockbin2:$PATH" MOCK_QS_EXACT='[]' MOCK_QS_ALL='[]' MOCK_QS_CFG='[]' bash "$ctl" home show)"
        [[ "$res" == "QS_ARGS:-c pale-flint ipc call -- home show" ]]

        # 5. Non-Nix Makefile install & uninstall smoke check.
        stage="$TMPDIR/stage"
        make -C "${self}" install PREFIX=/usr/local DESTDIR="$stage"
        test -x "$stage/usr/local/bin/pale-flint"
        test -x "$stage/usr/local/bin/pale-flint-greeter-ui"
        test -x "$stage/usr/local/bin/pale-flint-ctl"
        test -x "$stage/usr/local/bin/pale-flint-clipboard-daemon"
        test -x "$stage/usr/local/bin/pale-flint-power-toggle"
        test -f "$stage/usr/local/share/pale-flint/shell/shell.qml"
        test -f "$stage/usr/local/share/pale-flint/shell/surfaces/CheatSheetOverlay.qml"
        test -f "$stage/usr/local/share/applications/cc.attodao.PaleFlint.Settings.desktop"
        test -f "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Settings.svg"
        make -C "${self}" uninstall PREFIX=/usr/local DESTDIR="$stage"
        test ! -e "$stage/usr/local/bin/pale-flint"
        test ! -e "$stage/usr/local/bin/pale-flint-ctl"
        test ! -e "$stage/usr/local/share/pale-flint"
        test ! -e "$stage/usr/local/share/applications/cc.attodao.PaleFlint.Settings.desktop"

        touch "$out"
      '';

  wave-pf4 =
    let
      fakeFutabaPkg = pkgs.runCommand "fake-futaba-plugin" { } ''
        mkdir -p "$out/lib/hyprland/plugins"
        touch "$out/lib/hyprland/plugins/libfutaba.so"
      '';
      defaultSyncHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
        };
      };
      boolFalseSyncHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "desktop";
          theme.syncFutaba = false;
        };
      };
      futabaWiredHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
          tablet.osk = {
            backend = "auto";
            futabaPackage = fakeFutabaPkg;
          };
          hyprland = {
            enable = true;
            format = "both";
          };
        };
      };
      futabaCustomOskHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
          tablet.osk = {
            backend = "futaba";
            futabaPackage = fakeFutabaPkg;
            autoShow = false;
            hideDelayMs = 400;
          };
          hyprland = {
            enable = true;
            format = "both";
          };
        };
      };
      waydroidHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
          tablet.android = {
            enable = true;
            provider = "waydroid";
            multiWindows = false;
            displayPreset = "performance";
            displayWidth = 1024;
            displayHeight = 768;
            autoStartOnLaunch = false;
          };
        };
      };
      waydroidDefaultHm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
          tablet.android.enable = true;
        };
      };
    in
    pkgs.runCommand "pale-flint-wave-pf4-test"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.jq
          pkgs.lua5_5
          pkgs.shellcheck
          pkgs.gnugrep
        ];
        defaultCfg = defaultSyncHm.config.xdg.configFile."pale-flint/config.json".source;
        boolFalseCfg = boolFalseSyncHm.config.xdg.configFile."pale-flint/config.json".source;
        futabaCfg = futabaWiredHm.config.xdg.configFile."pale-flint/config.json".source;
        futabaConf = futabaWiredHm.config.xdg.configFile."pale-flint/hyprland.conf".text;
        futabaLua = futabaWiredHm.config.xdg.configFile."pale-flint/hyprland.lua".text;
        futabaCustomConf = futabaCustomOskHm.config.xdg.configFile."pale-flint/hyprland.conf".text;
        futabaCustomLua = futabaCustomOskHm.config.xdg.configFile."pale-flint/hyprland.lua".text;
        waydroidCfg = waydroidHm.config.xdg.configFile."pale-flint/config.json".source;
        waydroidDefaultCfg = waydroidDefaultHm.config.xdg.configFile."pale-flint/config.json".source;
        passAsFile = [
          "futabaConf"
          "futabaLua"
          "futabaCustomConf"
          "futabaCustomLua"
        ];
      }
      ''
        set -euo pipefail

        # 1. syncFutaba defaults to "auto" while accepting bool true/false.
        jq -e '.theme.syncFutaba == "auto" and .tablet.osk.backend == "auto" and .tablet.osk.futabaConfigured == false and .integrations.inhibitors.enabled == true' "$defaultCfg" > /dev/null
        jq -e '.theme.syncFutaba == false' "$boolFalseCfg" > /dev/null
        jq -e '.tablet.osk.futabaConfigured == true' "$futabaCfg" > /dev/null

        # 2. futabaPackage emits plugin load + Architectural Mineral defaults in both .conf and .lua.
        luac -p "$futabaLuaPath"
        grep -q 'plugin = .*/lib/hyprland/plugins/libfutaba\.so' "$futabaConfPath"
        grep -q 'blur = false' "$futabaConfPath"
        grep -q 'opacity = 1\.0' "$futabaConfPath"
        grep -q 'corner_style = chamfer' "$futabaConfPath"
        grep -q 'show_on_lock = false' "$futabaConfPath"
        grep -q 'auto_show = true' "$futabaConfPath"
        grep -q 'auto_hide_delay_ms = 250' "$futabaConfPath"
        grep -q 'edge_margin = 36' "$futabaConfPath"

        grep -q 'libfutaba\.so' "$futabaLuaPath"
        grep -q 'blur = false,' "$futabaLuaPath"
        grep -q 'opacity = 1\.0,' "$futabaLuaPath"
        grep -q 'corner_style = "chamfer",' "$futabaLuaPath"
        grep -q 'show_on_lock = false,' "$futabaLuaPath"
        grep -q 'auto_show = true,' "$futabaLuaPath"
        grep -q 'auto_hide_delay_ms = 250,' "$futabaLuaPath"
        grep -q 'edge_margin = 36,' "$futabaLuaPath"
        grep -q 'hl\.plugin\.load(M\.futaba_plugin)' "$futabaLuaPath"

        luac -p "$futabaCustomLuaPath"
        grep -q 'auto_show = false' "$futabaCustomConfPath"
        grep -q 'auto_hide_delay_ms = 400' "$futabaCustomConfPath"
        grep -q 'auto_show = false,' "$futabaCustomLuaPath"
        grep -q 'auto_hide_delay_ms = 400,' "$futabaCustomLuaPath"

        # 3. Android integration is Waydroid-native (tablet.android.*, no legacy tablet.droidloom).
        jq -e '.tablet.android.enable == true and .tablet.android.provider == "waydroid" and .tablet.android.unitName == "waydroid-container.service" and .tablet.android.multiWindows == false and .tablet.android.displayPreset == "performance" and .tablet.android.displayWidth == 1024 and .tablet.android.displayHeight == 768 and .tablet.android.autoStartOnLaunch == false and .tablet.android.showAndroidBadge == true and (.tablet | has("droidloom") | not)' "$waydroidCfg" > /dev/null
        jq -e '.tablet.android.enable == true and .tablet.android.provider == "waydroid" and .tablet.android.multiWindows == true and .tablet.android.displayPreset == "native" and .tablet.android.displayWidth == null and .tablet.android.displayHeight == null and .tablet.android.autoStartOnLaunch == true and (.tablet | has("droidloom") | not)' "$waydroidDefaultCfg" > /dev/null

        # 4. Headless Hyprland smoke script & osk-focus-watch syntax/lint + README accuracy.
        test -x "${self}/tests/headless/hyprland-smoke.sh"
        bash -n "${self}/tests/headless/hyprland-smoke.sh"
        bash -n "${self}/helpers/osk-focus-watch"
        shellcheck "${self}/tests/headless/hyprland-smoke.sh" "${self}/helpers/osk-focus-watch"
        grep -q '^export AQ_BACKEND=headless$' "${self}/tests/headless/hyprland-smoke.sh"
        grep -q '^export AQ_NO_MODIFIERS=1$' "${self}/tests/headless/hyprland-smoke.sh"
        grep -q 'PALE_FLINT_COMPOSITOR=hyprland' "${self}/tests/headless/hyprland-smoke.sh"
        grep -q 'WLR_BACKENDS=headless' "${self}/README.md"
        grep -q 'AQ_BACKEND=headless' "${self}/README.md"
        grep -q 'hyprland-smoke.sh' "${self}/README.md"
        grep -q 'futabaPackage' "${self}/README.md"
        grep -q 'make install' "${self}/README.md"

        touch "$out"
      '';

  wave-w1-atomic-state =
    let
      customW1Hm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
          tablet = {
            display.refreshRate = 120;
            power.powerProfile = "performance";
          };
        };
      };
      defaultW1Hm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
        };
      };
      execStartPre = defaultW1Hm.config.systemd.user.services.pale-flint.Service.ExecStartPre;
    in
    pkgs.runCommand "pale-flint-wave-w1-atomic-state"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.jq
          pkgs.python3
        ];
        defaultCfg = defaultW1Hm.config.xdg.configFile."pale-flint/config.json".source;
        customCfg = customW1Hm.config.xdg.configFile."pale-flint/config.json".source;
      }
      ''
        set -euo pipefail

        # 1. Verify HM options serialize cleanly in config.json.
        jq -e '.tablet.display.refreshRate == null and .tablet.power.powerProfile == null' "$defaultCfg" > /dev/null
        jq -e '.tablet.display.refreshRate == 120 and .tablet.power.powerProfile == "performance"' "$customCfg" > /dev/null

        # 2. Verify ExecStartPre creates $XDG_STATE_HOME/pale-flint (both unset fallback and explicit).
        home_fallback="$TMPDIR/home-fallback"
        mkdir -p "$home_fallback"
        env -u XDG_STATE_HOME HOME="$home_fallback" ${execStartPre}
        test -d "$home_fallback/.local/state/pale-flint"

        explicit_state="$TMPDIR/custom-xdg-state"
        env XDG_STATE_HOME="$explicit_state" HOME="$home_fallback" ${execStartPre}
        test -d "$explicit_state/pale-flint"

        # 3. Extract and execute the exact atomic writer command from shell/shell.qml into a non-existent directory.
        writer_cmd="$(python3 - "${self}/shell/shell.qml" <<'PY'
        import re, sys
        src = open(sys.argv[1], encoding="utf-8").read()
        m = re.search(r'configStateWriteProc\.command\s*=\s*\[\s*"sh",\s*"-c",\s*\n\s*"((?:[^"\\]|\\.)*)"', src)
        assert m, "configStateWriteProc atomic writer shell command not found in shell/shell.qml"
        cmd = m.group(1).replace('\\"', '"').replace('\\\\', '\\')
        print(cmd, end="")
        PY
        )"

        state_file="$TMPDIR/missing-parent/nested/state.json"
        payload1=$'{\n  "tablet": {\n    "display": {\n      "refreshRate": 120\n    },\n    "power": {\n      "powerProfile": "saver"\n    }\n  }\n}\n'
        sh -c "$writer_cmd" sh "$state_file" "$payload1"

        test -s "$state_file"
        test "$(stat -c '%a' "$state_file")" = "600"
        jq -e '.tablet.display.refreshRate == 120 and .tablet.power.powerProfile == "saver"' "$state_file" > /dev/null
        test "$(find "$(dirname "$state_file")" -maxdepth 1 -name '.state.json.*' | wc -l)" -eq 0

        # 4. Atomic overwrite keeps mode 600, updates payload cleanly, and leaves zero temp files.
        payload2=$'{\n  "tablet": {\n    "display": {\n      "refreshRate": 90\n    },\n    "power": {\n      "powerProfile": "performance"\n    }\n  }\n}\n'
        sh -c "$writer_cmd" sh "$state_file" "$payload2"

        test -s "$state_file"
        test "$(stat -c '%a' "$state_file")" = "600"
        jq -e '.tablet.display.refreshRate == 90 and .tablet.power.powerProfile == "performance"' "$state_file" > /dev/null
        test "$(find "$(dirname "$state_file")" -maxdepth 1 -name '.state.json.*' | wc -l)" -eq 0

        # 5. Simulated Nix config.json update leaves state.json intact and override wins on merge.
        nix_cfg="$TMPDIR/config.json"
        jq '.tablet.display.refreshRate = 60 | .tablet.power.powerProfile = "balanced"' "$defaultCfg" > "$nix_cfg"
        jq -e -s '(.[0] * .[1]) | .tablet.display.refreshRate == 90 and .tablet.power.powerProfile == "performance"' "$nix_cfg" "$state_file" > /dev/null

        touch "$out"
      '';

  wave-w2-nightlight =
    let
      pfPkg = self.packages.${system}.default;
      defaultW2Hm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
        };
      };
      customW2Hm = evalHm system {
        programs.pale-flint = {
          enable = true;
          profile = "tablet";
          nightlight = {
            enabled = true;
            force = true;
            dayTemp = 5200;
            nightTemp = 3400;
            nightStart = "19:30";
            nightEnd = "07:15";
          };
        };
      };
    in
    pkgs.runCommand "pale-flint-wave-w2-nightlight"
      {
        nativeBuildInputs = [
          pkgs.jq
          pkgs.gnugrep
        ];
        defaultCfg = defaultW2Hm.config.xdg.configFile."pale-flint/config.json".source;
        customCfg = customW2Hm.config.xdg.configFile."pale-flint/config.json".source;
      }
      ''
        set -euo pipefail

        # 1. Verify HM nightlight defaults emit force/nightStart/nightEnd.
        jq -e '
          .nightlight.enabled == false and
          .nightlight.force == false and
          .nightlight.dayTemp == 6500 and
          .nightlight.nightTemp == 4500 and
          .nightlight.nightStart == "18:00" and
          .nightlight.nightEnd == "06:00"
        ' "$defaultCfg" > /dev/null

        # 2. Verify custom HM nightlight options serialize cleanly.
        jq -e '
          .nightlight.enabled == true and
          .nightlight.force == true and
          .nightlight.dayTemp == 5200 and
          .nightlight.nightTemp == 3400 and
          .nightlight.nightStart == "19:30" and
          .nightlight.nightEnd == "07:15"
        ' "$customCfg" > /dev/null

        # 3. Verify hyprsunset is wrapped onto pale-flint's PATH.
        wrap="${pfPkg}/bin/pale-flint"
        test -x "$wrap"
        grep -qE "PATH=.*hyprsunset.*/bin" "$wrap"
        hs_bin="$(grep -oE "/nix/store/[^:[:space:]\"]*hyprsunset[^:[:space:]\"]*/bin" "$wrap" | head -n 1)"
        test -n "$hs_bin"
        test -x "$hs_bin/hyprsunset"

        touch "$out"
      '';

  wave-w3-wallpaper =
    let
      pfPkg = self.packages.${system}.default;
    in
    pkgs.runCommand "pale-flint-wave-w3-wallpaper"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.python3
          pkgs.gnugrep
          pkgs.coreutils
        ];
      }
      ''
        set -euo pipefail

        # 1. Helper source is executable, valid Python, and pure JS model has no Quickshell/QtQuick imports.
        test -x "${self}/helpers/pick-wallpaper"
        python3 - "${self}/helpers/pick-wallpaper" "$TMPDIR/pick-wallpaper.pyc" <<'PY'
        import py_compile, sys
        py_compile.compile(sys.argv[1], cfile=sys.argv[2], doraise=True)
        PY
        if grep -qE 'import Quickshell|import QtQuick|Array\.isArray\(' "${self}/shell/core/WallpaperModel.js"; then
          echo "ERROR: WallpaperModel.js must remain pure JS without Quickshell/QtQuick imports or Array.isArray" >&2
          exit 1
        fi

        # 2. Packaged wrapper exists, is executable, and wraps $out/bin + zenity + gdbus (glib) and findutils on pale-flint.
        picker="${pfPkg}/bin/pale-flint-pick-wallpaper"
        test -x "$picker"
        grep -qE "PATH=.*${pfPkg}/bin" "$picker"
        grep -qE "PATH=.*zenity.*/bin" "$picker"
        grep -qE "PATH=.*glib.*/bin" "$picker"
        pf_wrap="${pfPkg}/bin/pale-flint"
        grep -qE "PATH=.*findutils.*/bin" "$pf_wrap"

        # 2b. Primary backend prefers pale-flint-files --pick-file --filter image over zenity.
        mkdir -p "$TMPDIR/mock-bin"
        cat > "$TMPDIR/mock-bin/pale-flint-files" <<'EOF'
        #!${pkgs.bash}/bin/bash
        printf '%s\n' "$*" > "$TMPDIR/files-picker-args.txt"
        printf '/tmp/wallpapers/from-files.png\n'
        EOF
        chmod +x "$TMPDIR/mock-bin/pale-flint-files"
        got_files="$(PATH="$TMPDIR/mock-bin" TMPDIR="$TMPDIR" "${pkgs.python3}/bin/python3" "${self}/helpers/pick-wallpaper")"
        test "$got_files" = '/tmp/wallpapers/from-files.png'
        grep -q -- '--pick-file' "$TMPDIR/files-picker-args.txt"
        grep -q -- '--filter image' "$TMPDIR/files-picker-args.txt"

        # 3. Override test: local path with spaces, #, %, and Japanese characters.
        cat > "$TMPDIR/mock-local.sh" <<'EOF'
        #!${pkgs.bash}/bin/bash
        printf '/tmp/wallpapers/壁紙 テスト #1 100%%.png\n'
        EOF
        chmod +x "$TMPDIR/mock-local.sh"
        got_local="$(PALE_FLINT_WALLPAPER_PICKER_CMD="$TMPDIR/mock-local.sh" "$picker")"
        test "$got_local" = '/tmp/wallpapers/壁紙 テスト #1 100%.png'

        # 4. Override test: file:// URI is decoded to a local path with no file:// prefix.
        cat > "$TMPDIR/mock-uri.sh" <<'EOF'
        #!${pkgs.bash}/bin/bash
        printf 'file:///tmp/wallpapers/%%E5%%A3%%81%%E7%%B4%%99%%20%%231%%20100%%25.png\n'
        EOF
        chmod +x "$TMPDIR/mock-uri.sh"
        got_uri="$(PALE_FLINT_WALLPAPER_PICKER_CMD="$TMPDIR/mock-uri.sh" "$picker")"
        test "$got_uri" = '/tmp/wallpapers/壁紙 #1 100%.png'

        # 5. Override test: cancel (exit 1) and empty stdout (exit 0) both exit 1 with no stdout.
        cat > "$TMPDIR/mock-cancel.sh" <<'EOF'
        #!${pkgs.bash}/bin/bash
        exit 1
        EOF
        chmod +x "$TMPDIR/mock-cancel.sh"
        set +e
        cancel_out="$(PALE_FLINT_WALLPAPER_PICKER_CMD="$TMPDIR/mock-cancel.sh" "$picker")"
        cancel_rc=$?
        set -e
        test "$cancel_rc" -eq 1
        test -z "$cancel_out"

        cat > "$TMPDIR/mock-empty.sh" <<'EOF'
        #!${pkgs.bash}/bin/bash
        exit 0
        EOF
        chmod +x "$TMPDIR/mock-empty.sh"
        set +e
        empty_out="$(PALE_FLINT_WALLPAPER_PICKER_CMD="$TMPDIR/mock-empty.sh" "$picker")"
        empty_rc=$?
        set -e
        test "$empty_rc" -eq 1
        test -z "$empty_out"

        # 6. Missing backend exits 127 with a diagnostic on stderr.
        set +e
        err_out="$(env -i PATH="" "${pkgs.python3}/bin/python3" "${self}/helpers/pick-wallpaper" 2>&1 >/dev/null)"
        miss_rc=$?
        set -e
        test "$miss_rc" -eq 127
        test -n "$err_out"

        touch "$out"
      '';

  wave-m1-sysmon-helpers =
    pkgs.runCommand "pale-flint-wave-m1-sysmon-helpers"
      {
        nativeBuildInputs = [
          pkgs.python3
          pkgs.gnugrep
          pkgs.coreutils
        ];
      }
      ''
        set -euo pipefail

        # 1. Helpers are executable and pass py_compile.
        test -x "${self}/helpers/sysmon-probe"
        test -x "${self}/helpers/sysmon-cleanup"
        python3 - "${self}/helpers/sysmon-probe" "$TMPDIR/sysmon-probe.pyc" "${self}/helpers/sysmon-cleanup" "$TMPDIR/sysmon-cleanup.pyc" <<'PY'
        import py_compile, sys
        py_compile.compile(sys.argv[1], cfile=sys.argv[2], doraise=True)
        py_compile.compile(sys.argv[3], cfile=sys.argv[4], doraise=True)
        PY

        # 2. Pure JS model is registered in qmldir and has zero Quickshell/QtQuick imports or Array.isArray.
        grep -q '^SysmonAppModel 1\.0 SysmonAppModel\.js$' "${self}/shell/core/qmldir"
        if grep -qE 'import Quickshell|import QtQuick|Array\.isArray\(' "${self}/shell/core/SysmonAppModel.js"; then
          echo "ERROR: SysmonAppModel.js must remain pure JS without Quickshell/QtQuick imports or Array.isArray" >&2
          exit 1
        fi

        # 3. Run Python sandbox unit & security test suite.
        export PYTHONDONTWRITEBYTECODE=1
        python3 "${self}/tests/python/test_sysmon_helpers.py" -v

        touch "$out"
      '';

  wave-m2-sysmon-packaging =
    let
      pfPkg = self.packages.${system}.default;
    in
    pkgs.runCommand "pale-flint-wave-m2-sysmon-packaging"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.coreutils
          pkgs.gnumake
          pkgs.gnugrep
          pkgs.jq
        ];
      }
      ''
        set -euo pipefail

        # 1. Packaged Nix outputs ship pale-flint-sysmon, helpers, .desktop, and .svg.
        test -x "${pfPkg}/bin/pale-flint-sysmon"
        test -x "${pfPkg}/bin/pale-flint-sysmon-probe"
        test -x "${pfPkg}/bin/pale-flint-sysmon-cleanup"
        test -f "${pfPkg}/share/pale-flint/shell/sysmon.qml"
        test -f "${pfPkg}/share/applications/cc.attodao.PaleFlint.SystemMonitor.desktop"
        test -f "${pfPkg}/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.SystemMonitor.svg"
        grep -q '^Exec=pale-flint-ctl sysmon open$' "${pfPkg}/share/applications/cc.attodao.PaleFlint.SystemMonitor.desktop"
        grep -q '^StartupWMClass=cc\.attodao\.PaleFlint\.SystemMonitor$' "${pfPkg}/share/applications/cc.attodao.PaleFlint.SystemMonitor.desktop"

        # 2. pale-flint-ctl excludes /sysmon.qml from shell.qml discovery and routes sysmon IPC cleanly.
        mkdir -p "$TMPDIR/mockbin"
        cat > "$TMPDIR/mockbin/qs" <<'MOCK'
        #!${pkgs.bash}/bin/bash
        set -euo pipefail
        if [[ "$1" == "list" && "$2" == "-p" ]]; then printf '%s\n' "''${MOCK_QS_EXACT:-[]}"; exit 0; fi
        if [[ "$1" == "list" && "$2" == "-a" ]]; then printf '%s\n' "''${MOCK_QS_ALL:-[]}"; exit 0; fi
        if [[ "$1" == "list" && "$2" == "-c" ]]; then printf '%s\n' "''${MOCK_QS_CFG:-[]}"; exit 0; fi
        printf 'QS_ARGS:%s\n' "$*"
        MOCK
        chmod +x "$TMPDIR/mockbin/qs"

        ctl="${self}/bin/pale-flint-ctl"
        mixed_json='[{"id":"greeter99","config_path":"/nix/store/old/share/pale-flint/shell/greeter.qml"},{"id":"sysmon77","config_path":"/nix/store/old/share/pale-flint/shell/sysmon.qml"},{"id":"shell123","config_path":"/nix/store/old/share/pale-flint/shell/shell.qml"}]'

        # 2a. Normal shell target ignores /sysmon.qml and /greeter.qml.
        res="$(PATH="$TMPDIR/mockbin:$PATH" MOCK_QS_EXACT='[]' MOCK_QS_ALL="$mixed_json" PALE_FLINT_QS_PATH=/nix/store/new/share/pale-flint/shell/shell.qml bash "$ctl" panel toggle help)"
        [[ "$res" == "QS_ARGS:ipc -i shell123 call -- panel toggle help" ]]

        # 2b. sysmon target routes open/toggle/close to running /sysmon.qml instance.
        res="$(PATH="$TMPDIR/mockbin:$PATH" MOCK_QS_ALL="$mixed_json" bash "$ctl" sysmon open cleanup)"
        [[ "$res" == "QS_ARGS:ipc -i sysmon77 call -- sysmon open cleanup" ]]

        res="$(PATH="$TMPDIR/mockbin:$PATH" MOCK_QS_ALL="$mixed_json" bash "$ctl" sysmon close)"
        [[ "$res" == "QS_ARGS:ipc -i sysmon77 call -- sysmon close" ]]

        # 2c. sysmon open spawns pale-flint-sysmon with PALE_FLINT_SYSMON_INITIAL_TAB when not running.
        marker="$TMPDIR/spawned.txt"
        cat > "$TMPDIR/mock-sysmon" <<EOF
        #!${pkgs.bash}/bin/bash
        printf '%s' "\''${PALE_FLINT_SYSMON_INITIAL_TAB:-}" > "$marker"
        EOF
        chmod +x "$TMPDIR/mock-sysmon"
        PATH="$TMPDIR/mockbin:$PATH" MOCK_QS_ALL='[]' PALE_FLINT_SYSMON_BIN="$TMPDIR/mock-sysmon" bash "$ctl" sysmon open cleanup
        for _ in 1 2 3 4 5 6 7 8 9 10; do
          [[ -f "$marker" ]] && break
          sleep 0.1
        done
        test -f "$marker"
        [[ "$(cat "$marker")" == "cleanup" ]]

        # 2d. sysmon close exits 0 when not running.
        PATH="$TMPDIR/mockbin:$PATH" MOCK_QS_ALL='[]' bash "$ctl" sysmon close

        # 3. Makefile install & uninstall ship and remove all SystemMonitor artifacts.
        stage="$TMPDIR/stage-m2"
        make -C "${self}" install PREFIX=/usr/local DESTDIR="$stage"
        test -x "$stage/usr/local/bin/pale-flint-sysmon"
        test -x "$stage/usr/local/bin/pale-flint-sysmon-probe"
        test -x "$stage/usr/local/bin/pale-flint-sysmon-cleanup"
        test -f "$stage/usr/local/share/applications/cc.attodao.PaleFlint.SystemMonitor.desktop"
        test -f "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.SystemMonitor.svg"
        make -C "${self}" uninstall PREFIX=/usr/local DESTDIR="$stage"
        test ! -e "$stage/usr/local/bin/pale-flint-sysmon"
        test ! -e "$stage/usr/local/bin/pale-flint-sysmon-probe"
        test ! -e "$stage/usr/local/bin/pale-flint-sysmon-cleanup"
        test ! -e "$stage/usr/local/share/applications/cc.attodao.PaleFlint.SystemMonitor.desktop"
        test ! -e "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.SystemMonitor.svg"

        touch "$out"
      '';

  wave-f1-files-core =
    pkgs.runCommand "pale-flint-wave-f1-files-core"
      {
        nativeBuildInputs = [
          pkgs.python3
          pkgs._7zz
          pkgs.libarchive
          pkgs.zstd
          pkgs.gnutar
          pkgs.gzip
          pkgs.xz
          pkgs.bzip2
          pkgs.gnugrep
          pkgs.coreutils
        ];
      }
      ''
        set -euo pipefail

        # 1. Helpers are executable and pass py_compile.
        test -x "${self}/helpers/files-fs"
        test -x "${self}/helpers/files-archive"
        python3 - "${self}/helpers/files-fs" "$TMPDIR/files-fs.pyc" "${self}/helpers/files-archive" "$TMPDIR/files-archive.pyc" <<'PY'
        import py_compile, sys
        py_compile.compile(sys.argv[1], cfile=sys.argv[2], doraise=True)
        py_compile.compile(sys.argv[3], cfile=sys.argv[4], doraise=True)
        PY

        # 2. Pure JS model is registered in qmldir and has zero Quickshell/QtQuick imports or Array.isArray.
        grep -q '^FilesAppModel 1\.0 FilesAppModel\.js$' "${self}/shell/core/qmldir"
        if grep -qE 'import Quickshell|import QtQuick|Array\.isArray\(' "${self}/shell/core/FilesAppModel.js"; then
          echo "ERROR: FilesAppModel.js must remain pure JS without Quickshell/QtQuick imports or Array.isArray" >&2
          exit 1
        fi

        # 3. Run Python sandbox unit & adversarial security test suite (with 7zz required).
        export PYTHONDONTWRITEBYTECODE=1
        export PALE_FLINT_REQUIRE_7ZZ=1
        python3 "${self}/tests/python/test_files_fs_archive.py" -v

        touch "$out"
      '';

  wave-f2-files-remote-sync =
    assert filesSyncHm.config.systemd.user.services ? pale-flintd;
    assert !(filesSyncHm.config.systemd.user.services ? pale-flint-files-sync);
    assert lib.elem "network-online.target"
      filesSyncHm.config.systemd.user.services.pale-flintd.Unit.After;
    assert filesSyncHm.config.systemd.user.services.pale-flintd.Service ? ExecStartPre;
    assert lib.elem "GOMEMLIMIT=32MiB"
      filesSyncHm.config.systemd.user.services.pale-flintd.Service.Environment;
    pkgs.runCommand "pale-flint-wave-f2-files-remote-sync"
      {
        nativeBuildInputs = [
          pkgs.python3
          pkgs.jq
          pkgs.coreutils
        ];
      }
      ''
        set -euo pipefail

        # 1. Wave F2 helpers are executable and pass py_compile.
        for h in files-remote files-opencloud files-sync; do
          test -x "${self}/helpers/$h"
        done
        python3 - "${self}/helpers/files-remote" "$TMPDIR/files-remote.pyc" \
          "${self}/helpers/files-opencloud" "$TMPDIR/files-opencloud.pyc" \
          "${self}/helpers/files-sync" "$TMPDIR/files-sync.pyc" <<'PY'
        import py_compile, sys
        for i in range(1, len(sys.argv), 2):
            py_compile.compile(sys.argv[i], cfile=sys.argv[i + 1], doraise=True)
        PY

        # 2. Packaged derivation ships all 5 pale-flint-files-* wrapped helpers, and
        #    pale-flint-files-sync --once executes the pure-Go pale-flintd files-sync CLI cleanly.
        pkg="${self.packages.${system}.default}"
        for bin in pale-flint-files-fs pale-flint-files-archive pale-flint-files-remote pale-flint-files-opencloud pale-flint-files-sync; do
          test -x "$pkg/bin/$bin"
        done
        "$pkg/bin/pale-flint-files-sync" --once --state-dir "$TMPDIR/go-sync-state" --config-dir "$TMPDIR/go-sync-cfg" --cache-dir "$TMPDIR/go-sync-cache" | jq -e '.account.configured == false' > /dev/null
        test -f "$TMPDIR/go-sync-state/files-sync-state.json"

        # 3. HM config.json serializes programs.pale-flint.files.* cleanly.
        cfg="${filesSyncHm.config.xdg.configFile."pale-flint/config.json".source}"
        jq -e '
          .files.opencloud.serverUrl == "https://cloud.attodao.cc" and
          .files.opencloud.syncMode == "selective" and
          .files.opencloud.cacheLimitMiB == 4096 and
          .files.sync.enable == true and
          .files.sync.intervalSec == 45
        ' "$cfg" > /dev/null

        # 4. Run full mock OIDC/LibreGraph/WebDAV + SFTP/SMB shim + sync/conflict test suite.
        export PYTHONDONTWRITEBYTECODE=1
        python3 "${self}/tests/python/test_files_remote_opencloud.py" -v

        touch "$out"
      '';

  wave-f3-files-packaging =
    pkgs.runCommand "pale-flint-wave-f3-files-packaging"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.jq
          pkgs.gnumake
          pkgs.coreutils
          pkgs.gnugrep
        ];
      }
      ''
        set -euo pipefail

        pkg="${self.packages.${system}.default}"

        # 1. Packaged derivation ships pale-flint-files, all 5 helpers, .desktop with MimeType=, and .svg.
        test -x "$pkg/bin/pale-flint-files"
        for bin in pale-flint-files-fs pale-flint-files-archive pale-flint-files-remote pale-flint-files-opencloud pale-flint-files-sync; do
          test -x "$pkg/bin/$bin"
        done
        test -f "$pkg/share/pale-flint/shell/files.qml"
        test -f "$pkg/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Files.svg"
        desktop="$pkg/share/applications/cc.attodao.PaleFlint.Files.desktop"
        test -f "$desktop"
        grep -q '^Exec=pale-flint-ctl files open %U$' "$desktop"
        grep -q '^MimeType=inode/directory;' "$desktop"
        grep -q '^StartupWMClass=cc.attodao.PaleFlint.Files$' "$desktop"

        # 2. pale-flint-ctl excludes /files.qml from shell.qml discovery and routes files IPC cleanly.
        mkdir -p "$TMPDIR/mockbin"
        cat > "$TMPDIR/mockbin/qs" <<'MOCK'
        #!${pkgs.bash}/bin/bash
        set -euo pipefail
        if [[ "$1" == "list" && "$2" == "-p" ]]; then printf '%s\n' "''${MOCK_QS_EXACT:-[]}"; exit 0; fi
        if [[ "$1" == "list" && "$2" == "-a" ]]; then printf '%s\n' "''${MOCK_QS_ALL:-[]}"; exit 0; fi
        if [[ "$1" == "list" && "$2" == "-c" ]]; then printf '%s\n' "[]"; exit 0; fi
        printf 'QS_ARGS:%s\n' "$*"
        MOCK
        chmod +x "$TMPDIR/mockbin/qs"

        ctl="${self}/bin/pale-flint-ctl"
        mixed_json='[{"id":"greeter99","config_path":"/nix/store/old/share/pale-flint/shell/greeter.qml"},{"id":"sysmon77","config_path":"/nix/store/old/share/pale-flint/shell/sysmon.qml"},{"id":"files88","config_path":"/nix/store/old/share/pale-flint/shell/files.qml"},{"id":"shell123","config_path":"/nix/store/old/share/pale-flint/shell/shell.qml"}]'

        # 2a. Normal shell target ignores /files.qml, /sysmon.qml, and /greeter.qml.
        res="$(PATH="$TMPDIR/mockbin:$PATH" MOCK_QS_EXACT='[]' MOCK_QS_ALL="$mixed_json" PALE_FLINT_QS_PATH=/nix/store/new/share/pale-flint/shell/shell.qml bash "$ctl" panel toggle help)"
        [[ "$res" == "QS_ARGS:ipc -i shell123 call -- panel toggle help" ]]

        # 2b. files target routes open/toggle/close to running /files.qml instance.
        res="$(PATH="$TMPDIR/mockbin:$PATH" MOCK_QS_ALL="$mixed_json" bash "$ctl" files open /tmp)"
        [[ "$res" == "QS_ARGS:ipc -i files88 call -- files open /tmp" ]]

        res="$(PATH="$TMPDIR/mockbin:$PATH" MOCK_QS_ALL="$mixed_json" bash "$ctl" files close)"
        [[ "$res" == "QS_ARGS:ipc -i files88 call -- files close" ]]

        # 2c. files open spawns pale-flint-files with PALE_FLINT_FILES_INITIAL_PATH when not running.
        marker="$TMPDIR/spawned-files.txt"
        cat > "$TMPDIR/mock-files" <<EOF
        #!${pkgs.bash}/bin/bash
        printf '%s' "\''${PALE_FLINT_FILES_INITIAL_PATH:-}" > "$marker"
        EOF
        chmod +x "$TMPDIR/mock-files"
        PATH="$TMPDIR/mockbin:$PATH" MOCK_QS_ALL='[]' PALE_FLINT_FILES_BIN="$TMPDIR/mock-files" bash "$ctl" files open /tmp
        for _ in 1 2 3 4 5 6 7 8 9 10; do
          [[ -f "$marker" ]] && break
          sleep 0.1
        done
        test -f "$marker"
        [[ "$(cat "$marker")" == "/tmp" ]]

        # 2d. files close exits 0 when not running.
        PATH="$TMPDIR/mockbin:$PATH" MOCK_QS_ALL='[]' bash "$ctl" files close

        # 3. Makefile install & uninstall ship and remove all Files artifacts.
        stage="$TMPDIR/stage-f3"
        make -C "${self}" install PREFIX=/usr/local DESTDIR="$stage"
        test -x "$stage/usr/local/bin/pale-flint-files"
        for bin in pale-flint-files-fs pale-flint-files-archive pale-flint-files-remote pale-flint-files-opencloud pale-flint-files-sync; do
          test -x "$stage/usr/local/bin/$bin"
        done
        test -f "$stage/usr/local/share/applications/cc.attodao.PaleFlint.Files.desktop"
        grep -q '^MimeType=inode/directory;' "$stage/usr/local/share/applications/cc.attodao.PaleFlint.Files.desktop"
        test -f "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Files.svg"
        make -C "${self}" uninstall PREFIX=/usr/local DESTDIR="$stage"
        test ! -e "$stage/usr/local/bin/pale-flint-files"
        for bin in pale-flint-files-fs pale-flint-files-archive pale-flint-files-remote pale-flint-files-opencloud pale-flint-files-sync; do
          test ! -e "$stage/usr/local/bin/$bin"
        done
        test ! -e "$stage/usr/local/share/applications/cc.attodao.PaleFlint.Files.desktop"
        test ! -e "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Files.svg"

        touch "$out"
      '';

  wave-p2-daemon-ctl =
    let
      pfPkg = self.packages.${system}.default;
      daemonSvc = tabletHm.config.systemd.user.services.pale-flintd;
    in
    assert tabletHm.config.systemd.user.services ? pale-flintd;
    assert lib.elem "graphical-session.target" daemonSvc.Unit.PartOf;
    assert lib.elem "pale-flint.service" daemonSvc.Unit.Before;
    assert lib.elem "GOMEMLIMIT=32MiB" daemonSvc.Service.Environment;
    assert lib.elem "GOGC=150" daemonSvc.Service.Environment;
    assert daemonSvc.Service.Restart == "on-failure";
    pkgs.runCommand "pale-flint-wave-p2-daemon-ctl"
      {
        nativeBuildInputs = [
          pkgs.python3
          pkgs.file
        ];
      }
      ''
        set -euo pipefail
        test -x "${pfPkg}/bin/pale-flint-ctl"
        test -x "${pfPkg}/bin/pale-flintd"
        file "${pfPkg}/bin/pale-flint-ctl" | grep -qi 'ELF'
        python3 "${self}/tests/test_pale_flint_ctl.py" "${pfPkg}/bin/pale-flint-ctl"
        touch "$out"
      '';

  native-apps-tests = pkgs.stdenv.mkDerivation {
    pname = "pale-flint-native-apps-tests";
    version = "0.0.1";
    src = pkgs.lib.cleanSource "${self}/apps";
    nativeBuildInputs = [
      pkgs.cmake
      pkgs.qt6.wrapQtAppsHook
      pkgs.qt6.qtshadertools
    ];
    buildInputs = [
      pkgs.qt6.qtbase
      pkgs.qt6.qtdeclarative
      pkgs.qt6.qtwayland
    ];
    dontWrapQtApps = true;
    cmakeFlags = [
      "-DBUILD_TESTING=ON"
    ];
    doCheck = true;
    checkPhase = ''
      runHook preCheck
      export HOME="$TMPDIR/home"
      export XDG_CONFIG_HOME="$TMPDIR/config"
      export XDG_STATE_HOME="$TMPDIR/state"
      export QT_QPA_PLATFORM=offscreen
      export QML2_IMPORT_PATH="${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
      export QML_IMPORT_PATH="${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
      export QML_XHR_ALLOW_FILE_READ=1
      export QML_XHR_ALLOW_FILE_WRITE=1
      export PALE_FLINT_CHAMFER_FALLBACK=1
      mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" "$TMPDIR/shell"
      cp -r "${self}/shell/." "$TMPDIR/shell/"
      chmod -R u+w "$TMPDIR/shell"
      qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 \
        -o "$TMPDIR/shell/components/shaders/chamfer.frag.qsb" \
        "$TMPDIR/shell/components/shaders/chamfer.frag"
      export PALE_FLINT_SHELL_DIR="$TMPDIR/shell"
      ctest --output-on-failure
      runHook postCheck
    '';
    installPhase = ''
      touch "$out"
    '';
  };

  wave-c1-clock-calendar-daemon =
    pkgs.runCommand "pale-flint-wave-c1-clock-calendar-daemon"
      {
        nativeBuildInputs = [
          pkgs.go
          pkgs.coreutils
          pkgs.gnugrep
        ];
      }
      ''
        set -euo pipefail
        export HOME="$TMPDIR/home"
        export GOCACHE="$TMPDIR/go-cache"
        export GOPATH="$TMPDIR/go"
        export CGO_ENABLED=0
        mkdir -p "$HOME" "$GOCACHE" "$GOPATH"

        # 1. Pure Go stdlib/vendored daemon tests and vet for clock & calendar packages.
        cp -r "${self}/daemon/." "$TMPDIR/daemon/"
        chmod -R u+w "$TMPDIR/daemon"
        cd "$TMPDIR/daemon"
        go test -mod=vendor ./internal/clock/... ./internal/calendar/...
        go vet -mod=vendor ./...

        # 2. Pure JS model is registered in qmldir and has zero Quickshell/QtQuick imports or Array.isArray.
        grep -q '^ClockCalendarModel 1.0 ClockCalendarModel.js$' "${self}/shell/core/qmldir"
        if grep -qE 'import Quickshell|import QtQuick|Array\.isArray\(' "${self}/shell/core/ClockCalendarModel.js"; then
          echo "ERROR: ClockCalendarModel.js must remain pure JS without Quickshell/QtQuick imports or Array.isArray" >&2
          exit 1
        fi

        touch "$out"
      '';

  wave-c2-clock-calendar-packaging =
    pkgs.runCommand "pale-flint-wave-c2-clock-calendar-packaging"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.gnumake
          pkgs.coreutils
          pkgs.gnugrep
        ];
      }
      ''
        set -euo pipefail

        pkg="${self.packages.${system}.default}"

        # 1. Packaged derivation ships wrappers, single unified .desktop file (no NoDisplay, no split Clock/Calendar .desktop), MimeType=text/calendar;, and .svg icons.
        test -x "$pkg/bin/pale-flint-clock"
        test -x "$pkg/bin/pale-flint-calendar"
        test -f "$pkg/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.ClockCalendar.svg"
        test -f "$pkg/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Clock.svg"
        test -f "$pkg/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Calendar.svg"

        unified_desktop="$pkg/share/applications/cc.attodao.PaleFlint.ClockCalendar.desktop"
        test -f "$unified_desktop"
        test ! -e "$pkg/share/applications/cc.attodao.PaleFlint.Calendar.desktop"
        test ! -e "$pkg/share/applications/cc.attodao.PaleFlint.Clock.desktop"
        ! grep -q '^NoDisplay=true' "$unified_desktop"
        grep -q '^Name=Clock & Calendar$' "$unified_desktop"
        grep -q '^Exec=pale-flint-ctl calendar open %U$' "$unified_desktop"
        grep -q '^Icon=cc.attodao.PaleFlint.ClockCalendar$' "$unified_desktop"
        grep -q '^MimeType=text/calendar;$' "$unified_desktop"
        grep -q '^Categories=Office;Calendar;Utility;Clock;$' "$unified_desktop"
        grep -q '^StartupWMClass=cc.attodao.PaleFlint.ClockCalendar$' "$unified_desktop"

        # 2. Makefile install & uninstall ship and cleanly remove all Clock & Calendar artifacts.
        stage="$TMPDIR/stage-c2"
        make -C "${self}" install PREFIX=/usr/local DESTDIR="$stage"
        test -x "$stage/usr/local/bin/pale-flint-clock"
        test -x "$stage/usr/local/bin/pale-flint-calendar"
        stage_desktop="$stage/usr/local/share/applications/cc.attodao.PaleFlint.ClockCalendar.desktop"
        test -f "$stage_desktop"
        test ! -e "$stage/usr/local/share/applications/cc.attodao.PaleFlint.Calendar.desktop"
        test ! -e "$stage/usr/local/share/applications/cc.attodao.PaleFlint.Clock.desktop"
        ! grep -q '^NoDisplay=true' "$stage_desktop"
        grep -q '^MimeType=text/calendar;$' "$stage_desktop"
        grep -q '^Exec=pale-flint-ctl calendar open %U$' "$stage_desktop"
        test -f "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.ClockCalendar.svg"
        test -f "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Clock.svg"
        test -f "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Calendar.svg"

        make -C "${self}" uninstall PREFIX=/usr/local DESTDIR="$stage"
        test ! -e "$stage/usr/local/bin/pale-flint-clock"
        test ! -e "$stage/usr/local/bin/pale-flint-calendar"
        test ! -e "$stage/usr/local/share/applications/cc.attodao.PaleFlint.ClockCalendar.desktop"
        test ! -e "$stage/usr/local/share/applications/cc.attodao.PaleFlint.Calendar.desktop"
        test ! -e "$stage/usr/local/share/applications/cc.attodao.PaleFlint.Clock.desktop"
        test ! -e "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.ClockCalendar.svg"
        test ! -e "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Clock.svg"
        test ! -e "$stage/usr/local/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Calendar.svg"

        touch "$out"
      '';
}
