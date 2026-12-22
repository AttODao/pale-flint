# SPDX-License-Identifier: GPL-3.0-or-later
{
  lib,
  cfg,
}:

let
  enableTabletGestures =
    if cfg.hyprland.enableTabletGestures == null then
      cfg.profile == "tablet"
    else
      cfg.hyprland.enableTabletGestures;

  enableDefaultMaximizedRule =
    if cfg.hyprland.enableDefaultMaximizedRule == null then
      cfg.profile == "tablet" && cfg.tablet.defaultWindowMode == "maximized"
    else
      cfg.hyprland.enableDefaultMaximizedRule;

  floatingRegex =
    if cfg.tablet.floatingClassPatterns == [ ] then
      "^$"
    else
      "^.*(" + lib.concatStringsSep "|" cfg.tablet.floatingClassPatterns + ").*$";

  ctlBin = "${cfg.package}/bin/pale-flint-ctl";

  gesturesData = builtins.fromJSON (builtins.readFile ../../shell/data/gestures.json);
  gestureShorthands = gesturesData.shorthands;

  binds = [
    {
      chord = "SUPER + SPACE";
      args = "launcher open apps";
    }
    {
      chord = "SUPER + PERIOD";
      args = "launcher open emoji";
    }
    {
      chord = "SUPER + V";
      args = "panel toggle clipboard";
    }
    {
      chord = "SUPER + N";
      args = "panel toggle notifications";
    }
    {
      chord = "SUPER + A";
      args = "panel toggle control-center";
    }
    {
      chord = "SUPER + SLASH";
      args = "panel toggle help";
    }
    {
      chord = "SUPER + L";
      args = "session lock";
      locked = true;
    }
    {
      chord = "SUPER + TAB";
      args = "switcher next";
    }
    {
      chord = "SUPER + SHIFT + TAB";
      args = "switcher prev";
    }
    {
      chord = "SUPER_L";
      args = "switcher confirm";
      release = true;
    }
    {
      chord = "SUPER + F";
      args = "window maximize";
    }
    {
      chord = "SUPER + R";
      args = "window float";
    }
    {
      chord = "SUPER + S";
      args = "window split";
    }
    {
      chord = "SUPER + Backslash";
      args = "slideover toggle";
    }
    {
      chord = "Print";
      args = "screenshot region";
    }
    {
      chord = "SHIFT + Print";
      args = "screenshot annotate";
    }
    {
      chord = "SUPER + Print";
      args = "screenshot fullscreen";
    }
    {
      chord = "SUPER + ALT + R";
      args = "recorder toggle";
    }
    {
      chord = "XF86AudioRaiseVolume";
      args = "audio up";
      locked = true;
    }
    {
      chord = "XF86AudioLowerVolume";
      args = "audio down";
      locked = true;
    }
    {
      chord = "XF86AudioMute";
      args = "audio mute";
      locked = true;
    }
    {
      chord = "XF86AudioMicMute";
      args = "audio mic-mute";
      locked = true;
    }
    {
      chord = "XF86MonBrightnessUp";
      args = "brightness up";
      locked = true;
    }
    {
      chord = "XF86MonBrightnessDown";
      args = "brightness down";
      locked = true;
    }
    {
      chord = "XF86AudioPlay";
      args = "media toggle";
      locked = true;
    }
    {
      chord = "XF86AudioNext";
      args = "media next";
      locked = true;
    }
    {
      chord = "XF86AudioPrev";
      args = "media prev";
      locked = true;
    }
  ];

  formatLuaBind =
    b:
    let
      flags =
        lib.optional (b.locked or false) "locked = true"
        ++ lib.optional (b.release or false) "release = true";
      flagSuffix = lib.optionalString (flags != [ ]) ", { ${lib.concatStringsSep ", " flags} }";
    in
    "  { \"${b.chord}\", M.ctl .. \" ${b.args}\"${flagSuffix} },";

  formatConfBind =
    b:
    let
      parts = lib.splitString " + " b.chord;
      key = lib.last parts;
      mods = lib.concatStringsSep " " (lib.init parts);
      kw =
        "bind" + lib.optionalString (b.locked or false) "l" + lib.optionalString (b.release or false) "r";
    in
    "${kw} = ${mods}, ${key}, exec, ${ctlBin} ${b.args}";

  resolveGestureAction =
    binding:
    let
      trimmed = lib.strings.trim binding;
      lower = lib.toLower trimmed;
    in
    if trimmed == "" || lower == "none" then
      null
    else if lib.hasPrefix "exec:" trimmed then
      let
        rawCmd = lib.strings.trim (lib.removePrefix "exec:" trimmed);
      in
      if rawCmd == "" then
        null
      else
        {
          isExec = true;
          cmd = rawCmd;
        }
    else if gestureShorthands ? ${lower} then
      {
        isExec = false;
        cmd = gestureShorthands.${lower};
      }
    else
      {
        isExec = false;
        cmd = trimmed;
      };

  shortDir =
    d:
    {
      left = "l";
      right = "r";
      up = "u";
      down = "d";
    }
    .${d};

  includeHyprgrassBottomEdge = cfg.tablet.navBarMode == "buttons";

  rawGestureSpecs = [
    {
      kind = "edge";
      origin = "left";
      direction = "right";
      binding = cfg.tablet.gestures.edgeLeft;
    }
    {
      kind = "edge";
      origin = "right";
      direction = "left";
      binding = cfg.tablet.gestures.edgeRight;
    }
    {
      kind = "edge";
      origin = "up";
      direction = "down";
      binding = cfg.tablet.gestures.edgeTop;
    }
    {
      kind = "swipe";
      fingers = 3;
      direction = "up";
      binding = cfg.tablet.gestures.swipe3Up;
    }
    {
      kind = "swipe";
      fingers = 3;
      direction = "down";
      binding = cfg.tablet.gestures.swipe3Down;
    }
    {
      kind = "swipe";
      fingers = 3;
      direction = "left";
      binding = cfg.tablet.gestures.swipe3Left;
    }
    {
      kind = "swipe";
      fingers = 3;
      direction = "right";
      binding = cfg.tablet.gestures.swipe3Right;
    }
    {
      kind = "swipe";
      fingers = 4;
      direction = "up";
      binding = cfg.tablet.gestures.swipe4Up;
    }
    {
      kind = "swipe";
      fingers = 4;
      direction = "down";
      binding = cfg.tablet.gestures.swipe4Down;
    }
  ]
  ++ lib.optionals includeHyprgrassBottomEdge [
    {
      kind = "edge";
      origin = "down";
      direction = "up";
      binding = cfg.tablet.gestures.edgeBottom;
    }
    {
      kind = "edge";
      origin = "down";
      direction = "left";
      binding = cfg.tablet.gestures.bottomLeftCorner;
    }
    {
      kind = "edge";
      origin = "down";
      direction = "right";
      binding = cfg.tablet.gestures.bottomRightCorner;
    }
  ];

  hyprgrassBindingsList = lib.filter (x: x.action != null) (
    map (spec: spec // { action = resolveGestureAction spec.binding; }) rawGestureSpecs
  );

  formatLuaGesture =
    b:
    let
      pattern =
        if b.kind == "edge" then
          "{ kind = \"edge\", origin = \"${b.origin}\", direction = \"${b.direction}\" }"
        else
          "{ kind = \"swipe\", fingers = ${toString b.fingers}, direction = \"${b.direction}\" }";
      cmd =
        if b.action.isExec then
          builtins.toJSON b.action.cmd
        else
          "M.ctl .. " + builtins.toJSON (" " + b.action.cmd);
    in
    "    { pattern = ${pattern}, cmd = ${cmd} },";

  formatConfGesture =
    b:
    let
      pattern =
        if b.kind == "edge" then
          "edge:${shortDir b.origin}:${shortDir b.direction}"
        else
          "swipe:${toString b.fingers}:${shortDir b.direction}";
      cmd = if b.action.isExec then b.action.cmd else "${ctlBin} ${b.action.cmd}";
    in
    "    hyprgrass-bind = , ${pattern}, exec, ${cmd}";

  bindsLua = lib.concatMapStringsSep "\n" formatLuaBind binds;
  bindsConf = lib.concatMapStringsSep "\n" formatConfBind binds;

  hyprgrassBindingsLua = lib.concatMapStringsSep "\n" formatLuaGesture hyprgrassBindingsList;
  hyprgrassBindingsConf = lib.concatMapStringsSep "\n" formatConfGesture hyprgrassBindingsList;

  futabaPluginPath =
    if cfg.tablet.osk.futabaPackage != null then
      "${cfg.tablet.osk.futabaPackage}/lib/hyprland/plugins/libfutaba.so"
    else
      null;

  futabaConfSnippet = lib.optionalString (futabaPluginPath != null) ''

    # Optional futaba split OSK plugin (Architectural Mineral defaults).
    plugin = ${futabaPluginPath}
    plugin {
      futaba {
        blur = false
        opacity = 1.0
        corner_style = chamfer
        show_on_lock = false
        auto_show = ${lib.boolToString cfg.tablet.osk.autoShow}
        auto_hide_delay_ms = ${toString cfg.tablet.osk.hideDelayMs}
        edge_margin = 36
        colors_file = ~/.config/futaba/colors.conf
      }
    }
  '';

  luaText = ''
    -- Generated by pale-flint Home Manager module (programs.pale-flint.hyprland).
    -- Compatible with Hyprland 0.55+ Lua API (0.57+ Lua-only: hl.bind, hl.dsp.exec_cmd, hl.plugin.hyprgrass.bind, hl.window_rule).

    local M = {}

    M.ctl = ${builtins.toJSON ctlBin}

    M.binds = {
    ${bindsLua}
    }

    M.tablet_gestures_enabled = ${lib.boolToString enableTabletGestures}
    M.hyprgrass_binds = {
    ${lib.optionalString enableTabletGestures hyprgrassBindingsLua}
    }

    M.futaba_plugin = ${if futabaPluginPath != null then builtins.toJSON futabaPluginPath else "nil"}
    M.futaba_config = ${
      if futabaPluginPath != null then
        ''
          {
            blur = false,
            opacity = 1.0,
            corner_style = "chamfer",
            show_on_lock = false,
            auto_show = ${lib.boolToString cfg.tablet.osk.autoShow},
            auto_hide_delay_ms = ${toString cfg.tablet.osk.hideDelayMs},
            edge_margin = 36,
            colors_file = "~/.config/futaba/colors.conf",
          }''
      else
        "nil"
    }

    M.default_maximized_enabled = ${lib.boolToString enableDefaultMaximizedRule}
    M.floating_class_regex = ${builtins.toJSON floatingRegex}
    -- Hyprland 0.55+ Lua window_rule tables for floating dialogs/portals/PiP (all profiles).
    -- Dynamic default maximization on tablet is handled solely by runtime TabletWindowService
    -- so Fullscreen <-> Windowed <-> Split <-> Freeform never fights static rules.
    M.window_rule = {
      { match = { class = M.floating_class_regex }, float = true },
      { match = { title = "^(Picture-in-Picture|ピクチャーインピクチャー)$" }, float = true, pin = true },
    }

    function M.apply(hl)
      if not hl then
        return M
      end
      if M.futaba_plugin and hl.plugin and hl.plugin.load then
        hl.plugin.load(M.futaba_plugin)
        if hl.config and M.futaba_config then
          hl.config({ plugin = { futaba = M.futaba_config } })
        end
      end
      if hl.bind and hl.dsp and hl.dsp.exec_cmd then
        for _, b in ipairs(M.binds) do
          if b[3] then
            hl.bind(b[1], hl.dsp.exec_cmd(b[2]), b[3])
          else
            hl.bind(b[1], hl.dsp.exec_cmd(b[2]))
          end
        end
      end
      if M.tablet_gestures_enabled and hl.plugin and hl.plugin.hyprgrass and hl.plugin.hyprgrass.bind and hl.dsp and hl.dsp.exec_cmd then
        for _, g in ipairs(M.hyprgrass_binds) do
          hl.plugin.hyprgrass.bind({ pattern = g.pattern, action = hl.dsp.exec_cmd(g.cmd) })
        end
      end
      if hl.window_rule then
        for _, rule in ipairs(M.window_rule) do
          hl.window_rule(rule)
        end
      end
      return M
    end

    return M
  '';

  confText = ''
    # Generated by pale-flint Home Manager module (programs.pale-flint.hyprland).
    # Compatible with classic Hyprlang Hyprland configs (Hyprland < 0.57; 0.57+ is Lua-only).

    ${bindsConf}
    ${futabaConfSnippet}${
      lib.optionalString (enableTabletGestures && hyprgrassBindingsList != [ ]) ''

        # Optional hyprgrass touch gestures (requires the hyprgrass plugin).
        plugin {
          touch_gestures {
        ${hyprgrassBindingsConf}
          }
        }
      ''
    }
    # Floating dialogs, portals, and Picture-in-Picture rules (Hyprland 0.53-0.56 syntax).
    # Dynamic default maximization on tablet is handled solely by runtime TabletWindowService
    # so Fullscreen <-> Windowed <-> Split <-> Freeform never fights static rules.
    windowrule = float 1, match:class ${floatingRegex}
    windowrule = float 1, pin 1, match:title ^(Picture-in-Picture|ピクチャーインピクチャー)$
  '';
in
{
  lua = luaText;
  conf = confText;
}
