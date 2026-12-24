# SPDX-License-Identifier: GPL-3.0-or-later
{
  lib,
  stdenv,
  buildGoModule,
  cmake,
  makeWrapper,
  quickshell,
  coreutils,
  findutils,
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
  pipewire,
  hyprsunset ? null,
  zenity ? null,
  glib ? null,
  procps ? null,
  systemd ? null,
  polkit ? null,
  _7zz,
  libarchive,
  zstd,
  gnutar,
  gzip,
  xz,
  bzip2,
  openssh,
  samba,
  libsecret,
  udisks2,
  xdg-utils,
  nerd-fonts,
  qt6,
  writeText,
}:

let
  qsVersion = quickshell.version or "";
  minQsVersion = "0.3.2";
  qsVersionOk =
    qsVersion == ""
    || lib.hasPrefix "0-unstable" qsVersion
    || lib.versionAtLeast qsVersion minQsVersion;

  fontconfigFile = writeText "pale-flint-fonts.conf" ''
    <?xml version="1.0"?>
    <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
    <fontconfig>
      <include ignore_missing="yes">/etc/fonts/fonts.conf</include>
      <include ignore_missing="yes">~/.config/fontconfig/fonts.conf</include>
      <dir prefix="xdg">fonts</dir>
      <dir>${nerd-fonts.symbols-only}/share/fonts</dir>
      <dir>${nerd-fonts.inconsolata}/share/fonts</dir>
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
        --run 'if [ -z "''${PALE_FLINT_FONTCONFIG_SAVED:-}" ]; then export PALE_FLINT_FONTCONFIG_SAVED=1; if [ -n "''${FONTCONFIG_FILE+x}" ]; then export PALE_FLINT_ORIG_FONTCONFIG_FILE="''${FONTCONFIG_FILE}"; else export PALE_FLINT_ORIG_FONTCONFIG_UNSET=1; fi; fi' \
        --set-default QML_XHR_ALLOW_FILE_READ 1 \
        --set-default QML_XHR_ALLOW_FILE_WRITE 1 \
        --set-default FONTCONFIG_FILE "$out/share/pale-flint/fonts.conf" \
        --add-flags "-p" \
        --add-flags "$out/share/pale-flint/shell/${entry}" \
        --prefix PATH : "$out/bin:${lib.makeBinPath path}"
    '';

  paleFlintd = buildGoModule {
    pname = "pale-flintd";
    version = "0.0.1";
    src = lib.cleanSource ../daemon;
    vendorHash = null;
    subPackages = [ "cmd/pale-flintd" ];
    env.CGO_ENABLED = 0;
    ldflags = [
      "-s"
      "-w"
    ];
    doCheck = false;
  };

  paleFlintApps = stdenv.mkDerivation {
    pname = "pale-flint-apps";
    version = "0.0.1";
    src = lib.cleanSource ../apps;
    nativeBuildInputs = [
      cmake
      qt6.wrapQtAppsHook
    ];
    buildInputs = [
      qt6.qtbase
      qt6.qtdeclarative
      qt6.qtwayland
    ];
    cmakeFlags = [
      "-DBUILD_TESTING=OFF"
    ];
  };

  mkAppWrapper =
    {
      name,
      app ? null,
      path ? [ ],
    }:
    ''
      makeWrapper "${paleFlintApps}/bin/pale-flint-apps" "$out/bin/${name}" \
        --run 'if [ -z "''${PALE_FLINT_FONTCONFIG_SAVED:-}" ]; then export PALE_FLINT_FONTCONFIG_SAVED=1; if [ -n "''${FONTCONFIG_FILE+x}" ]; then export PALE_FLINT_ORIG_FONTCONFIG_FILE="''${FONTCONFIG_FILE}"; else export PALE_FLINT_ORIG_FONTCONFIG_UNSET=1; fi; fi' \
        --set-default QML_XHR_ALLOW_FILE_READ 1 \
        --set-default QML_XHR_ALLOW_FILE_WRITE 1 \
        --set-default FONTCONFIG_FILE "$out/share/pale-flint/fonts.conf" \
        --set-default PALE_FLINT_SHELL_DIR "$out/share/pale-flint/shell"${
          lib.optionalString (app != null) ''
            \
                    --add-flags "--app" \
                    --add-flags "${app}"''
        } \
        --prefix PATH : "$out/bin:${lib.makeBinPath path}"
    '';

  helpers = [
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
      name = "pale-flint-notify-chime";
      src = "helpers/notify-chime";
      extraWrapArgs = ''--suffix PATH : "${lib.makeBinPath [ pipewire ]}"'';
      path = [
        coreutils
        util-linux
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
    {
      name = "pale-flint-pick-wallpaper";
      src = "helpers/pick-wallpaper";
      interpreter = "${python3}/bin/python3";
      origShebang = "#!/usr/bin/env python3";
      suffixOutBin = true;
      path = [
        coreutils
      ]
      ++ lib.optional (zenity != null) zenity
      ++ lib.optional (glib != null) glib;
    }
    {
      name = "pale-flint-sysmon-probe";
      src = "helpers/sysmon-probe";
      interpreter = "${python3}/bin/python3";
      origShebang = "#!/usr/bin/env python3";
      path = [
        coreutils
        util-linux
      ]
      ++ lib.optional (systemd != null) systemd;
    }
    {
      name = "pale-flint-sysmon-cleanup";
      src = "helpers/sysmon-cleanup";
      interpreter = "${python3}/bin/python3";
      origShebang = "#!/usr/bin/env python3";
      path = [
        coreutils
        util-linux
      ]
      ++ lib.optional (systemd != null) systemd;
    }
    {
      name = "pale-flint-files-fs";
      src = "helpers/files-fs";
      interpreter = "${python3}/bin/python3";
      origShebang = "#!/usr/bin/env python3";
      path = [
        coreutils
        findutils
        udisks2
        xdg-utils
      ];
    }
    {
      name = "pale-flint-files-archive";
      src = "helpers/files-archive";
      interpreter = "${python3}/bin/python3";
      origShebang = "#!/usr/bin/env python3";
      path = [
        _7zz
        libarchive
        zstd
        gnutar
        gzip
        xz
        bzip2
        coreutils
      ];
    }
    {
      name = "pale-flint-files-remote";
      src = "helpers/files-remote";
      interpreter = "${python3}/bin/python3";
      origShebang = "#!/usr/bin/env python3";
      path = [
        openssh
        samba
        libsecret
        coreutils
      ];
    }
    {
      name = "pale-flint-files-opencloud";
      src = "helpers/files-opencloud";
      interpreter = "${python3}/bin/python3";
      origShebang = "#!/usr/bin/env python3";
      path = [
        libsecret
        xdg-utils
        coreutils
      ];
    }
    # pale-flint-files-sync is installed below as a thin wrapper around pale-flintd files-sync.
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
        findutils
        jq
      ]
      ++ lib.optional (hyprsunset != null) hyprsunset;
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
    {
      name = "pale-flint-lock";
      entry = "lock.qml";
      path = [
        quickshell
        coreutils
      ]
      ++ lib.optional (systemd != null) systemd;
    }
  ];

  appWrappers = [
    {
      name = "pale-flint-apps";
      path = [
        coreutils
        util-linux
        xdg-utils
      ];
    }
    {
      name = "pale-flint-files";
      app = "files";
      path = [
        coreutils
        findutils
        wl-clipboard
        xdg-utils
      ];
    }
    {
      name = "pale-flint-sysmon";
      app = "sysmon";
      path = [
        coreutils
        util-linux
      ]
      ++ lib.optional (procps != null) procps;
    }
    {
      name = "pale-flint-settings";
      app = "settings";
      path = [
        coreutils
      ];
    }
    {
      name = "pale-flint-clock";
      app = "clock";
      path = [
        coreutils
        wl-clipboard
      ];
    }
    {
      name = "pale-flint-calendar";
      app = "calendar";
      path = [
        coreutils
        wl-clipboard
      ];
    }
  ];
