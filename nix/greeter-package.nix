{
  lib,
  stdenvNoCC,
  makeWrapper,
  pale-flint,
  hyprland,
  bash,
  coreutils,
  jq,
}:

stdenvNoCC.mkDerivation {
  pname = "pale-flint-greeter";
  version = pale-flint.version or "0.0.1";

  dontUnpack = true;
  dontBuild = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin"

    cat > "$out/bin/pale-flint-greeter" <<'EOF'
    #!/usr/bin/env bash
    set -euo pipefail

    if [[ "''${PALE_FLINT_GREETER_DIRECT:-0}" == "1" ]]; then
      exec pale-flint-greeter-ui "$@"
    fi

    runtime_dir="''${XDG_RUNTIME_DIR:-/tmp}"
    conf_dir="$(mktemp -d "$runtime_dir/pale-flint-greeter.XXXXXX")"
    trap 'rm -rf "$conf_dir"' EXIT

    conf_file="$conf_dir/hyprland.conf"
    output_name="''${PALE_FLINT_GREETER_OUTPUT:-}"
    output_scale="''${PALE_FLINT_GREETER_SCALE:-auto}"
    output_transform="''${PALE_FLINT_GREETER_TRANSFORM:-0}"
    cursor_theme="''${XCURSOR_THEME:-}"
    cursor_size="''${XCURSOR_SIZE:-24}"

    {
      echo "misc {"
      echo "  disable_hyprland_logo = true"
      echo "  disable_splash_rendering = true"
      echo "  force_default_wallpaper = 0"
      echo "  background_color = 0x0e0e10"
      echo "}"
      echo "animations {"
      echo "  enabled = false"
      echo "}"
      echo "input {"
      echo "  follow_mouse = 1"
      echo "  touchdevice {"
      echo "    enabled = true"
      echo "  }"
      echo "}"
      if [[ -n "$output_name" ]]; then
        echo "monitor = $output_name, preferred, auto, $output_scale, transform, $output_transform"
        echo "monitor = , preferred, auto, auto"
      else
        echo "monitor = , preferred, auto, $output_scale, transform, $output_transform"
      fi
      if [[ -n "$cursor_theme" ]]; then
        echo "env = XCURSOR_THEME,$cursor_theme"
        echo "env = HYPRCURSOR_THEME,$cursor_theme"
      fi
      if [[ -n "$cursor_size" ]]; then
        echo "env = XCURSOR_SIZE,$cursor_size"
        echo "env = HYPRCURSOR_SIZE,$cursor_size"
      fi
      echo "exec-once = pale-flint-greeter-ui; hyprctl dispatch exit"
    } > "$conf_file"

    exec Hyprland -c "$conf_file"
    EOF

    chmod 0755 "$out/bin/pale-flint-greeter"
    substituteInPlace "$out/bin/pale-flint-greeter" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"

    makeWrapper "${pale-flint}/bin/pale-flint-greeter-ui" "$out/bin/pale-flint-greeter-ui"

    wrapProgram "$out/bin/pale-flint-greeter" \
      --prefix PATH : "$out/bin:${
        lib.makeBinPath [
          hyprland
          pale-flint
          coreutils
          jq
        ]
      }"

    runHook postInstall
  '';

  meta = {
    description = "Minimal Hyprland-hosted greetd login greeter launcher for pale-flint";
    homepage = "https://git.attodao.cc/AttODao/pale-flint";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "pale-flint-greeter";
  };
}
