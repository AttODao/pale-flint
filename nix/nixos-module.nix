# SPDX-License-Identifier: GPL-3.0-or-later
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.pale-flint;
in
{
  options.services.pale-flint = {
    enable = lib.mkEnableOption "pale-flint Wayland shell system integration";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      description = "The pale-flint package to install system-wide.";
    };

    sessionPackage = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./session-package.nix { };
      description = "Package providing the Wayland session desktop entry (Hyprland (pale-flint)).";
    };

    session.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Register the Hyprland (pale-flint) Wayland session with services.displayManager.sessionPackages.";
    };

    screenRecorder.enableGsr = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable programs.gpu-screen-recorder for non-portal hardware screen recording.";
    };

    sensors.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable hardware.sensor.iio for tablet accelerometer auto-rotation.";
    };

    power.enableChargeLimitUdev = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Install udev rules granting the video group write access to battery charge_control_end_threshold and Lenovo conservation_mode sysfs files.";
    };

    backlight.enableUdev = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Install udev rules granting the video group write access to /sys/class/backlight/*/brightness.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    security.pam.services.pale-flint = { };

    services.displayManager.sessionPackages = lib.mkIf cfg.session.enable [
      cfg.sessionPackage
    ];

    programs.gpu-screen-recorder.enable = lib.mkIf cfg.screenRecorder.enableGsr true;

    hardware.sensor.iio.enable = lib.mkIf cfg.sensors.enable true;

    services.udev.extraRules = lib.mkIf (cfg.power.enableChargeLimitUdev || cfg.backlight.enableUdev) (
      lib.concatStringsSep "\n" (
        lib.optional cfg.power.enableChargeLimitUdev ''
          ACTION=="add|change", SUBSYSTEM=="power_supply", TEST=="charge_control_end_threshold", RUN+="${pkgs.coreutils}/bin/chgrp video /sys$devpath/charge_control_end_threshold", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys$devpath/charge_control_end_threshold"
          ACTION=="add|change", SUBSYSTEM=="platform", DRIVER=="ideapad_acpi", TEST=="conservation_mode", RUN+="${pkgs.coreutils}/bin/chgrp video /sys$devpath/conservation_mode", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys$devpath/conservation_mode"
        ''
        ++ lib.optional cfg.backlight.enableUdev ''
          ACTION=="add", SUBSYSTEM=="backlight", RUN+="${pkgs.coreutils}/bin/chgrp video /sys/class/backlight/%k/brightness", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys/class/backlight/%k/brightness"
        ''
      )
    );
  };
}
