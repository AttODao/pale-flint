# SPDX-License-Identifier: GPL-3.0-or-later
{
  lib,
  pkgs,
  ...
}:

let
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
in
{
  options.programs.pale-flint = {
    enable = lib.mkEnableOption "pale-flint Wayland desktop shell";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../package.nix { };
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
      locale = lib.mkOption {
        type = lib.types.enum [
          "auto"
          "en"
          "ja"
        ];
        default = "auto";
        description = "UI locale: \"auto\" inspects LC_ALL/LC_MESSAGES/LANG (defaulting to \"en\"), or force \"en\" / \"ja\".";
      };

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
        description = "Automatically switch tablet mode when a hardware keyboard or pointer is attached.";
      };

      tabletTargetMode = lib.mkOption {
        type = lib.types.enum [
          "windowed"
          "laptop"
        ];
        default = "windowed";
        description = "Target mode when hardware keyboard or pointer attaches on a tablet profile (\"windowed\" keeps tablet touch UI in Tablet Windowed mode; \"laptop\" switches to compact laptop density).";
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
        default = "architectural-mineral";
        description = "Theme palette name (built-in: architectural-mineral [dark-only], monochrome-indigo, monochrome, everforest, or a key from customPalettes).";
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
        type = lib.types.either lib.types.bool (lib.types.enum [ "auto" ]);
        default = "auto";
        description = "Synchronize theme palette tokens into ~/.config/futaba/colors.conf for the futaba OSK (\"auto\" writes only when futaba is detected, configured, or ~/.config/futaba already exists).";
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
        default = 1.0;
        description = "Surface opacity multiplier clamped to [0.65, 1.0].";
      };

      badgeStyle = lib.mkOption {
        type = lib.types.enum [
          "alert"
          "accent"
        ];
        default = "alert";
        description = "Notification badge color style on app icons: \"alert\" (red Theme.danger pill matching iPadOS) or \"accent\" (indigo Theme.accent pill).";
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
        default = "external";
        description = "Wallpaper rendering mode. Use \"external\" to render zero background surface and coexist with external wallpaper daemons.";
      };

      path = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional image path when wallpaper.mode is \"builtin\".";
      };
    };

    monitors = lib.mkOption {
      type = lib.types.attrsOf monitorLayoutSubmodule;
      default = { };
      description = "Per-monitor output layout rules keyed by output name (e.g. DP-1, HDMI-A-1) or \"*\" wildcard fallback.";
    };
  };
}
