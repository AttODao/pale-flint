{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.pale-flint;
in
{
  options.programs.pale-flint = {
    enable = lib.mkEnableOption "pale-flint Wayland shell";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      description = "The pale-flint package to install.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];
  };
}
