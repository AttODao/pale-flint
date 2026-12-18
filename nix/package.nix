{
  lib,
  stdenvNoCC,
  makeWrapper,
  quickshell,
  coreutils,
  gnugrep,
  jq,
  wl-clipboard,
  iio-sensor-proxy,
  bash,
}:

stdenvNoCC.mkDerivation {
  pname = "pale-flint";
  version = "0.1.0";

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

    install -m 0755 bin/pale-flint-ctl "$out/bin/pale-flint-ctl"
    substituteInPlace "$out/bin/pale-flint-ctl" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"
    wrapProgram "$out/bin/pale-flint-ctl" \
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
          coreutils
        ]
      }"

    makeWrapper "${quickshell}/bin/quickshell" "$out/bin/pale-flint" \
      --add-flags "-p" \
      --add-flags "$out/share/pale-flint/shell/shell.qml" \
      --prefix PATH : "$out/bin:${
        lib.makeBinPath [
          quickshell
          wl-clipboard
          coreutils
          jq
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
