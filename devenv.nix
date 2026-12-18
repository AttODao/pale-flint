{ pkgs, ... }:

{
  packages = [
    pkgs.quickshell
    pkgs.qt6.qtdeclarative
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

    test.exec = ''
      set -euo pipefail
      QT_QPA_PLATFORM=offscreen \
      QML_XHR_ALLOW_FILE_READ=1 \
      QML_XHR_ALLOW_FILE_WRITE=1 \
      PALE_FLINT_COMPOSITOR=mock \
      PALE_FLINT_FIXTURE="$PWD/tests/fixtures/default-fixture.json" \
        qmltestrunner -input tests/qml -import shell -import "${pkgs.qt6.qtdeclarative}/lib/qt-6/qml" -import "${pkgs.quickshell}/lib/qt-6/qml"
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
  };
}
