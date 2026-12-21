{
  lib,
  stdenvNoCC,
  makeWrapper,
  quickshell,
  coreutils,
  gnugrep,
  gnused,
  jq,
  util-linux,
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

  mkHelper =
    {
      name,
      src,
      interpreter ? "${bash}/bin/bash",
      origShebang ? "#!/usr/bin/env bash",
      path ? [ ],
      suffixOutBin ? false,
      extraWrapArgs ? "",
    }:
    let
      binPath = lib.makeBinPath path;
      wrapArgs =
        lib.optionalString (extraWrapArgs != "") " ${extraWrapArgs}"
        + lib.optionalString (binPath != "") " --prefix PATH : \"${binPath}\""
        + lib.optionalString suffixOutBin " --suffix PATH : \"$out/bin\"";
    in
    ''
      install -m 0755 ${src} "$out/bin/${name}"
      substituteInPlace "$out/bin/${name}" \
        --replace-quiet "${origShebang}" "#!${interpreter}"${
          lib.optionalString (wrapArgs != "") ''

            wrapProgram "$out/bin/${name}"${wrapArgs}''
        }
    '';

  mkQsWrapper =
    {
      name,
      entry,
      path,
    }:
    ''
      makeWrapper "${quickshell}/bin/quickshell" "$out/bin/${name}" \
        --set-default QML_XHR_ALLOW_FILE_READ 1 \
        --set-default QML_XHR_ALLOW_FILE_WRITE 1 \
        --set-default FONTCONFIG_FILE "$out/share/pale-flint/fonts.conf" \
        --add-flags "-p" \
        --add-flags "$out/share/pale-flint/shell/${entry}" \
        --prefix PATH : "$out/bin:${lib.makeBinPath path}"
    '';

  helpers = [
    {
      name = "pale-flint-ctl";
      src = "bin/pale-flint-ctl";
      extraWrapArgs = ''--set-default PALE_FLINT_QS_PATH "$out/share/pale-flint/shell/shell.qml"'';
      path = [
        quickshell
        coreutils
        jq
      ];
    }
    {
      name = "pale-flint-clipboard-daemon";
      src = "helpers/clipboard-daemon";
      path = [
        wl-clipboard
        coreutils
        gnugrep
        jq
        util-linux
      ];
    }
    {
      name = "pale-flint-sensor-watch";
      src = "helpers/sensor-watch";
      path = [
        iio-sensor-proxy
        python3
        coreutils
      ];
    }
    {
      name = "pale-flint-caldav-fetch";
      src = "helpers/caldav-fetch";
      interpreter = "${python3}/bin/python3";
      origShebang = "#!/usr/bin/env python3";
    }
    {
      name = "pale-flint-recorder-run";
      src = "helpers/recorder-run";
      path = [ coreutils ];
    }
    {
      name = "pale-flint-screenshot-run";
      src = "helpers/screenshot-run";
      path = [
        grim
        slurp
        wl-clipboard
        coreutils
      ];
    }
    {
      name = "pale-flint-osk-focus-watch";
      src = "helpers/osk-focus-watch";
      path = [
        dbus
        coreutils
      ];
    }
    {
      name = "pale-flint-charge-limit";
      src = "helpers/charge-limit";
      path = [ coreutils ];
    }
    {
      name = "pale-flint-sleep-watch";
      src = "helpers/sleep-watch";
      path = [
        dbus
        coreutils
        gnugrep
      ];
    }
    {
      name = "pale-flint-power-toggle";
      src = "helpers/power-toggle";
      suffixOutBin = true;
      path = [
        bash
        coreutils
        jq
        util-linux
        python3
      ];
    }
    {
      name = "pale-flint-bt-pair";
      src = "helpers/bt-pair";
      path = [
        bluez
        coreutils
        gnugrep
        gnused
      ];
    }
    {
      name = "pale-flint-droidloom-uninstall";
      src = "helpers/droidloom-uninstall";
      interpreter = "${python3}/bin/python3";
      origShebang = "#!/usr/bin/env python3";
    }
  ];

  qsWrappers = [
    {
      name = "pale-flint";
      entry = "shell.qml";
      path = [
        quickshell
        wl-clipboard
        libnotify
        networkmanager
        bluez
        coreutils
        jq
      ];
    }
    {
      name = "pale-flint-greeter-ui";
      entry = "greeter.qml";
      path = [
        quickshell
        python3
        coreutils
      ];
    }
  ];
in
stdenvNoCC.mkDerivation {
  pname = "pale-flint";
  version = "0.0.1";

  src = lib.cleanSourceWith {
    src = ../.;
    filter =
      path: _type:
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

    ${lib.concatMapStringsSep "\n" mkHelper helpers}
    ${lib.concatMapStringsSep "\n" mkQsWrapper qsWrappers}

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
