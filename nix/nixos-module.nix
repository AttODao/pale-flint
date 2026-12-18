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
    enable = lib.mkEnableOption "pale-flint Wayland shell session";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      description = "The pale-flint package to install.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
  };
}
