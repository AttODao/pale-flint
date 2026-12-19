{
  description = "pale-flint — touch-first Wayland desktop shell and greetd greeter (GPL-3.0-or-later)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          pale-flint = pkgs.callPackage ./nix/package.nix { };
          greeter = pkgs.callPackage ./nix/greeter-package.nix {
            inherit pale-flint;
          };
          session = pkgs.callPackage ./nix/session-package.nix { };
        in
        {
          default = pale-flint;
          inherit pale-flint greeter session;
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          moduleChecks = import ./nix/checks.nix {
            inherit self nixpkgs system;
          };
        in
        {
          format =
            pkgs.runCommand "pale-flint-format-check"
              {
                nativeBuildInputs = [ pkgs.nixfmt ];
              }
              ''
                nixfmt --check \
                  ${self}/flake.nix \
                  ${self}/devenv.nix \
                  ${self}/nix/package.nix \
                  ${self}/nix/greeter-package.nix \
                  ${self}/nix/session-package.nix \
                  ${self}/nix/hm-module.nix \
                  ${self}/nix/hm/options-core.nix \
                  ${self}/nix/hm/options-surfaces.nix \
                  ${self}/nix/hm/hyprland.nix \
                  ${self}/nix/nixos-module.nix \
                  ${self}/nix/greeter-module.nix \
                  ${self}/nix/checks.nix
                touch "$out"
              '';

          qml-lint =
            pkgs.runCommand "pale-flint-qml-lint"
              {
                nativeBuildInputs = [
                  pkgs.qt6.qtdeclarative
                  pkgs.quickshell
                ];
              }
              ''
                set -euo pipefail
                export HOME="$TMPDIR"
                if grep -rnE 'font\.pixelSize:[[:space:]]*[0-9]+\.[0-9]+' ${self}/shell; then
                  echo "ERROR: fractional font.pixelSize literals are not allowed in QML (Qt requires int)" >&2
                  exit 1
                fi
                QML_ARGS=(
                  "-I" "${self}/shell"
                  "-I" "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
                )
                if [ -d "${pkgs.quickshell}/lib/qt-6/qml" ]; then
                  QML_ARGS+=("-I" "${pkgs.quickshell}/lib/qt-6/qml")
                fi
                mapfile -t qml_files < <(find ${self}/shell -name '*.qml' | sort)
                qmllint "''${QML_ARGS[@]}" "''${qml_files[@]}"
                touch "$out"
              '';

          qml-tests =
            pkgs.runCommand "pale-flint-qml-tests"
              {
                nativeBuildInputs = [
                  pkgs.qt6.qtdeclarative
                  pkgs.qt6.qtbase
                  pkgs.quickshell
                ];
              }
              ''
                set -euo pipefail
                export HOME="$TMPDIR"
                export XDG_CONFIG_HOME="$TMPDIR/config"
                export XDG_STATE_HOME="$TMPDIR/state"
                export QT_QPA_PLATFORM=offscreen
                export QML_XHR_ALLOW_FILE_READ=1
                export QML_XHR_ALLOW_FILE_WRITE=1
                export PALE_FLINT_COMPOSITOR=mock
                export PALE_FLINT_FIXTURE="${self}/tests/fixtures/default-fixture.json"
                export PALE_FLINT_FUTABA_COLORS="$TMPDIR/futaba/colors.conf"
                mkdir -p "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" "$TMPDIR/futaba"
                IMPORT_ARGS=(
                  "-import" "${self}/shell"
                  "-import" "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
                )
                if [ -d "${pkgs.quickshell}/lib/qt-6/qml" ]; then
                  IMPORT_ARGS+=("-import" "${pkgs.quickshell}/lib/qt-6/qml")
                fi
                IMPORT_ARGS+=("-import" "${self}/tests/qml/stubs")
                qmltestrunner -input "${self}/tests/qml" "''${IMPORT_ARGS[@]}"
                touch "$out"
              '';
        }
        // moduleChecks
      );

      nixosModules = {
        default = import ./nix/nixos-module.nix;
        greeter = import ./nix/greeter-module.nix;
      };

      homeManagerModules = {
        default = import ./nix/hm-module.nix;
      };
    };
}