in
assert lib.assertMsg qsVersionOk
  "pale-flint requires quickshell >= ${minQsVersion} (found ${qsVersion}). Use the flake's nixpkgs input or overlay a newer quickshell package.";
stdenv.mkDerivation {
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
      || lib.hasPrefix "cmd" rel
      || lib.hasPrefix "helpers" rel
      || rel == "LICENSE"
      || rel == "README.md";
  };

  nativeBuildInputs = [
    makeWrapper
    qt6.qtshadertools
  ];

  dontBuild = true;
  dontWrapQtApps = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/share/pale-flint" "$out/share/applications" "$out/share/icons/hicolor/scalable/apps" "$out/bin"
    cp -r shell "$out/share/pale-flint/shell"
    chmod -R u+w "$out/share/pale-flint/shell"
    qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 \
      -o "$out/share/pale-flint/shell/components/shaders/chamfer.frag.qsb" \
      "$out/share/pale-flint/shell/components/shaders/chamfer.frag"
    "$CC" -O2 -Wall -Wextra -Werror \
      -DPALE_FLINT_DEFAULT_QS_PATH="\"$out/share/pale-flint/shell/shell.qml\"" \
      -DPALE_FLINT_DEFAULT_QS_BIN="\"${quickshell}/bin/qs\"" \
      -o "$out/bin/pale-flint-ctl" cmd/pale-flint-ctl/main.c
    install -m 0755 "${paleFlintd}/bin/pale-flintd" "$out/bin/pale-flintd"
    wrapProgram "$out/bin/pale-flintd" \
      --set-default PALE_FLINT_SOUND_DIR "$out/share/pale-flint/sounds" \
      --prefix PATH : "${
        lib.makeBinPath [
          wl-clipboard
          _7zz
          libarchive
          xz
          udisks2
          libsecret
          pipewire
          xdg-utils
          coreutils
        ]
      }"
    cat > "$out/bin/pale-flint-files-sync" <<EOF
    #!${bash}/bin/bash
    exec "$out/bin/pale-flintd" files-sync "\$@"
    EOF
    chmod 0755 "$out/bin/pale-flint-files-sync"
    install -Dm0644 shell/assets/icons/cc.attodao.PaleFlint.Settings.svg "$out/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Settings.svg"
    install -Dm0644 shell/assets/icons/cc.attodao.PaleFlint.SystemMonitor.svg "$out/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.SystemMonitor.svg"
    install -Dm0644 shell/assets/icons/cc.attodao.PaleFlint.Files.svg "$out/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Files.svg"
    install -Dm0644 shell/assets/icons/cc.attodao.PaleFlint.ClockCalendar.svg "$out/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.ClockCalendar.svg"
    install -Dm0644 shell/assets/icons/cc.attodao.PaleFlint.Clock.svg "$out/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Clock.svg"
    install -Dm0644 shell/assets/icons/cc.attodao.PaleFlint.Calendar.svg "$out/share/icons/hicolor/scalable/apps/cc.attodao.PaleFlint.Calendar.svg"
    install -m 0644 "${fontconfigFile}" "$out/share/pale-flint/fonts.conf"
    cat > "$out/share/applications/cc.attodao.PaleFlint.Settings.desktop" <<'EOF'
    [Desktop Entry]
    Type=Application
    Name=Settings
    Name[ja]=設定
    Comment=pale-flint System & Shell Settings
    Comment[ja]=pale-flint のシステム・シェル設定
    Exec=pale-flint-ctl settings open
    Icon=cc.attodao.PaleFlint.Settings
    Terminal=false
    Categories=Settings;DesktopSettings;
    StartupWMClass=cc.attodao.PaleFlint.Settings
    Keywords=settings;preferences;config;wifi;bluetooth;audio;display;power;設定;
    EOF
    cat > "$out/share/applications/cc.attodao.PaleFlint.SystemMonitor.desktop" <<'EOF'
    [Desktop Entry]
    Type=Application
    Name=System Monitor
    Name[ja]=システムモニタ
    Comment=pale-flint System Monitor & Storage Cleanup
    Comment[ja]=pale-flint システムモニタ・ストレージクリーンアップ
    Exec=pale-flint-ctl sysmon open
    Icon=cc.attodao.PaleFlint.SystemMonitor
    Terminal=false
    Categories=System;Monitor;
    StartupWMClass=cc.attodao.PaleFlint.SystemMonitor
    Keywords=system;monitor;cpu;memory;process;storage;cleanup;nix;システムモニタ;クリーンアップ;
    EOF
    cat > "$out/share/applications/cc.attodao.PaleFlint.Files.desktop" <<'EOF'
    [Desktop Entry]
    Type=Application
    Name=Files
    Name[ja]=ファイル
    Comment=pale-flint File Browser, Archive Manager & OpenCloud Client
    Comment[ja]=pale-flint ファイルブラウザ・アーカイブ・OpenCloud クライアント
    Exec=pale-flint-ctl files open %U
    Icon=cc.attodao.PaleFlint.Files
    Terminal=false
    Categories=System;FileTools;FileManager;Utility;Archiving;
    MimeType=inode/directory;application/zip;application/x-tar;application/gzip;application/x-compressed-tar;application/x-xz-compressed-tar;application/x-bzip2-compressed-tar;application/zstd;application/x-zstd-compressed-tar;application/x-7z-compressed;application/vnd.rar;application/x-rar;
    StartupWMClass=cc.attodao.PaleFlint.Files
    Keywords=files;folders;browser;archive;zip;tar;7z;opencloud;sftp;smb;webdav;ファイル;圧縮;展開;共有;
    EOF
    cat > "$out/share/applications/cc.attodao.PaleFlint.Calendar.desktop" <<'EOF'
    [Desktop Entry]
    Type=Application
    Name=Calendar
    Name[ja]=カレンダー
    Comment=pale-flint Offline-First Calendar & CalDAV Client
    Comment[ja]=pale-flint オフライン対応カレンダー・CalDAV クライアント
    Exec=pale-flint-ctl calendar open %U
    Icon=cc.attodao.PaleFlint.Calendar
    Terminal=false
    Categories=Office;Calendar;
    MimeType=text/calendar;
    StartupWMClass=cc.attodao.PaleFlint.ClockCalendar
    Keywords=calendar;schedule;events;ics;caldav;holiday;カレンダー;予定;祝日;
    EOF
    cat > "$out/share/applications/cc.attodao.PaleFlint.Clock.desktop" <<'EOF'
    [Desktop Entry]
    Type=Application
    Name=Clock
    Name[ja]=時計
    Comment=pale-flint World Clock, Alarms, Timers, Focus & Stopwatch
    Comment[ja]=pale-flint 世界時計・アラーム・タイマー・集中・ストップウォッチ
    Exec=pale-flint-ctl clock open
    Icon=cc.attodao.PaleFlint.Clock
    Terminal=false
    Categories=Utility;Clock;
    StartupWMClass=cc.attodao.PaleFlint.ClockCalendar
    Keywords=clock;world;alarm;timer;focus;pomodoro;stopwatch;standby;時計;アラーム;タイマー;集中;
    EOF

    cat > "$out/share/applications/cc.attodao.PaleFlint.ClockCalendar.desktop" <<'EOF'
    [Desktop Entry]
    Type=Application
    Name=Clock & Calendar
    Name[ja]=時計・カレンダー
    Comment=pale-flint Clock & Calendar
    Comment[ja]=pale-flint 時計・カレンダー
    Exec=pale-flint-ctl clock open
    Icon=cc.attodao.PaleFlint.ClockCalendar
    Terminal=false
    NoDisplay=true
    StartupWMClass=cc.attodao.PaleFlint.ClockCalendar
    EOF

    "${python3}/bin/python3" - "$out/share/pale-flint/notify-chime.wav" <<'PY'
    import math
    import struct
    import sys
    import wave

    out_path = sys.argv[1]
    sample_rate = 48000
    duration_s = 0.32
    frames = int(sample_rate * duration_s)
    peak_amp = 32767.0 * (10.0 ** (-10.0 / 20.0))
    attack_s = 0.006
    decay_s = 0.095
    fade_out_frames = int(sample_rate * 0.015)

    samples = []
    max_raw = 0.0
    for i in range(frames):
        t = i / sample_rate
        env = (1.0 - math.exp(-t / attack_s)) * math.exp(-t / decay_s)
        if i >= frames - fade_out_frames:
            env *= max(0.0, (frames - 1 - i) / max(1, fade_out_frames - 1))
        val = env * (
            0.62 * math.sin(2.0 * math.pi * 880.0 * t)
            + 0.38 * math.sin(2.0 * math.pi * 1318.5 * t)
        )
        samples.append(val)
        if abs(val) > max_raw:
            max_raw = abs(val)

    scale = peak_amp / max_raw if max_raw > 0.0 else 0.0
    pcm = bytearray()
    for val in samples:
        s = max(-32767, min(32767, int(round(val * scale))))
        pcm += struct.pack("<hh", s, s)

    with wave.open(out_path, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(pcm)
    PY

    mkdir -p "$out/share/pale-flint/sounds"
    "${python3}/bin/python3" - "$out/share/pale-flint/sounds" <<'PY'
    import math
    import os
    import struct
    import sys
    import wave

    out_dir = sys.argv[1]
    sample_rate = 48000

    def write_wav(filename, samples, peak_db):
        max_raw = max((abs(v) for v in samples), default=0.0)
        peak_amp = 32767.0 * (10.0 ** (peak_db / 20.0))
        scale = peak_amp / max_raw if max_raw > 0.0 else 0.0
        pcm = bytearray()
        for val in samples:
            s = max(-32767, min(32767, int(round(val * scale))))
            pcm += struct.pack("<hh", s, s)
        with wave.open(os.path.join(out_dir, filename), "wb") as wf:
            wf.setnchannels(2)
            wf.setsampwidth(2)
            wf.setframerate(sample_rate)
            wf.writeframes(pcm)

    # mineral-pulse.wav: clean warm multi-pulse alarm tone (~1.5s loopable)
    frames = int(sample_rate * 1.5)
    pulse_samples = [0.0] * frames
    for start_s in (0.0, 0.36, 0.72):
        dur_s = 0.24
        s0 = int(start_s * sample_rate)
        n = int(dur_s * sample_rate)
        att = int(0.015 * sample_rate)
        rel = int(0.060 * sample_rate)
        for j in range(n):
            idx = s0 + j
            if idx >= frames:
                break
            t = j / sample_rate
            if j < att:
                env = 0.5 * (1.0 - math.cos(math.pi * j / max(1, att)))
            elif j >= n - rel:
                env = 0.5 * (1.0 + math.cos(math.pi * (j - (n - rel)) / max(1, rel)))
            else:
                env = 1.0
            env *= math.exp(-t * 2.2)
            pulse_samples[idx] += env * (
                0.65 * math.sin(2.0 * math.pi * 523.25 * t)
                + 0.22 * math.sin(2.0 * math.pi * 783.99 * t)
                + 0.13 * math.sin(2.0 * math.pi * 1046.50 * t)
            )
    write_wav("mineral-pulse.wav", pulse_samples, -10.0)

    # mineral-chime.wav: gentle harmonic chime (~1.5s loopable)
    chime_samples = [0.0] * frames
    fade_out = int(0.040 * sample_rate)
    notes = ((0.0, 523.25, 0.55), (0.18, 783.99, 0.38), (0.30, 1046.50, 0.25))
    for i in range(frames):
        t_abs = i / sample_rate
        val = 0.0
        for start_s, freq, weight in notes:
            if t_abs >= start_s:
                t = t_abs - start_s
                env = (1.0 - math.exp(-t / 0.008)) * math.exp(-t / 0.36)
                val += weight * env * (
                    math.sin(2.0 * math.pi * freq * t)
                    + 0.18 * math.sin(2.0 * math.pi * freq * 2.0 * t)
                )
        if i >= frames - fade_out:
            val *= max(0.0, (frames - 1 - i) / max(1, fade_out - 1))
        chime_samples[i] = val
    write_wav("mineral-chime.wav", chime_samples, -12.0)

    # timer-done.wav: crisp 3-beep timer alert (~1.2s loopable)
    tframes = int(sample_rate * 1.2)
    timer_samples = [0.0] * tframes
    for start_s in (0.0, 0.22, 0.44):
        dur_s = 0.13
        s0 = int(start_s * sample_rate)
        n = int(dur_s * sample_rate)
        att = int(0.005 * sample_rate)
        rel = int(0.015 * sample_rate)
        for j in range(n):
            idx = s0 + j
            if idx >= tframes:
                break
            t = j / sample_rate
            if j < att:
                env = j / max(1, att)
            elif j >= n - rel:
                env = max(0.0, (n - 1 - j) / max(1, rel))
            else:
                env = 1.0
            timer_samples[idx] += env * (
                0.82 * math.sin(2.0 * math.pi * 1046.50 * t)
                + 0.18 * math.sin(2.0 * math.pi * 2093.00 * t)
            )
    write_wav("timer-done.wav", timer_samples, -9.0)
    PY

    ${lib.concatMapStringsSep "\n" mkHelper helpers}
    ${lib.concatMapStringsSep "\n" mkQsWrapper qsWrappers}
    ${lib.concatMapStringsSep "\n" mkAppWrapper appWrappers}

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
