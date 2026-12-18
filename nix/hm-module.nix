{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.pale-flint;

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

  monitorLayoutSubmodule = lib.types.submodule {
    options = {
      bar = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether to show the StatusBar on this monitor output.";
      };

      dock = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether to show the Dock on this monitor output.";
      };

      compactBar = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Use a compact reduced-height StatusBar on this monitor output.";
      };

      workspaceFilter = lib.mkOption {
        type = lib.types.enum [
          "all"
          "monitor"
        ];
        default = "all";
        description = "Workspace filtering mode: \"all\" shows all workspaces, \"monitor\" shows only workspaces belonging to this output.";
      };
    };
  };

  normalizeNavBarMode = mode: if mode == "gesture" then "gestures" else mode;

  normalizePalettePreset = palette: if palette == "monochrome-indigo" then "monochrome" else palette;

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
            ;
          url = "${baseUrl}/${lib.removePrefix "/" cal}";
        }) acc.calendars
    ) cfg.integrations.caldav.accounts
  );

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
      pkgs.runCommand "pale-flint-palette-${name}.json"
        {
          nativeBuildInputs = [ pkgs.jq ];
          passAsFile = [ "rawJson" ];
          rawJson = builtins.toJSON spec;
        }
        ''
          jq -e . "$rawJsonPath" > "$out"
        ''
  ) cfg.theme.customPalettes;

  baseConfig = {
    profile = cfg.profile;

    shell = {
      inherit (cfg.shell) launchAppsAsSystemdServices;
    };

    convergence = {
      inherit (cfg.convergence) autoSwitch keepTabletGestures override;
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
        clockFormat
        privacyIndicator
        hideClockOnHome
        customModules
        ;
      height = if cfg.bar.height == null then 36 else cfg.bar.height;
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
    };

    quickSettings = {
      inherit (cfg.quickSettings) tiles customTiles;
    };

    launcher = {
      inherit (cfg.launcher) customCommands snippets;
    };

    monitors = cfg.monitors;

    dock = {
      inherit (cfg.dock)
        enabled
        autoHide
        hideMissingPinned
        reserveSpace
        ;
      pinnedApps = cfg.dock.pinned;
      peekTimeoutMs = cfg.dock.peekTimeoutSec * 1000;
    };

    tablet = {
      inherit (cfg.tablet)
        displayMode
        defaultWindowMode
        floatingClassPatterns
        autoRotate
        homeScreenEnabled
        homeWidgets
        ;
      navBarMode = normalizeNavBarMode cfg.tablet.navBarMode;
      homeGrid = {
        inherit (cfg.tablet.homeGrid) columnsLandscape columnsPortrait;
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
          requireDoubleSwipe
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
          autoShow
          hideOnPhysicalKeyboard
          hideDelayMs
          ;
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
          ;
      };
      power = {
        inherit (cfg.tablet.power)
          chargeLimitEnable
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

    idle = {
      lockAfterSec = if cfg.idle.lockAfterSec == null then 0 else cfg.idle.lockAfterSec;
      screenOffAfterSec = if cfg.idle.screenOffAfterSec == null then 0 else cfg.idle.screenOffAfterSec;
      suspendAfterSec = if cfg.idle.suspendAfterSec == null then 0 else cfg.idle.suspendAfterSec;
      lockSeconds = if cfg.idle.lockAfterSec == null then 0 else cfg.idle.lockAfterSec;
      dpmsSeconds = if cfg.idle.screenOffAfterSec == null then 0 else cfg.idle.screenOffAfterSec;
      suspendSeconds = if cfg.idle.suspendAfterSec == null then 0 else cfg.idle.suspendAfterSec;
      inherit (cfg.idle) respectInhibitors;
    };

    lockScreen = {
      inherit (cfg.lockScreen)
        pamService
        avatarPath
        keypadMode
        user
        ;
    };

    nightlight = {
      inherit (cfg.nightlight)
        enabled
        dayTemp
        nightTemp
        disableOnHdr
        backend
        ;
    };

    location = {
      address = if cfg.location.address == null then "" else cfg.location.address;
    };

    integrations = {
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
  };

  finalConfig = lib.recursiveUpdate baseConfig cfg.extraSettings;

  validatedConfigJson =
    pkgs.runCommand "pale-flint-config.json"
      {
        nativeBuildInputs = [ pkgs.jq ];
        passAsFile = [ "rawJson" ];
        rawJson = builtins.toJSON finalConfig;
      }
      ''
        jq -e . "$rawJsonPath" > "$out"
      '';

  enableTabletGestures =
    if cfg.hyprland.enableTabletGestures == null then
      cfg.profile == "tablet"
    else
      cfg.hyprland.enableTabletGestures;

  enableDefaultMaximizedRule =
    if cfg.hyprland.enableDefaultMaximizedRule == null then
      cfg.profile == "tablet" && cfg.tablet.defaultWindowMode == "maximized"
    else
      cfg.hyprland.enableDefaultMaximizedRule;

  floatingRegex =
    if cfg.tablet.floatingClassPatterns == [ ] then
      "^$"
    else
      "^.*(" + lib.concatStringsSep "|" cfg.tablet.floatingClassPatterns + ").*$";

  ctlBin = "${cfg.package}/bin/pale-flint-ctl";

  toHyprgrassLuaCmd =
    binding:
    let
      trimmed = lib.strings.trim binding;
    in
    if trimmed == "" || lib.toLower trimmed == "none" then
      null
    else if lib.hasPrefix "exec:" trimmed then
      let
        rawCmd = lib.strings.trim (lib.removePrefix "exec:" trimmed);
      in
      if rawCmd == "" then null else builtins.toJSON rawCmd
    else
      "M.ctl .. " + builtins.toJSON (" " + trimmed);

  hyprgrassBindingsList = lib.filter (x: x.cmd != null) [
    {
      trigger = "edge:u:d";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.edgeLeft;
    }
    {
      trigger = "edge:r:d";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.edgeRight;
    }
    {
      trigger = "edge:d:u";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.swipe4Down;
    }
    {
      trigger = "swipe:3:u";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.swipe3Up;
    }
    {
      trigger = "swipe:3:d";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.swipe3Down;
    }
    {
      trigger = "swipe:3:l";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.swipe3Left;
    }
    {
      trigger = "swipe:3:r";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.swipe3Right;
    }
    {
      trigger = "swipe:4:u";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.swipe4Up;
    }
    {
      trigger = "swipe:4:d";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.swipe4Down;
    }
    {
      trigger = "edge:d:l";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.bottomLeftCorner;
    }
    {
      trigger = "edge:d:r";
      cmd = toHyprgrassLuaCmd cfg.tablet.gestures.bottomRightCorner;
    }
  ];

  hyprgrassBindingsLua = lib.concatMapStringsSep "\n" (
    b: "      { ${builtins.toJSON b.trigger}, \"exec\", ${b.cmd} },"
  ) hyprgrassBindingsList;

  hyprlandLua = ''
    -- Generated by pale-flint Home Manager module (programs.pale-flint.hyprland).
    -- Include from your Hyprland Lua configuration to wire pale-flint keybinds,
    -- tablet gestures, and default maximized window policy.

    local M = {}

    M.ctl = ${builtins.toJSON ctlBin}

    M.binds = {
      { "SUPER", "SPACE", "exec", M.ctl .. " launcher open apps" },
      { "SUPER", "PERIOD", "exec", M.ctl .. " launcher open emoji" },
      { "SUPER", "V", "exec", M.ctl .. " panel toggle clipboard" },
      { "SUPER", "N", "exec", M.ctl .. " panel toggle notifications" },
      { "SUPER", "A", "exec", M.ctl .. " panel toggle control-center" },
      { "SUPER", "L", "exec", M.ctl .. " session lock" },
      { "SUPER", "TAB", "exec", M.ctl .. " switcher next" },
      { "SUPER SHIFT", "TAB", "exec", M.ctl .. " switcher prev" },
      { "", "Print", "exec", M.ctl .. " screenshot region" },
      { "SHIFT", "Print", "exec", M.ctl .. " screenshot annotate" },
      { "SUPER", "Print", "exec", M.ctl .. " screenshot fullscreen" },
      { "SUPER SHIFT", "R", "exec", M.ctl .. " recorder toggle" },
      { "", "XF86AudioRaiseVolume", "exec", M.ctl .. " audio up" },
      { "", "XF86AudioLowerVolume", "exec", M.ctl .. " audio down" },
      { "", "XF86AudioMute", "exec", M.ctl .. " audio mute" },
      { "", "XF86AudioMicMute", "exec", M.ctl .. " audio mic-mute" },
      { "", "XF86MonBrightnessUp", "exec", M.ctl .. " brightness up" },
      { "", "XF86MonBrightnessDown", "exec", M.ctl .. " brightness down" },
      { "", "XF86AudioPlay", "exec", M.ctl .. " media toggle" },
      { "", "XF86AudioNext", "exec", M.ctl .. " media next" },
      { "", "XF86AudioPrev", "exec", M.ctl .. " media prev" },
    }

    M.tablet_gestures_enabled = ${lib.boolToString enableTabletGestures}
    M.hyprgrass_binds = {
    ${lib.optionalString enableTabletGestures hyprgrassBindingsLua}
    }

    M.default_maximized_enabled = ${lib.boolToString enableDefaultMaximizedRule}
    M.floating_class_regex = ${builtins.toJSON floatingRegex}
    -- Hyprland 0.56+ Lua window_rule tables for floating dialogs/portals/PiP.
    -- Dynamic default maximization is handled solely by runtime TabletWindowService
    -- so Fullscreen <-> Windowed <-> Split <-> Freeform never fights static rules.
    M.window_rule = {
    ${lib.optionalString enableDefaultMaximizedRule ''
      { match = { class = M.floating_class_regex }, float = true },
      { match = { title = "^Picture-in-Picture$" }, float = true },
    ''}
    }

    function M.apply(hl)
      if not hl then
        return M
      end
      if hl.bind then
        for _, b in ipairs(M.binds) do
          hl.bind(b[1], b[2], b[3], b[4])
        end
      end
      if M.tablet_gestures_enabled and hl.plugin and hl.plugin.hyprgrass and hl.plugin.hyprgrass.bind then
        for _, g in ipairs(M.hyprgrass_binds) do
          hl.plugin.hyprgrass.bind(g[1], g[2], g[3])
        end
      end
      if M.default_maximized_enabled and hl.window_rule then
        for _, rule in ipairs(M.window_rule) do
          hl.window_rule(rule)
        end
      end
      return M
    end

    return M
  '';
in
{
  options.programs.pale-flint = {
    enable = lib.mkEnableOption "pale-flint Wayland desktop shell";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      description = "The pale-flint package to install.";
    };

    systemd.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to enable the pale-flint systemd user service bound to graphical-session.target.";
    };

    profile = lib.mkOption {
      type = lib.types.enum [
        "tablet"
        "desktop"
        "laptop"
      ];
      default = "desktop";
      description = "Base device profile controlling density, touch targets, and default surfaces.";
    };

    shell = {
      launchAppsAsSystemdServices = lib.mkOption {
        type = lib.types.enum [
          "auto"
          "uwsm"
          "systemd-run"
          "off"
        ];
        default = "auto";
        description = "Scope launched GUI applications into transient systemd user units/scopes (uwsm or systemd-run --user --scope) so apps survive shell restarts.";
      };
    };

    convergence = {
      autoSwitch = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Automatically shift tablet density toward laptop mode when a hardware keyboard or pointer is attached.";
      };

      keepTabletGestures = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Keep tablet edge/swipe gestures active even when converged to laptop density.";
      };

      override = lib.mkOption {
        type = lib.types.enum [
          "auto"
          "tablet"
          "desktop"
          "laptop"
        ];
        default = "auto";
        description = "Optional static convergence profile override.";
      };
    };

    theme = {
      palette = lib.mkOption {
        type = lib.types.str;
        default = "monochrome-indigo";
        description = "Theme palette name (built-in: monochrome-indigo, monochrome, everforest, or a key from customPalettes).";
      };

      mode = lib.mkOption {
        type = lib.types.enum [
          "dark"
          "light"
        ];
        default = "dark";
        description = "Color scheme mode.";
      };

      style = lib.mkOption {
        type = lib.types.enum [
          "soft-glass"
          "flat-matte"
        ];
        default = "soft-glass";
        description = "Surface styling treatment.";
      };

      blur = lib.mkOption {
        type = lib.types.nullOr lib.types.bool;
        default = null;
        description = "Enable or disable backdrop blur. Null selects automatically by profile (false on tablet, true on desktop/laptop).";
      };

      syncFutaba = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Synchronize theme palette tokens into ~/.config/futaba/colors.conf for the futaba OSK.";
      };

      reducedMotion = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Disable or minimize shell surface transitions and animations for reduced motion preference.";
      };

      fonts = {
        sans = lib.mkOption {
          type = lib.types.str;
          default = "Noto Sans CJK JP";
          description = "Primary sans-serif UI font family.";
        };

        mono = lib.mkOption {
          type = lib.types.str;
          default = "Inconsolata Nerd Font Mono";
          description = "Primary monospace and icon glyph font family.";
        };
      };

      fontScale = lib.mkOption {
        type = lib.types.float;
        default = 1.0;
        description = "Global UI typography scale factor clamped to [0.85, 1.30] and rounded to integer pixel sizes.";
      };

      radiusStyle = lib.mkOption {
        type = lib.types.enum [
          "sharp"
          "rounded"
          "pill"
        ];
        default = "rounded";
        description = "Corner radius preset applied to shell cards, popovers, and controls.";
      };

      density = lib.mkOption {
        type = lib.types.enum [
          "compact"
          "comfortable"
          "spacious"
        ];
        default = "comfortable";
        description = "Layout spacing and padding density preset.";
      };

      surfaceOpacity = lib.mkOption {
        type = lib.types.float;
        default = 0.92;
        description = "Surface opacity multiplier clamped to [0.65, 1.0].";
      };

      customPalettes = lib.mkOption {
        type = lib.types.attrsOf (lib.types.either lib.types.path (lib.types.attrsOf lib.types.anything));
        default = { };
        description = "Custom palette definitions written to ~/.config/pale-flint/palettes/<name>.json as JSON files.";
      };

      colorOverrides = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        description = "Per-token color overrides (e.g. { accent = \"#211E55\"; }).";
      };
    };

    wallpaper = {
      mode = lib.mkOption {
        type = lib.types.enum [
          "builtin"
          "external"
        ];
        default = "builtin";
        description = "Wallpaper rendering mode. Use \"external\" to render zero background surface and coexist with external wallpaper daemons.";
      };

      path = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional image path when wallpaper.mode is \"builtin\".";
      };
    };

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
        default = true;
        description = "Hide the duplicate top-bar clock on Tablet Fullscreen HomeScreen while the large Clock widget is visible.";
      };

      hotCorners = {
        topLeft = lib.mkOption {
          type = lib.types.str;
          default = "launcher";
          description = "Action binding triggered by the top-left hot corner on pointer profiles (e.g. \"launcher\", \"none\", \"panel toggle recents\", or \"exec:<cmd>\").";
        };

        topRight = lib.mkOption {
          type = lib.types.str;
          default = "none";
          description = "Action binding triggered by the top-right hot corner on pointer profiles.";
        };

        bottomLeft = lib.mkOption {
          type = lib.types.str;
          default = "none";
          description = "Action binding triggered by the bottom-left hot corner on pointer profiles.";
        };

        bottomRight = lib.mkOption {
          type = lib.types.str;
          default = "none";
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
            "workspaces"
            "active-window"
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
            "tray"
            "tailscale"
            "attos-jobs"
            "network"
            "audio"
            "battery"
            "control-center"
          ];
          description = "Ordered list of modules shown in the right section of the status bar.";
        };
      };

      customModules = lib.mkOption {
        type = lib.types.attrsOf customBarModuleSubmodule;
        default = { };
        description = "Custom shell-command status bar pills referenced in bar.modules as custom:<name>.";
      };
    };

    quickSettings = {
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

    monitors = lib.mkOption {
      type = lib.types.attrsOf monitorLayoutSubmodule;
      default = { };
      description = "Per-monitor output layout rules keyed by output name (e.g. DP-1, HDMI-A-1) or \"*\" wildcard fallback.";
    };

    dock = {
      enabled = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether to enable the application dock.";
      };

      pinned = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "footclient"
          "yazi"
          "dev.zed.Zed"
          "com.nousresearch.hermes"
          "md.obsidian.Obsidian"
          "floorp"
          "thunderbird"
        ];
        description = "Ordered list of pinned desktop entry IDs shown on the dock.";
      };

      autoHide = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether to auto-hide the dock when windows occupy its area.";
      };

      hideMissingPinned = lib.mkOption {
        type = lib.types.bool;
        default = false;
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

      droidloom = {
        enabled = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable Droidloom Android app, notification, and service integration.";
        };

        desktopDir = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional custom directory containing Droidloom-generated .desktop files.";
        };

        unitName = lib.mkOption {
          type = lib.types.str;
          default = "droidloom.service";
          description = "Systemd unit name managed by the Droidloom integration.";
        };

        showAndroidBadge = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Show a subtle Android badge on Droidloom app icons in the launcher and home screen.";
        };

        notificationAppPatterns = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "droidloom"
            "android"
          ];
          description = "Notification app name patterns treated as Droidloom Android notifications.";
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
          description = "Automatically activate Game Mode whenever any true fullscreen window is focused.";
        };

        requireDoubleSwipe = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Require a second matching edge swipe within doubleSwipeWindowMs to open dock, shades, or home while Game Mode is active.";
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
            0.5
            0.65
            0.35
          ];
          description = "Ordered list of 2-split ratio presets cycled from the FreeformHeader chip and IPC.";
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
        autoShow = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Automatically show/hide futaba on-screen keyboard on text input focus changes via fcitx5 D-Bus.";
        };

        hideOnPhysicalKeyboard = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Suppress automatic futaba OSK popups when a physical keyboard is attached.";
        };

        hideDelayMs = lib.mkOption {
          type = lib.types.ints.unsigned;
          default = 250;
          description = "Debounce delay in milliseconds before hiding futaba after text focus is lost.";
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
      };

      power = {
        chargeLimitEnable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable battery charge limit control when supported by hardware sysfs.";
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
          default = "panel toggle recents";
          description = "Action binding for 3-finger swipe up (\"none\", IPC command, or \"exec:<cmd>\").";
        };

        swipe3Down = lib.mkOption {
          type = lib.types.str;
          default = "home show";
          description = "Action binding for 3-finger swipe down.";
        };

        swipe3Left = lib.mkOption {
          type = lib.types.str;
          default = "workspace next";
          description = "Action binding for 3-finger swipe left.";
        };

        swipe3Right = lib.mkOption {
          type = lib.types.str;
          default = "workspace prev";
          description = "Action binding for 3-finger swipe right.";
        };

        swipe4Up = lib.mkOption {
          type = lib.types.str;
          default = "panel toggle launcher";
          description = "Action binding for 4-finger swipe up.";
        };

        swipe4Down = lib.mkOption {
          type = lib.types.str;
          default = "dock peek";
          description = "Action binding for 4-finger swipe down.";
        };

        edgeLeft = lib.mkOption {
          type = lib.types.str;
          default = "panel toggle notifications";
          description = "Action binding for left/top-left edge swipe.";
        };

        edgeRight = lib.mkOption {
          type = lib.types.str;
          default = "panel toggle quick-settings";
          description = "Action binding for right/top-right edge swipe.";
        };

        bottomLeftCorner = lib.mkOption {
          type = lib.types.str;
          default = "none";
          description = "Action binding for bottom-left corner gesture.";
        };

        bottomRightCorner = lib.mkOption {
          type = lib.types.str;
          default = "note toggle";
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
    };

    lockScreen = {
      pamService = lib.mkOption {
        type = lib.types.str;
        default = "login";
        description = "PAM service name used for lock screen authentication (default \"login\" for login-pin compatibility).";
      };

      avatarPath = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Optional path to a user avatar image displayed on the lock screen.";
      };

      keypadMode = lib.mkOption {
        type = lib.types.enum [
          "auto"
          "pin-pad"
          "input"
        ];
        default = "auto";
        description = "Authentication input mode on the lock screen (auto shows touch PIN pad on tablet and text input on desktop/laptop).";
      };

      user = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Optional explicit username for PAM authentication (empty uses current user).";
      };
    };

    nightlight = {
      enabled = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether nightlight color temperature adjustment is enabled by default.";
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
      attosJobs = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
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
          default = true;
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
          default = true;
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

    extraSettings = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      description = "Arbitrary extra settings deep-merged into the generated ~/.config/pale-flint/config.json.";
    };

    hyprland = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Generate ~/.config/pale-flint/hyprland.lua with pale-flint-ctl keybinds, optional hyprgrass tablet gestures, and default-maximized window rules.";
      };

      enableTabletGestures = lib.mkOption {
        type = lib.types.nullOr lib.types.bool;
        default = null;
        description = "Emit hyprgrass tablet edge/swipe gesture bindings in hyprland.lua (null defaults to true when profile == \"tablet\").";
      };

      enableDefaultMaximizedRule = lib.mkOption {
        type = lib.types.nullOr lib.types.bool;
        default = null;
        description = "Emit the default-maximized window rule in hyprland.lua (null defaults to true when profile == \"tablet\" and tablet.defaultWindowMode == \"maximized\").";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    xdg.configFile = {
      "pale-flint/config.json".source = validatedConfigJson;
    }
    // lib.mapAttrs' (
      name: drv: lib.nameValuePair "pale-flint/palettes/${name}.json" { source = drv; }
    ) paletteFiles
    // lib.optionalAttrs cfg.hyprland.enable {
      "pale-flint/hyprland.lua".text = hyprlandLua;
    };

    systemd.user.services.pale-flint = lib.mkIf cfg.systemd.enable {
      Unit = {
        Description = "pale-flint Wayland desktop shell";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${cfg.package}/bin/pale-flint";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };
  };
}
