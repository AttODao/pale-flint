{
  lib,
  stdenvNoCC,
  makeWrapper,
  quickshell,
  coreutils,
  gnugrep,
  gnused,
  jq,
  wl-clipboard,
  iio-sensor-proxy,
  python3,
  grim,
  slurp,
  libnotify,
  dbus,
  bash,
  networkmanager,
  bluez,
  nerd-fonts,
  writeText,
}:

let
  fontconfigFile = writeText "pale-flint-fonts.conf" ''
    <?xml version="1.0"?>
    <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
    <fontconfig>
      <include ignore_missing="yes">/etc/fonts/fonts.conf</include>
      <include ignore_missing="yes">~/.config/fontconfig/fonts.conf</include>
      <dir>${nerd-fonts.symbols-only}/share/fonts</dir>
    </fontconfig>
  '';
in
stdenvNoCC.mkDerivation {
  pname = "pale-flint";
  version = "0.0.1";

  src = lib.cleanSourceWith {
    src = ../.;
    filter =
      path: type:
      let
        rel = lib.removePrefix (toString ../. + "/") (toString path);
      in
      lib.hasPrefix "shell" rel
      || lib.hasPrefix "bin" rel
      || lib.hasPrefix "helpers" rel
      || rel == "LICENSE"
      || rel == "README.md";
  };

  nativeBuildInputs = [ makeWrapper ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/share/pale-flint" "$out/bin"
    cp -r shell "$out/share/pale-flint/shell"
    install -m 0644 "${fontconfigFile}" "$out/share/pale-flint/fonts.conf"

    install -m 0755 bin/pale-flint-ctl "$out/bin/pale-flint-ctl"
    substituteInPlace "$out/bin/pale-flint-ctl" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"
    wrapProgram "$out/bin/pale-flint-ctl" \
      --set-default PALE_FLINT_QS_PATH "$out/share/pale-flint/shell/shell.qml" \
      --prefix PATH : "${
        lib.makeBinPath [
          quickshell
          coreutils
          jq
        ]
      }"

    install -m 0755 helpers/clipboard-daemon "$out/bin/pale-flint-clipboard-daemon"
    substituteInPlace "$out/bin/pale-flint-clipboard-daemon" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"
    wrapProgram "$out/bin/pale-flint-clipboard-daemon" \
      --prefix PATH : "${
        lib.makeBinPath [
          wl-clipboard
          coreutils
          gnugrep
          jq
        ]
      }"

    install -m 0755 helpers/sensor-watch "$out/bin/pale-flint-sensor-watch"
    substituteInPlace "$out/bin/pale-flint-sensor-watch" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"
    wrapProgram "$out/bin/pale-flint-sensor-watch" \
      --prefix PATH : "${
        lib.makeBinPath [
          iio-sensor-proxy
          python3
          coreutils
        ]
      }"

    install -m 0755 helpers/caldav-fetch "$out/bin/pale-flint-caldav-fetch"
    substituteInPlace "$out/bin/pale-flint-caldav-fetch" \
      --replace-quiet "#!/usr/bin/env python3" "#!${python3}/bin/python3"

    install -m 0755 helpers/recorder-run "$out/bin/pale-flint-recorder-run"
    substituteInPlace "$out/bin/pale-flint-recorder-run" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"
    wrapProgram "$out/bin/pale-flint-recorder-run" \
      --prefix PATH : "${
        lib.makeBinPath [
          coreutils
        ]
      }"

    install -m 0755 helpers/screenshot-run "$out/bin/pale-flint-screenshot-run"
    substituteInPlace "$out/bin/pale-flint-screenshot-run" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"
    wrapProgram "$out/bin/pale-flint-screenshot-run" \
      --prefix PATH : "${
        lib.makeBinPath [
          grim
          slurp
          wl-clipboard
          coreutils
        ]
      }"

    install -m 0755 helpers/osk-focus-watch "$out/bin/pale-flint-osk-focus-watch"
    substituteInPlace "$out/bin/pale-flint-osk-focus-watch" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"
    wrapProgram "$out/bin/pale-flint-osk-focus-watch" \
      --prefix PATH : "${
        lib.makeBinPath [
          dbus
          coreutils
        ]
      }"

    install -m 0755 helpers/charge-limit "$out/bin/pale-flint-charge-limit"
    substituteInPlace "$out/bin/pale-flint-charge-limit" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"
    wrapProgram "$out/bin/pale-flint-charge-limit" \
      --prefix PATH : "${
        lib.makeBinPath [
          coreutils
        ]
      }"

    install -m 0755 helpers/power-toggle "$out/bin/pale-flint-power-toggle"
    substituteInPlace "$out/bin/pale-flint-power-toggle" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"
    wrapProgram "$out/bin/pale-flint-power-toggle" \
      --prefix PATH : "${
        lib.makeBinPath [
          bash
          coreutils
          jq
        ]
      }"

    install -m 0755 helpers/bt-pair "$out/bin/pale-flint-bt-pair"
    substituteInPlace "$out/bin/pale-flint-bt-pair" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"
    wrapProgram "$out/bin/pale-flint-bt-pair" \
      --prefix PATH : "${
        lib.makeBinPath [
          bluez
          coreutils
          gnugrep
          gnused
        ]
      }"

    makeWrapper "${quickshell}/bin/quickshell" "$out/bin/pale-flint" \
      --set-default QML_XHR_ALLOW_FILE_READ 1 \
      --set-default QML_XHR_ALLOW_FILE_WRITE 1 \
      --set-default FONTCONFIG_FILE "$out/share/pale-flint/fonts.conf" \
      --add-flags "-p" \
      --add-flags "$out/share/pale-flint/shell/shell.qml" \
      --prefix PATH : "$out/bin:${
        lib.makeBinPath [
          quickshell
          wl-clipboard
          libnotify
          networkmanager
          bluez
          coreutils
          jq
        ]
      }"

    makeWrapper "${quickshell}/bin/quickshell" "$out/bin/pale-flint-greeter-ui" \
      --set-default QML_XHR_ALLOW_FILE_READ 1 \
      --set-default QML_XHR_ALLOW_FILE_WRITE 1 \
      --set-default FONTCONFIG_FILE "$out/share/pale-flint/fonts.conf" \
      --add-flags "-p" \
      --add-flags "$out/share/pale-flint/shell/greeter.qml" \
      --prefix PATH : "$out/bin:${
        lib.makeBinPath [
          quickshell
          python3
          coreutils
        ]
      }"

    runHook postInstall
  '';

  meta = {
    description = "Touch-first Wayland desktop shell and greetd login greeter built on Quickshell";
    homepage = "https://git.attodao.cc/AttODao/pale-flint";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "pale-flint";
  };
}
