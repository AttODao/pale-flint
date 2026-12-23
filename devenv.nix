# SPDX-License-Identifier: GPL-3.0-or-later
{ pkgs, ... }:

{
  packages = [
    pkgs.quickshell
    pkgs.qt6.qtdeclarative
    pkgs.qt6.qtshadertools
    pkgs.nixfmt
    pkgs.jq
  ];

  scripts = {
    fmt.exec = ''
      find . -maxdepth 3 -name '*.nix' -not -path './.devenv*' -exec nixfmt {} +
    '';

    fmt-check.exec = ''
      find . -maxdepth 3 -name '*.nix' -not -path './.devenv*' -exec nixfmt --check {} +
    '';

    lint.exec = ''
      set -euo pipefail
      mapfile -t qml_files < <(find shell -name '*.qml' | sort)
      qmllint -I shell -I "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml" -I "${pkgs.quickshell}/lib/qt-6/qml" "${"$"}{qml_files[@]}"
    '';

    shaders.exec = ''
      set -euo pipefail
      qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 \
        -o shell/components/shaders/chamfer.frag.qsb \
        shell/components/shaders/chamfer.frag
    '';

    test.exec = ''
      set -euo pipefail
      shaders
      sandbox="$(mktemp -d)"
      trap 'rm -rf "$sandbox"' EXIT
      export HOME="$sandbox"
      export XDG_CONFIG_HOME="$sandbox/config"
      export XDG_STATE_HOME="$sandbox/state"
      export QT_QPA_PLATFORM=offscreen
      export QML_XHR_ALLOW_FILE_READ=1
      export QML_XHR_ALLOW_FILE_WRITE=1
      export PALE_FLINT_COMPOSITOR=mock
      export PALE_FLINT_FIXTURE="$PWD/tests/fixtures/default-fixture.json"
      export PALE_FLINT_FUTABA_COLORS="$sandbox/futaba/colors.conf"
      mkdir -p "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" "$sandbox/futaba"
      IMPORT_ARGS=(
        "-import" "shell"
        "-import" "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml"
      )
      if [ -d "${pkgs.quickshell}/lib/qt-6/qml" ]; then
        IMPORT_ARGS+=("-import" "${pkgs.quickshell}/lib/qt-6/qml")
      fi
      IMPORT_ARGS+=("-import" "tests/qml/stubs")
      qmltestrunner -input tests/qml "''${IMPORT_ARGS[@]}"
    '';

    check.exec = ''
      set -euo pipefail
      fmt-check
      lint
      test
    '';

    shots.exec = ''
      set -euo pipefail
      exec bash tests/headless/capture.sh "$@"
    '';

    test-hyprland.exec = ''
      set -euo pipefail
      exec bash tests/headless/run-hyprland-suite.sh "$@"
    '';

    test-visual.exec = ''
      set -euo pipefail
      exec bash tests/headless/visual-diff.sh "$@"
    '';
  };
}
