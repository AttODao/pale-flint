# SPDX-License-Identifier: GPL-3.0-or-later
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

    # The greeter runs as the greetd user, which often has no writable HOME
    # (e.g. /var/empty). Point the XDG dirs at our temp dir so helpers such as
    # wireplumber stop failing on unwritable cache/state paths.
    if [[ -z "''${HOME:-}" || ! -w "''${HOME:-}" ]]; then
      mkdir -p "$conf_dir/cache" "$conf_dir/state" "$conf_dir/config" "$conf_dir/data"
      export XDG_CACHE_HOME="''${XDG_CACHE_HOME:-$conf_dir/cache}"
      export XDG_STATE_HOME="''${XDG_STATE_HOME:-$conf_dir/state}"
      export XDG_CONFIG_HOME="''${XDG_CONFIG_HOME:-$conf_dir/config}"
      export XDG_DATA_HOME="''${XDG_DATA_HOME:-$conf_dir/data}"
    fi

    conf_format="''${PALE_FLINT_GREETER_CONFIG_FORMAT:-auto}"
    case "$conf_format" in
      auto)
        ver_out="$("''${PALE_FLINT_GREETER_HYPRLAND_BIN:-Hyprland}" --version 2>/dev/null || true)"
        if [[ "$ver_out" =~ Hyprland[[:space:]]+v?([0-9]+)\.([0-9]+) ]] || [[ "$ver_out" =~ ([0-9]+)\.([0-9]+) ]]; then
          hl_major="''${BASH_REMATCH[1]}"
          hl_minor="''${BASH_REMATCH[2]}"
          if ((hl_major > 0 || hl_minor >= 55)); then
            conf_format="lua"
          else
            conf_format="conf"
          fi
        else
          conf_format="conf"
        fi
        ;;
      lua | conf) ;;
      *)
        echo "pale-flint-greeter: invalid PALE_FLINT_GREETER_CONFIG_FORMAT '$conf_format' (expected auto, lua, or conf)" >&2
        exit 1
        ;;
    esac

    if [[ "$conf_format" == "lua" ]]; then
      conf_file="$conf_dir/hyprland.lua"
    else
      conf_file="$conf_dir/hyprland.conf"
    fi
    cfg_file="''${PALE_FLINT_GREETER_CONFIG:-/etc/pale-flint/greeter.json}"

    json_output=""
    json_scale=""
    json_transform=""
    json_power_suspend=""
    json_suspend_on_ac=""
    json_disable_input_dpms_wake=""
    json_lid_switch=""

    if [[ -n "$cfg_file" && -r "$cfg_file" ]]; then
      json_output="$(jq -r 'if .greeter.output == null then empty else .greeter.output end' "$cfg_file" 2>/dev/null || true)"
      json_scale="$(jq -r 'if .greeter.scale == null then empty else .greeter.scale end' "$cfg_file" 2>/dev/null || true)"
      json_transform="$(jq -r 'if .greeter.transform == null then empty else .greeter.transform end' "$cfg_file" 2>/dev/null || true)"
      json_power_suspend="$(jq -r 'if .greeter.powerButtonSuspend == null then empty elif .greeter.powerButtonSuspend == true then "1" elif .greeter.powerButtonSuspend == false then "0" else .greeter.powerButtonSuspend end' "$cfg_file" 2>/dev/null || true)"
      json_suspend_on_ac="$(jq -r 'if .greeter.suspendOnAc == null then empty elif .greeter.suspendOnAc == true then "1" elif .greeter.suspendOnAc == false then "0" else .greeter.suspendOnAc end' "$cfg_file" 2>/dev/null || true)"
      json_disable_input_dpms_wake="$(jq -r 'if .greeter.disableInputDpmsWake == null then empty elif .greeter.disableInputDpmsWake == true then "1" elif .greeter.disableInputDpmsWake == false then "0" else .greeter.disableInputDpmsWake end' "$cfg_file" 2>/dev/null || true)"
      json_lid_switch="$(jq -r 'if .greeter.lidSwitch.enable == null then empty elif .greeter.lidSwitch.enable == true then "1" elif .greeter.lidSwitch.enable == false then "0" else .greeter.lidSwitch.enable end' "$cfg_file" 2>/dev/null || true)"
    fi

    output_name="''${PALE_FLINT_GREETER_OUTPUT-$json_output}"
    output_scale="''${PALE_FLINT_GREETER_SCALE:-''${json_scale:-auto}}"
    output_transform="''${PALE_FLINT_GREETER_TRANSFORM:-''${json_transform:-0}}"
    cursor_theme="''${XCURSOR_THEME:-}"
    cursor_size="''${XCURSOR_SIZE:-24}"
    power_suspend="''${PALE_FLINT_GREETER_POWER_SUSPEND:-''${json_power_suspend:-1}}"
    suspend_on_ac="''${PALE_FLINT_GREETER_SUSPEND_ON_AC:-''${json_suspend_on_ac:-1}}"
    disable_input_dpms_wake="''${PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE:-''${json_disable_input_dpms_wake:-0}}"
    lid_switch="''${PALE_FLINT_GREETER_LID_SWITCH:-''${json_lid_switch:-1}}"

    if [[ ! "$output_transform" =~ ^[0-7]$ ]]; then
      echo "pale-flint-greeter: invalid PALE_FLINT_GREETER_TRANSFORM '$output_transform' (expected 0-7)" >&2
      exit 1
    fi

    if [[ "$suspend_on_ac" != "0" && "$suspend_on_ac" != "1" ]]; then
      echo "pale-flint-greeter: invalid PALE_FLINT_GREETER_SUSPEND_ON_AC '$suspend_on_ac' (expected 0 or 1)" >&2
      exit 1
    fi

    if [[ "$power_suspend" == "1" ]]; then
      power_press_cmd="pale-flint-power-toggle --press --wake"
      if [[ "$suspend_on_ac" == "0" ]]; then
        power_release_cmd="pale-flint-power-toggle --release --suspend --no-suspend-on-ac"
      else
        power_release_cmd="pale-flint-power-toggle --release --suspend"
      fi
    elif [[ "$power_suspend" == "0" ]]; then
      power_press_cmd="pale-flint-power-toggle --press --wake"
      power_release_cmd="pale-flint-power-toggle --release"
    else
      echo "pale-flint-greeter: invalid PALE_FLINT_GREETER_POWER_SUSPEND '$power_suspend' (expected 0 or 1)" >&2
      exit 1
    fi

    if [[ "$disable_input_dpms_wake" != "0" && "$disable_input_dpms_wake" != "1" ]]; then
      echo "pale-flint-greeter: invalid PALE_FLINT_GREETER_DISABLE_INPUT_DPMS_WAKE '$disable_input_dpms_wake' (expected 0 or 1)" >&2
      exit 1
    fi

    if [[ "$lid_switch" != "0" && "$lid_switch" != "1" ]]; then
      echo "pale-flint-greeter: invalid PALE_FLINT_GREETER_LID_SWITCH '$lid_switch' (expected 0 or 1)" >&2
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

    conf_value() {
      local s="$1"
      s="''${s//$'\n'/ }"
      s="''${s//$'\r'/ }"
      printf '%s' "$s"
    }

    if [[ "$conf_format" == "lua" ]]; then
      {
        cat <<'LUA_CFG_HEAD'
    hl.config({
      misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = "0xff0e0e10",
    LUA_CFG_HEAD
        if [[ "$disable_input_dpms_wake" == "1" ]]; then
          cat <<'LUA_CFG_NO_WAKE'
        mouse_move_enables_dpms = false,
        key_press_enables_dpms = false,
    LUA_CFG_NO_WAKE
        fi
        cat <<'LUA_CFG_TAIL'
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
    LUA_CFG_TAIL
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
        printf 'hl.bind("XF86PowerOff", hl.dsp.exec_cmd(%s), { locked = true })\n' "$(lua_quote "$power_press_cmd")"
        printf 'hl.bind("XF86PowerOff", hl.dsp.exec_cmd(%s), { locked = true, release = true })\n' "$(lua_quote "$power_release_cmd")"
        printf 'hl.bind("XF86Sleep", hl.dsp.exec_cmd(%s), { locked = true })\n' "$(lua_quote "$power_press_cmd")"
        printf 'hl.bind("XF86Sleep", hl.dsp.exec_cmd(%s), { locked = true, release = true })\n' "$(lua_quote "$power_release_cmd")"
        if [[ "$lid_switch" == "1" ]]; then
          cat <<'LUA_LID'
    hl.bind("switch:on:Lid Switch", hl.dsp.dpms({ action = "off" }), { locked = true })
    hl.bind("switch:off:Lid Switch", hl.dsp.dpms({ action = "on" }), { locked = true })
    LUA_LID
        fi
        cat <<'LUA_RUN'
    hl.on("hyprland.start", function()
      hl.exec_cmd("pale-flint-greeter-ui; hyprctl dispatch 'hl.dsp.exit()'")
    end)
    LUA_RUN
      } > "$conf_file"
    else
      {
        cat <<'CONF_HEAD'
    misc {
      disable_hyprland_logo = true
      disable_splash_rendering = true
      force_default_wallpaper = 0
      background_color = 0xff0e0e10
    CONF_HEAD
        if [[ "$disable_input_dpms_wake" == "1" ]]; then
          cat <<'CONF_NO_WAKE'
      mouse_move_enables_dpms = false
      key_press_enables_dpms = false
    CONF_NO_WAKE
        fi
        cat <<'CONF_TAIL'
    }
    animations {
      enabled = false
    }
    input {
      follow_mouse = 1
      touchdevice {
        enabled = true
      }
    }
    CONF_TAIL
        if [[ -n "$output_name" ]]; then
          printf 'monitor = %s,preferred,auto,%s,transform,%s\n' \
            "$(conf_value "$output_name")" "$(conf_value "$output_scale")" "$output_transform"
          printf 'monitor = ,preferred,auto,auto\n'
        else
          printf 'monitor = ,preferred,auto,%s,transform,%s\n' \
            "$(conf_value "$output_scale")" "$output_transform"
        fi
        if [[ -n "$cursor_theme" ]]; then
          printf 'env = XCURSOR_THEME,%s\n' "$(conf_value "$cursor_theme")"
          printf 'env = HYPRCURSOR_THEME,%s\n' "$(conf_value "$cursor_theme")"
        fi
        if [[ -n "$cursor_size" ]]; then
          printf 'env = XCURSOR_SIZE,%s\n' "$(conf_value "$cursor_size")"
          printf 'env = HYPRCURSOR_SIZE,%s\n' "$(conf_value "$cursor_size")"
        fi
        printf 'bindl = , XF86PowerOff, exec, %s\n' "$(conf_value "$power_press_cmd")"
        printf 'bindlr = , XF86PowerOff, exec, %s\n' "$(conf_value "$power_release_cmd")"
        printf 'bindl = , XF86Sleep, exec, %s\n' "$(conf_value "$power_press_cmd")"
        printf 'bindlr = , XF86Sleep, exec, %s\n' "$(conf_value "$power_release_cmd")"
        if [[ "$lid_switch" == "1" ]]; then
          cat <<'CONF_LID'
    bindl = , switch:on:Lid Switch, dpms, off
    bindl = , switch:off:Lid Switch, dpms, on
    CONF_LID
        fi
        printf 'exec-once = pale-flint-greeter-ui; hyprctl dispatch exit\n'
      } > "$conf_file"
    fi

    if [[ "''${PALE_FLINT_GREETER_PRINT_CONFIG:-0}" == "1" ]]; then
      cat "$conf_file"
      exit 0
    fi

    if command -v start-hyprland >/dev/null 2>&1; then
      exec start-hyprland -- -c "$conf_file"
    fi
    exec Hyprland -c "$conf_file"
    EOF

    chmod 0755 "$out/bin/pale-flint-greeter"
    substituteInPlace "$out/bin/pale-flint-greeter" \
      --replace-quiet "#!/usr/bin/env bash" "#!${bash}/bin/bash"

    ln -s "${pale-flint}/bin/pale-flint-greeter-ui" "$out/bin/pale-flint-greeter-ui"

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
