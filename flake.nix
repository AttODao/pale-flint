# SPDX-License-Identifier: GPL-3.0-or-later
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
      overlays.default = final: _prev: {
        pale-flint = final.callPackage ./nix/package.nix { };
        pale-flint-greeter = final.callPackage ./nix/greeter-package.nix {
          pale-flint = final.pale-flint;
        };
        pale-flint-session = final.callPackage ./nix/session-package.nix { };
      };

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
                find ${self} -name '*.nix' -exec nixfmt --check {} +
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
                  pkgs.qt6.qtshadertools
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
                export PALE_FLINT_FIXTURE="$TMPDIR/work/tests/fixtures/default-fixture.json"
                export PALE_FLINT_FUTABA_COLORS="$TMPDIR/futaba/colors.conf"
                mkdir -p "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" "$TMPDIR/futaba" "$TMPDIR/work"
                cp -r "${self}/." "$TMPDIR/work/"
                chmod -R u+w "$TMPDIR/work/shell"
                qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 \
                  -o "$TMPDIR/work/shell/components/shaders/chamfer.frag.qsb" \
                  "$TMPDIR/work/shell/components/shaders/chamfer.frag"
                IMPORT_ARGS=(
                  "-import" "$TMPDIR/work/shell"
                  "-import" "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
                )
                if [ -d "${pkgs.quickshell}/lib/qt-6/qml" ]; then
                  IMPORT_ARGS+=("-import" "${pkgs.quickshell}/lib/qt-6/qml")
                fi
                IMPORT_ARGS+=("-import" "$TMPDIR/work/tests/qml/stubs")
                qmltestrunner -input "$TMPDIR/work/tests/qml" "''${IMPORT_ARGS[@]}"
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
