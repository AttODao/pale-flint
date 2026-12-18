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
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    services.displayManager.sessionPackages = lib.mkIf cfg.session.enable [
      cfg.sessionPackage
    ];

    programs.gpu-screen-recorder.enable = lib.mkIf cfg.screenRecorder.enableGsr true;

    hardware.sensor.iio.enable = lib.mkIf cfg.sensors.enable true;
  };
}
