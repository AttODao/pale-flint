# SPDX-License-Identifier: GPL-3.0-or-later
{
  config,
  lib,
  pkgs,
  options,
  ...
}:

let
  cfg = config.programs.pale-flint;

  normalizeNavBarMode = mode: if mode == "gesture" then "gestures" else mode;

  normalizePalettePreset = palette: if palette == "monochrome-indigo" then "monochrome" else palette;

  effectiveAndroidEnabled = cfg.tablet.android.enable || cfg.tablet.droidloom.enabled;
  effectiveAndroidProvider =
    if cfg.tablet.android.enable then
      cfg.tablet.android.provider
    else if cfg.tablet.droidloom.enabled then
      "droidloom"
    else
      cfg.tablet.android.provider;
  effectiveAndroidUnitName =
    if cfg.tablet.android.enable && cfg.tablet.android.unitName != null then
      cfg.tablet.android.unitName
    else if effectiveAndroidProvider == "droidloom" then
      cfg.tablet.droidloom.unitName
    else
      "waydroid-container.service";
  effectiveAndroidDesktopDir =
    if cfg.tablet.android.desktopDir != null then
      cfg.tablet.android.desktopDir
    else if cfg.tablet.droidloom.desktopDir != null then
      cfg.tablet.droidloom.desktopDir
    else
      "";
  effectiveAndroidPatterns =
    if cfg.tablet.android.notificationAppPatterns != null then
      cfg.tablet.android.notificationAppPatterns
    else if effectiveAndroidProvider == "droidloom" then
      cfg.tablet.droidloom.notificationAppPatterns
    else
      [
        "waydroid"
        "android"
      ];
  effectiveAndroidBadge =
    if cfg.tablet.android.enable then
      cfg.tablet.android.showAndroidBadge
    else
      cfg.tablet.droidloom.showAndroidBadge;

  caldavSources = lib.concatLists (
    lib.mapAttrsToList (
      _key: acc:
      let
        baseUrl = lib.removeSuffix "/" acc.serverUrl;
      in
      if acc.calendars == [ ] then
        [
          {
            inherit (acc)
              name
              color
              username
              passwordFile
              allowInsecureHttp
              ;
            url = acc.serverUrl;
          }
        ]
      else
        map (cal: {
          name = "${acc.name}/${lib.removePrefix "/" cal}";
          inherit (acc)
            color
            username
            passwordFile
            allowInsecureHttp
            ;
          url = "${baseUrl}/${lib.removePrefix "/" cal}";
        }) acc.calendars
    ) cfg.integrations.caldav.accounts
  );

  jsonFormat = pkgs.formats.json { };

  paletteFiles = lib.mapAttrs (
    name: spec:
    if builtins.isPath spec then
      pkgs.runCommand "pale-flint-palette-${name}.json"
        {
          nativeBuildInputs = [ pkgs.jq ];
        }
        ''
          jq -e . ${spec} > "$out"
        ''
    else
      jsonFormat.generate "pale-flint-palette-${name}.json" spec
  ) cfg.theme.customPalettes;

  baseConfig = {
    profile = cfg.profile;

    shell = {
      inherit (cfg.shell) locale launchAppsAsSystemdServices;
    };

    convergence = {
      inherit (cfg.convergence)
        autoSwitch
        tabletTargetMode
        keepTabletGestures
        override
        ;
    };

    theme = {
      preset = normalizePalettePreset cfg.theme.palette;
      palette = cfg.theme.palette;
      inherit (cfg.theme)
        mode
        style
        blur
        syncFutaba
        reducedMotion
        fontScale
        radiusStyle
        density
        surfaceOpacity
        badgeStyle
        colorOverrides
        ;
      fonts = {
        inherit (cfg.theme.fonts) sans mono;
      };
      customPalettePath =
        if cfg.theme.customPalettes ? ${cfg.theme.palette} then
          "${paletteFiles.${cfg.theme.palette}}"
        else
          "";
    };

    wallpaper = {
      inherit (cfg.wallpaper) mode;
      path = if cfg.wallpaper.path == null then "" else cfg.wallpaper.path;
    };

    bar = {
      inherit (cfg.bar)
        position
        height
        clockFormat
        privacyIndicator
        hideClockOnHome
        tabletAlwaysVisible
        tabletSlimHeight
        tabletHorizontalMargin
        tabletReserveSpace
        customModules
        ;
      hotCorners = {
        inherit (cfg.bar.hotCorners)
          topLeft
          topRight
          bottomLeft
          bottomRight
          delayMs
          ;
      };
      modules = {
        inherit (cfg.bar.modules) left center right;
      };
      sysmon = {
        inherit (cfg.bar.sysmon)
          intervalMs
          showCpu
          showMemory
          showTemp
          ;
        thermalZone = if cfg.bar.sysmon.thermalZone == null then "" else cfg.bar.sysmon.thermalZone;
      };
    };

    quickSettings = {
      inherit (cfg.quickSettings) layout tiles customTiles;
    };

    launcher = {
      inherit (cfg.launcher) customCommands snippets;
    };

    monitors = cfg.monitors;

    dock = {
      inherit (cfg.dock)
        enabled
        autoHide
        smartAutoHide
        hideMissingPinned
        reserveSpace
        showRecentsDivider
        maxRecentApps
        showAppLibraryButton
        ;
      pinnedApps = cfg.dock.pinned;
      peekTimeoutMs = cfg.dock.peekTimeoutSec * 1000;
    };

    tablet = {
      inherit (cfg.tablet)
        displayMode
        defaultWindowMode
        legacyFreeformHeader
        floatingClassPatterns
        autoRotate
        homeScreenEnabled
        muteHiddenApps
        homeWidgets
        ;
      navBarMode = normalizeNavBarMode cfg.tablet.navBarMode;
      homeGrid = {
        inherit (cfg.tablet.homeGrid) columnsLandscape columnsPortrait;
      };
      android = {
        enable = effectiveAndroidEnabled;
        provider = effectiveAndroidProvider;
        unitName = effectiveAndroidUnitName;
        desktopDir = effectiveAndroidDesktopDir;
        showAndroidBadge = effectiveAndroidBadge;
        notificationAppPatterns = effectiveAndroidPatterns;
      };
      droidloom = {
        inherit (cfg.tablet.droidloom)
          enabled
          unitName
          showAndroidBadge
          notificationAppPatterns
          ;
        desktopDir =
          if cfg.tablet.droidloom.desktopDir == null then "" else cfg.tablet.droidloom.desktopDir;
      };
      quickSwitch = {
        inherit (cfg.tablet.quickSwitch)
          enable
          swipeThresholdPx
          ;
      };
      gameMode = {
        inherit (cfg.tablet.gameMode)
          enable
          autoAppPatterns
          autoOnFullscreen
          desktopAutoEnable
          requireDoubleSwipe
          blockFullscreenGestures
          suppressTouchGestures
          doubleSwipeWindowMs
          suppressToasts
          ;
      };
      split = {
        inherit (cfg.tablet.split)
          defaultRatio
          presets
          ;
      };
      freeform = {
        inherit (cfg.tablet.freeform)
          snapMargin
          stashEdge
          ;
      };
      osk = {
        inherit (cfg.tablet.osk)
          backend
          autoShow
          hideOnPhysicalKeyboard
          hideDelayMs
          ;
        futabaConfigured = cfg.tablet.osk.futabaPackage != null;
      };
      slideOver = {
        inherit (cfg.tablet.slideOver)
          enable
          edge
          widthRatio
          minWidth
          maxWidth
          margin
          ;
      };
      display = {
        inherit (cfg.tablet.display)
          refreshControl
          refreshPresets
          refreshRate
          battery60Hz
          ;
      };
      power = {
        inherit (cfg.tablet.power)
          powerProfile
          chargeLimitEnable
          chargeLimitActive
          chargeLimitPercent
          ;
        sysfsPath = if cfg.tablet.power.sysfsPath == null then "" else cfg.tablet.power.sysfsPath;
      };
      snapPreview = {
        inherit (cfg.tablet.snapPreview)
          enable
          durationMs
          ;
      };
      gestures = {
        inherit (cfg.tablet.gestures)
          swipe3Up
          swipe3Down
          swipe3Left
          swipe3Right
          swipe4Up
          swipe4Down
          edgeLeft
          edgeRight
          edgeTop
          edgeBottom
          bottomLeftCorner
          bottomRightCorner
          ;
      };
    };

    display = {
      extraDim = {
        inherit (cfg.display.extraDim)
          enable
          intensity
          ;
      };
    };

    audio = {
      inherit (cfg.audio) overdrive;
    };

    notifications = {
      wakeScreenOnLock =
        if cfg.notifications.wakeScreenOnLock == null then
          cfg.profile == "tablet"
        else
          cfg.notifications.wakeScreenOnLock;
      inherit (cfg.notifications) peekDurationSec chimeSoundPath;
      chimeEnabled =
        if cfg.notifications.chimeEnabled == null then
          cfg.profile == "tablet"
        else
          cfg.notifications.chimeEnabled;
    };

    idle = {
      lockAfterSec = if cfg.idle.lockAfterSec == null then 0 else cfg.idle.lockAfterSec;
      screenOffAfterSec = if cfg.idle.screenOffAfterSec == null then 0 else cfg.idle.screenOffAfterSec;
      suspendAfterSec = if cfg.idle.suspendAfterSec == null then 0 else cfg.idle.suspendAfterSec;
      lockSeconds = if cfg.idle.lockAfterSec == null then 0 else cfg.idle.lockAfterSec;
      dpmsSeconds = if cfg.idle.screenOffAfterSec == null then 0 else cfg.idle.screenOffAfterSec;
      suspendSeconds = if cfg.idle.suspendAfterSec == null then 0 else cfg.idle.suspendAfterSec;
      inherit (cfg.idle)
        lockScreenOffAfterSec
        respectInhibitors
        suspendOnAc
        lidStatePath
        ;
    };

    lockScreen = {
      inherit (cfg.lockScreen)
        pamService
        keypadMode
        enablePinPad
        maxPinLength
        autoSubmitPin
        twoStage
        user
        blurredDesktop
        showMedia
        showNotifications
        hideNotificationContent
        isolatedProcess
        ;
      avatarPath = if cfg.lockScreen.avatarPath == null then "" else cfg.lockScreen.avatarPath;
    };

    nightlight = {
      inherit (cfg.nightlight)
        enabled
        force
        dayTemp
        nightTemp
        nightStart
        nightEnd
        disableOnHdr
        backend
        ;
    };

    location = {
      address = if cfg.location.address == null then "" else cfg.location.address;
    };

    integrations = {
      inhibitors = {
        enabled = cfg.integrations.inhibitors.enable;
      };
      attosJobs = {
        enabled = cfg.integrations.attosJobs.enable;
        inherit (cfg.integrations.attosJobs) statusFile loginGraceSec pollIntervalMs;
        cliCommand = cfg.integrations.attosJobs.bin;
      };
      tailscale = {
        enabled = cfg.integrations.tailscale.enable;
        inherit (cfg.integrations.tailscale) pollIntervalSec;
      };
      systemdUnits = {
        enabled = cfg.integrations.systemdUnits.enable;
      };
      caldav = {
        enabled = cfg.integrations.caldav.enable || (caldavSources != [ ]);
        inherit (cfg.integrations.caldav) pollIntervalSec;
        sources = caldavSources;
      };
      recorder = {
        enabled = cfg.integrations.screenRecorder.enable;
        inherit (cfg.integrations.screenRecorder) source codec directory;
      };
      screenshot = {
        inherit (cfg.integrations.screenshot)
          directory
          annotator
          previewToast
          previewAutoHideMs
          ;
      };
      quickNote = {
        inherit (cfg.integrations.quickNote)
          enable
          autoSaveMs
          ;
        filePath =
          if cfg.integrations.quickNote.filePath == null then "" else cfg.integrations.quickNote.filePath;
      };
    };

    files = {
      opencloud = {
        serverUrl = if cfg.files.opencloud.serverUrl == null then "" else cfg.files.opencloud.serverUrl;
        inherit (cfg.files.opencloud)
          syncMode
          cacheLimitMiB
          ;
      };
      sync = {
        inherit (cfg.files.sync)
          enable
          intervalSec
          ;
      };
    };
  };

  finalConfig = lib.recursiveUpdate baseConfig cfg.extraSettings;

  validatedConfigJson = jsonFormat.generate "pale-flint-config.json" finalConfig;

  ensureStateDir = pkgs.writeShellScript "pale-flint-ensure-state-dir" ''
    exec ${pkgs.coreutils}/bin/mkdir -p "''${XDG_STATE_HOME:-$HOME/.local/state}/pale-flint"
  '';

  hyprlandFragments = import ./hm/hyprland.nix {
    inherit lib cfg;
  };
  emitHyprLua =
    cfg.hyprland.enable && (cfg.hyprland.format == "lua" || cfg.hyprland.format == "both");
  emitHyprConf =
    cfg.hyprland.enable && (cfg.hyprland.format == "conf" || cfg.hyprland.format == "both");
  hasAssertions = options ? assertions;
  hasHmHyprland =
    options ? wayland && options.wayland ? windowManager && options.wayland.windowManager ? hyprland;
