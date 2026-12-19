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

    conf_file="$conf_dir/hyprland.lua"
    output_name="''${PALE_FLINT_GREETER_OUTPUT:-}"
    output_scale="''${PALE_FLINT_GREETER_SCALE:-auto}"
    output_transform="''${PALE_FLINT_GREETER_TRANSFORM:-0}"
    cursor_theme="''${XCURSOR_THEME:-}"
    cursor_size="''${XCURSOR_SIZE:-24}"
    power_suspend="''${PALE_FLINT_GREETER_POWER_SUSPEND:-1}"

    if [[ ! "$output_transform" =~ ^[0-7]$ ]]; then
      echo "pale-flint-greeter: invalid PALE_FLINT_GREETER_TRANSFORM '$output_transform' (expected 0-7)" >&2
      exit 1
    fi

    if [[ "$power_suspend" == "1" ]]; then
      power_cmd="pale-flint-power-toggle --suspend"
    elif [[ "$power_suspend" == "0" ]]; then
      power_cmd="pale-flint-power-toggle"
    else
      echo "pale-flint-greeter: invalid PALE_FLINT_GREETER_POWER_SUSPEND '$power_suspend' (expected 0 or 1)" >&2
      exit 1
    fi

    lua_quote() {
      local s="$1"
      s="''${s//\\/\\\\}"
      s="''${s//\"/\\\"}"
      s="''${s//$'\n'/\\n}"
      s="''${s//$'\r'/\\r}"
      s="''${s//$'\t'/\\t}"
      printf '"%s"' "$s"
    }

    lua_scale() {
      local s="$1"
      if [[ "$s" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
        printf '%s' "$s"
      else
        lua_quote "$s"
      fi
    }

    {
      cat <<'LUA_CFG'
    hl.config({
      misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = "0xff0e0e10",
      },
      animations = {
        enabled = false,
      },
      input = {
        follow_mouse = 1,
        touchdevice = {
          enabled = true,
        },
      },
    })
    LUA_CFG
      if [[ -n "$output_name" ]]; then
        printf 'hl.monitor({ output = %s, mode = "preferred", position = "auto", scale = %s, transform = %s })\n' \
          "$(lua_quote "$output_name")" "$(lua_scale "$output_scale")" "$output_transform"
        printf 'hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })\n'
      else
        printf 'hl.monitor({ output = "", mode = "preferred", position = "auto", scale = %s, transform = %s })\n' \
          "$(lua_scale "$output_scale")" "$output_transform"
      fi
      if [[ -n "$cursor_theme" ]]; then
        printf 'hl.env("XCURSOR_THEME", %s)\n' "$(lua_quote "$cursor_theme")"
        printf 'hl.env("HYPRCURSOR_THEME", %s)\n' "$(lua_quote "$cursor_theme")"
      fi
      if [[ -n "$cursor_size" ]]; then
        printf 'hl.env("XCURSOR_SIZE", %s)\n' "$(lua_quote "$cursor_size")"
        printf 'hl.env("HYPRCURSOR_SIZE", %s)\n' "$(lua_quote "$cursor_size")"
      fi
      printf 'hl.bind("XF86PowerOff", hl.dsp.exec_cmd(%s), { locked = true })\n' "$(lua_quote "$power_cmd")"
      printf 'hl.bind("XF86Sleep", hl.dsp.exec_cmd(%s), { locked = true })\n' "$(lua_quote "$power_cmd")"
      cat <<'LUA_RUN'
    hl.bind("switch:on:Lid Switch", hl.dsp.dpms("off"), { locked = true })
    hl.bind("switch:off:Lid Switch", hl.dsp.dpms("on"), { locked = true })
    hl.on("hyprland.start", function()
      hl.exec_cmd("pale-flint-greeter-ui; hyprctl dispatch 'hl.dsp.exit()'")
    end)
    LUA_RUN
    } > "$conf_file"

    if [[ "''${PALE_FLINT_GREETER_PRINT_CONFIG:-0}" == "1" ]]; then
      cat "$conf_file"
      exit 0
    fi

    exec start-hyprland -- -c "$conf_file"
    EOF

    chmod 0755 "$out/bin/pale-flint-greeter"
    substituteInPlace "$out/bin/pale-flint-greeter" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"

    makeWrapper "${pale-flint}/bin/pale-flint-greeter-ui" "$out/bin/pale-flint-greeter-ui" \
      --prefix PATH : "${
        lib.makeBinPath [
          hyprland
          pale-flint
          coreutils
          jq
        ]
      }"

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
