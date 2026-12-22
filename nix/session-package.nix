# SPDX-License-Identifier: GPL-3.0-or-later
{
  lib,
  stdenvNoCC,
}:

stdenvNoCC.mkDerivation {
  pname = "pale-flint-session";
  version = "0.0.1";

  dontUnpack = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/share/wayland-sessions"
    cat > "$out/share/wayland-sessions/pale-flint.desktop" <<'EOF'
    [Desktop Entry]
    Name=Hyprland (pale-flint)
    Comment=Hyprland Wayland session with the pale-flint shell
    Exec=start-hyprland
    Type=Application
    DesktopNames=Hyprland;pale-flint
    EOF

    runHook postInstall
  '';

  passthru.providedSessions = [ "pale-flint" ];

  meta = {
    description = "Wayland session desktop entry for Hyprland with pale-flint";
    homepage = "https://git.attodao.cc/AttODao/pale-flint";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
  };
}
