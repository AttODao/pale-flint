{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.pale-flint-greeter;
in
{
  options.services.pale-flint-greeter = {
    enable = lib.mkEnableOption "pale-flint greetd login greeter";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      description = "The pale-flint package providing the greeter.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
  };
}