in
{
  imports = [
    ./hm/options-core.nix
    ./hm/options-surfaces.nix
  ];

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        home.packages = [ cfg.package ];

        xdg.configFile = {
          "pale-flint/config.json".source = validatedConfigJson;
        }
        // lib.mapAttrs' (
          name: drv: lib.nameValuePair "pale-flint/palettes/${name}.json" { source = drv; }
        ) paletteFiles
        // lib.optionalAttrs emitHyprLua {
          "pale-flint/hyprland.lua".text = hyprlandFragments.lua;
        }
        // lib.optionalAttrs emitHyprConf {
          "pale-flint/hyprland.conf".text = hyprlandFragments.conf;
        };

        systemd.user.services.pale-flintd = lib.mkIf (cfg.systemd.enable || cfg.files.sync.enable) {
          Unit = {
            Description = "pale-flint unified Go companion daemon (shell + files + OpenCloud sync)";
            PartOf = [ "graphical-session.target" ];
            Before = [ "pale-flint.service" ];
            After = [
              "graphical-session.target"
            ]
            ++ lib.optional cfg.files.sync.enable "network-online.target";
            StartLimitIntervalSec = 30;
            StartLimitBurst = 5;
          };
          Service = {
            ExecStartPre = "${ensureStateDir}";
            ExecStart = "${cfg.package}/bin/pale-flintd";
            Environment = [
              "GOMEMLIMIT=32MiB"
              "GOGC=150"
            ];
            Restart = "on-failure";
            RestartSec = 2;
          };
          Install = {
            WantedBy = [ "graphical-session.target" ];
          };
        };

        systemd.user.services.pale-flint = lib.mkIf cfg.systemd.enable {
          Unit = {
            Description = "pale-flint Wayland desktop shell";
            PartOf = [ "graphical-session.target" ];
            Wants = [ "pale-flintd.service" ];
            After = [
              "graphical-session.target"
              "pale-flintd.service"
            ];
            StartLimitIntervalSec = 30;
            StartLimitBurst = 5;
          };
          Service = {
            ExecStartPre = "${ensureStateDir}";
            ExecStart = "${cfg.package}/bin/pale-flint";
            Restart = "on-failure";
            RestartSec = 2;
          };
          Install = {
            WantedBy = [ "graphical-session.target" ];
          };
        };

        systemd.user.services.pale-flint-lock = lib.mkIf cfg.systemd.enable {
          Unit = {
            Description = "pale-flint Wayland ext-session-lock-v1 lock screen";
            Before = [
              "graphical-session-pre.target"
              "wayland-session-shutdown.target"
            ];
            Conflicts = [ "wayland-session-shutdown.target" ];
          };
          Service = {
            Type = "simple";
            ExecStartPre = "${ensureStateDir}";
            ExecStart = "${cfg.package}/bin/pale-flint-lock";
            SuccessExitStatus = "0 1 SIGTERM";
            Restart = "no";
            TimeoutStopSec = 3;
          };
        };
      }
      (lib.optionalAttrs hasAssertions {
        assertions = [
          {
            assertion = !(cfg.hyprland.enable && cfg.hyprland.autoWire && cfg.hyprland.format == "lua");
            message = "programs.pale-flint.hyprland.autoWire requires programs.pale-flint.hyprland.format to be \"conf\" or \"both\".";
          }
        ];
      })
      (lib.optionalAttrs hasHmHyprland {
        wayland.windowManager.hyprland.extraConfig = lib.mkIf (
          cfg.hyprland.enable
          && cfg.hyprland.autoWire
          && (config.wayland.windowManager.hyprland.enable or false)
          && emitHyprConf
        ) (lib.mkAfter "source = ~/.config/pale-flint/hyprland.conf");
      })
    ]
  );
}
