# SPDX-License-Identifier: GPL-3.0-or-later
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.pale-flint-greeter;

  normalizePalettePreset = palette: if palette == "monochrome-indigo" then "monochrome" else palette;

  sessionDirs = [
    "${config.services.displayManager.sessionData.desktops}/share/wayland-sessions"
  ]
  ++ cfg.sessionDirs;

  jsonFormat = pkgs.formats.json { };

  greeterConfig = {
    profile = cfg.profile;
    theme = {
      preset = normalizePalettePreset cfg.theme.palette;
      palette = cfg.theme.palette;
      inherit (cfg.theme) mode colorOverrides;
    };
    greeter = {
      output = if cfg.output == null then "" else cfg.output;
      scale = if cfg.scale == null then "auto" else cfg.scale;
      transform = if cfg.transform == null then 0 else cfg.transform;
      powerButtonSuspend = cfg.powerButtonSuspend;
      disableInputDpmsWake = cfg.profile == "tablet";
      lidSwitch = {
        enable = cfg.lidSwitch.enable;
      };
      defaultUser = if cfg.defaultUser == null then "" else cfg.defaultUser;
      defaultSession = cfg.defaultSession;
      avatarPath = if cfg.avatarPath == null then "" else cfg.avatarPath;
      stateFile = "${cfg.stateDir}/last-session.json";
      keypadMode = cfg.keypadMode;
      enablePinPad = cfg.enablePinPad;
      maxPinLength = cfg.maxPinLength;
      autoSubmitPin = cfg.autoSubmitPin;
      screenOffAfterSec = cfg.idle.screenOffAfterSec;
      suspendAfterSec = cfg.idle.suspendAfterSec;
      suspendOnAc = cfg.idle.suspendOnAc;
      inherit sessionDirs;
    };
  };

  validatedGreeterJson = jsonFormat.generate "pale-flint-greeter.json" greeterConfig;

  greeterEnv = {
    PALE_FLINT_GREETER_CONFIG = "/etc/pale-flint/greeter.json";
    PALE_FLINT_GREETER_STATE = "${cfg.stateDir}/ui-state.json";
    PALE_FLINT_GREETER_POWER_SUSPEND = if cfg.powerButtonSuspend then "1" else "0";
    PALE_FLINT_GREETER_SUSPEND_ON_AC = if cfg.idle.suspendOnAc then "1" else "0";
    PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE = if cfg.profile == "tablet" then "1" else "0";
    PALE_FLINT_GREETER_LID_SWITCH = if cfg.lidSwitch.enable then "1" else "0";
    XCURSOR_SIZE = toString cfg.cursor.size;
    HYPRCURSOR_SIZE = toString cfg.cursor.size;
  }
  // lib.optionalAttrs (cfg.output != null) {
    PALE_FLINT_GREETER_OUTPUT = cfg.output;
  }
  // lib.optionalAttrs (cfg.cursor.theme != null) {
    XCURSOR_THEME = cfg.cursor.theme;
    HYPRCURSOR_THEME = cfg.cursor.theme;
  }
  // cfg.extraEnvironment;
in
{
  options.services.pale-flint-greeter = {
    enable = lib.mkEnableOption "pale-flint greetd login greeter";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./greeter-package.nix {
        pale-flint = pkgs.callPackage ./package.nix { };
      };
      description = "The pale-flint-greeter launcher package.";
    };

    output = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "DP-1";
      description = "Preferred Wayland output name for the primary greeter card (null uses the first output).";
    };

    scale = lib.mkOption {
      type = lib.types.nullOr (lib.types.either lib.types.number lib.types.str);
      default = null;
      example = 1.5;
      description = "Output scale for the greeter compositor (null serializes as \"auto\").";
    };

    transform = lib.mkOption {
      type = lib.types.nullOr (lib.types.ints.between 0 7);
      default = null;
      example = 1;
      description = "Output transform (0-7) for the greeter compositor (null serializes as 0).";
    };

    defaultUser = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Default username pre-filled by the greeter when no last-user state exists.";
    };

    defaultSession = lib.mkOption {
      type = lib.types.str;
      default = "Hyprland (pale-flint)";
      description = "Default Wayland session Name= selected when no last-session state exists.";
    };

    avatarPath = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional path to a user avatar image displayed on the greeter auth card.";
    };

    profile = lib.mkOption {
      type = lib.types.enum [
        "tablet"
        "desktop"
        "laptop"
      ];
      default = "desktop";
      description = "Device profile for the greeter UI (controls touch PIN keypad vs desktop input).";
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
      description = "Authentication input mode on the greeter (auto defaults to password unless enablePinPad is true on tablet).";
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

    theme = {
      palette = lib.mkOption {
        type = lib.types.str;
        default = "architectural-mineral";
        description = "Theme palette name for the greeter (default: architectural-mineral [dark-only]; monochrome-indigo maps to monochrome).";
      };

      mode = lib.mkOption {
        type = lib.types.enum [
          "dark"
          "light"
        ];
        default = "dark";
        description = "Color scheme mode for the greeter.";
      };

      colorOverrides = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        description = "Per-token color overrides applied to the greeter theme.";
      };
    };

    cursor = {
      theme = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "yanfei-cursors";
        description = "Cursor theme name exported to the greeter compositor.";
      };

      size = lib.mkOption {
        type = lib.types.ints.positive;
        default = 24;
        description = "Cursor size in pixels for the greeter compositor.";
      };

      package = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = null;
        description = "Optional cursor theme package to install into systemPackages.";
      };
    };

    stateDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/pale-flint-greeter";
      description = "Persistent state directory for remembering the last selected user and session.";
    };

    sessionDirs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional directories scanned for Wayland session .desktop files.";
    };

    idle = {
      screenOffAfterSec = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.unsigned;
        default = null;
        example = 60;
        description = "Seconds of inactivity before turning greeter displays off via DPMS (null uses profile default: 60 on tablet, 300 otherwise; 0 disables).";
      };

      suspendAfterSec = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.unsigned;
        default = null;
        example = 120;
        description = "Seconds of inactivity before attempting suspend from the greeter (null uses profile default: 120 on tablet, 0 otherwise; 0 disables).";
      };

      suspendOnAc = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether greeter idle timeout and power-button suspend may invoke systemctl suspend while external AC/USB power is connected.";
      };
    };

    powerButtonSuspend = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether the greeter power/sleep hardware buttons invoke systemctl suspend after turning DPMS off.";
    };

    lidSwitch = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether the greeter Hyprland config binds Lid Switch events to DPMS off/on. Set false when an external lid helper owns lid sleep.";
      };
    };

    extraEnvironment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Extra environment variables exported to the greetd greeter service.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      cfg.package
    ]
    ++ lib.optional (cfg.cursor.package != null) cfg.cursor.package;

    environment.etc."pale-flint/greeter.json".source = validatedGreeterJson;

    services.greetd = {
      enable = true;
      settings.default_session = {
        command = "${cfg.package}/bin/pale-flint-greeter";
        user = "greeter";
      };
    };

    systemd.tmpfiles.rules = [
      "d ${cfg.stateDir} 0750 greeter greeter -"
    ];

    systemd.services.greetd = {
      restartIfChanged = false;
      environment = greeterEnv;
    };
  };
}
