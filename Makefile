# SPDX-License-Identifier: GPL-3.0-or-later

PREFIX     ?= /usr/local
DESTDIR    ?=
BINDIR     ?= $(PREFIX)/bin
DATADIR    ?= $(PREFIX)/share
PKGDATADIR ?= $(DATADIR)/pale-flint
APPSDIR    ?= $(DATADIR)/applications
ICONDIR    ?= $(DATADIR)/icons/hicolor/scalable/apps
DOCDIR     ?= $(DATADIR)/doc/pale-flint

HELPERS := $(sort $(wildcard helpers/*))
DESKTOP_ID := cc.attodao.PaleFlint.Settings
ICON_FILE := shell/assets/icons/$(DESKTOP_ID).svg
SYSMON_DESKTOP_ID := cc.attodao.PaleFlint.SystemMonitor
SYSMON_ICON_FILE := shell/assets/icons/$(SYSMON_DESKTOP_ID).svg
FILES_DESKTOP_ID := cc.attodao.PaleFlint.Files
FILES_ICON_FILE := shell/assets/icons/$(FILES_DESKTOP_ID).svg
CLOCK_DESKTOP_ID := cc.attodao.PaleFlint.Clock
CLOCK_ICON_FILE := shell/assets/icons/$(CLOCK_DESKTOP_ID).svg
CALENDAR_DESKTOP_ID := cc.attodao.PaleFlint.Calendar
CALENDAR_ICON_FILE := shell/assets/icons/$(CALENDAR_DESKTOP_ID).svg
CLOCKCAL_ICON_FILE := shell/assets/icons/cc.attodao.PaleFlint.ClockCalendar.svg

.PHONY: all shaders install uninstall

QSB ?= qsb

all: shaders

shaders: shell/components/shaders/chamfer.frag.qsb

shell/components/shaders/chamfer.frag.qsb: shell/components/shaders/chamfer.frag
	@if command -v $(QSB) >/dev/null 2>&1; then \
		$(QSB) --glsl "100 es,120,150" --hlsl 50 --msl 12 -o "$@" "$<"; \
	else \
		echo "Warning: $(QSB) not found; ChamferSurface will use QtQuick.Shapes fallback." >&2; \
	fi

install: shaders
	install -d "$(DESTDIR)$(BINDIR)" "$(DESTDIR)$(PKGDATADIR)" "$(DESTDIR)$(APPSDIR)" "$(DESTDIR)$(ICONDIR)" "$(DESTDIR)$(DOCDIR)"
	rm -rf "$(DESTDIR)$(PKGDATADIR)/shell"
	cp -r shell "$(DESTDIR)$(PKGDATADIR)/shell"
	chmod -R u+w "$(DESTDIR)$(PKGDATADIR)/shell"
	@if command -v $(CC) >/dev/null 2>&1; then \
		$(CC) -O2 -Wall -Wextra -Werror \
			-DPALE_FLINT_DEFAULT_QS_PATH="\"$(PKGDATADIR)/shell/shell.qml\"" \
			-o "$(DESTDIR)$(BINDIR)/pale-flint-ctl" cmd/pale-flint-ctl/main.c; \
	else \
		install -m 0755 bin/pale-flint-ctl "$(DESTDIR)$(BINDIR)/pale-flint-ctl"; \
	fi
	@if command -v go >/dev/null 2>&1 && [ -d daemon/vendor ]; then \
		(cd daemon && CGO_ENABLED=0 go build -mod=vendor -ldflags='-s -w' -o "$(DESTDIR)$(BINDIR)/pale-flintd" ./cmd/pale-flintd); \
	fi
	@if command -v cmake >/dev/null 2>&1 && command -v qmake6 >/dev/null 2>&1 && [ -f apps/CMakeLists.txt ]; then \
		build_dir="$${TMPDIR:-/tmp}/pale-flint-apps-build-$$$$"; \
		cmake -S apps -B "$$build_dir" -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF -DPALE_FLINT_DEFAULT_SHELL_DIR="$(PKGDATADIR)/shell" && \
		cmake --build "$$build_dir" -j && \
		install -m 0755 "$$build_dir/pale-flint-apps" "$(DESTDIR)$(BINDIR)/pale-flint-apps"; \
		rm -rf "$$build_dir"; \
	fi
	@for helper in $(HELPERS); do \
		base="$$(basename "$$helper")"; \
		install -m 0755 "$$helper" "$(DESTDIR)$(BINDIR)/pale-flint-$$base"; \
	done
	printf '#!/usr/bin/env bash\n# SPDX-License-Identifier: GPL-3.0-or-later\nset -euo pipefail\nexport QML_XHR_ALLOW_FILE_READ="$${QML_XHR_ALLOW_FILE_READ:-1}"\nexport QML_XHR_ALLOW_FILE_WRITE="$${QML_XHR_ALLOW_FILE_WRITE:-1}"\nexec quickshell -p "%s/shell/shell.qml" "$$@"\n' "$(PKGDATADIR)" > "$(DESTDIR)$(BINDIR)/pale-flint"
	chmod 0755 "$(DESTDIR)$(BINDIR)/pale-flint"
	printf '#!/usr/bin/env bash\n# SPDX-License-Identifier: GPL-3.0-or-later\nset -euo pipefail\nexport QML_XHR_ALLOW_FILE_READ="$${QML_XHR_ALLOW_FILE_READ:-1}"\nexport QML_XHR_ALLOW_FILE_WRITE="$${QML_XHR_ALLOW_FILE_WRITE:-1}"\nexec quickshell -p "%s/shell/greeter.qml" "$$@"\n' "$(PKGDATADIR)" > "$(DESTDIR)$(BINDIR)/pale-flint-greeter-ui"
	chmod 0755 "$(DESTDIR)$(BINDIR)/pale-flint-greeter-ui"
	printf '#!/usr/bin/env bash\n# SPDX-License-Identifier: GPL-3.0-or-later\nset -euo pipefail\nexport QML_XHR_ALLOW_FILE_READ="$${QML_XHR_ALLOW_FILE_READ:-1}"\nexport QML_XHR_ALLOW_FILE_WRITE="$${QML_XHR_ALLOW_FILE_WRITE:-1}"\nexport PALE_FLINT_SHELL_DIR="$${PALE_FLINT_SHELL_DIR:-%s/shell}"\nif [ -x "%s/pale-flint-apps" ]; then exec "%s/pale-flint-apps" --app sysmon "$$@"; fi\nexec quickshell -p "%s/shell/sysmon.qml" "$$@"\n' "$(PKGDATADIR)" "$(BINDIR)" "$(BINDIR)" "$(PKGDATADIR)" > "$(DESTDIR)$(BINDIR)/pale-flint-sysmon"
	chmod 0755 "$(DESTDIR)$(BINDIR)/pale-flint-sysmon"
	printf '#!/usr/bin/env bash\n# SPDX-License-Identifier: GPL-3.0-or-later\nset -euo pipefail\nexport QML_XHR_ALLOW_FILE_READ="$${QML_XHR_ALLOW_FILE_READ:-1}"\nexport QML_XHR_ALLOW_FILE_WRITE="$${QML_XHR_ALLOW_FILE_WRITE:-1}"\nexport PALE_FLINT_SHELL_DIR="$${PALE_FLINT_SHELL_DIR:-%s/shell}"\nif [ -x "%s/pale-flint-apps" ]; then exec "%s/pale-flint-apps" --app files "$$@"; fi\nexec quickshell -p "%s/shell/files.qml" "$$@"\n' "$(PKGDATADIR)" "$(BINDIR)" "$(BINDIR)" "$(PKGDATADIR)" > "$(DESTDIR)$(BINDIR)/pale-flint-files"
	chmod 0755 "$(DESTDIR)$(BINDIR)/pale-flint-files"
	printf '#!/usr/bin/env bash\n# SPDX-License-Identifier: GPL-3.0-or-later\nset -euo pipefail\nexport QML_XHR_ALLOW_FILE_READ="$${QML_XHR_ALLOW_FILE_READ:-1}"\nexport QML_XHR_ALLOW_FILE_WRITE="$${QML_XHR_ALLOW_FILE_WRITE:-1}"\nexport PALE_FLINT_SHELL_DIR="$${PALE_FLINT_SHELL_DIR:-%s/shell}"\nexec "%s/pale-flint-apps" --app settings "$$@"\n' "$(PKGDATADIR)" "$(BINDIR)" > "$(DESTDIR)$(BINDIR)/pale-flint-settings"
	chmod 0755 "$(DESTDIR)$(BINDIR)/pale-flint-settings"
	printf '#!/usr/bin/env bash\n# SPDX-License-Identifier: GPL-3.0-or-later\nset -euo pipefail\nexport QML_XHR_ALLOW_FILE_READ="$${QML_XHR_ALLOW_FILE_READ:-1}"\nexport QML_XHR_ALLOW_FILE_WRITE="$${QML_XHR_ALLOW_FILE_WRITE:-1}"\nexport PALE_FLINT_SHELL_DIR="$${PALE_FLINT_SHELL_DIR:-%s/shell}"\nexec "%s/pale-flint-apps" --app clock "$$@"\n' "$(PKGDATADIR)" "$(BINDIR)" > "$(DESTDIR)$(BINDIR)/pale-flint-clock"
	chmod 0755 "$(DESTDIR)$(BINDIR)/pale-flint-clock"
	printf '#!/usr/bin/env bash\n# SPDX-License-Identifier: GPL-3.0-or-later\nset -euo pipefail\nexport QML_XHR_ALLOW_FILE_READ="$${QML_XHR_ALLOW_FILE_READ:-1}"\nexport QML_XHR_ALLOW_FILE_WRITE="$${QML_XHR_ALLOW_FILE_WRITE:-1}"\nexport PALE_FLINT_SHELL_DIR="$${PALE_FLINT_SHELL_DIR:-%s/shell}"\nexec "%s/pale-flint-apps" --app calendar "$$@"\n' "$(PKGDATADIR)" "$(BINDIR)" > "$(DESTDIR)$(BINDIR)/pale-flint-calendar"
	chmod 0755 "$(DESTDIR)$(BINDIR)/pale-flint-calendar"
	printf '#!/usr/bin/env bash\n# SPDX-License-Identifier: GPL-3.0-or-later\nset -euo pipefail\nexport QML_XHR_ALLOW_FILE_READ="$${QML_XHR_ALLOW_FILE_READ:-1}"\nexport QML_XHR_ALLOW_FILE_WRITE="$${QML_XHR_ALLOW_FILE_WRITE:-1}"\nexec quickshell -p "%s/shell/lock.qml" "$$@"\n' "$(PKGDATADIR)" > "$(DESTDIR)$(BINDIR)/pale-flint-lock"
	chmod 0755 "$(DESTDIR)$(BINDIR)/pale-flint-lock"
	install -m 0644 "$(ICON_FILE)" "$(DESTDIR)$(ICONDIR)/$(DESKTOP_ID).svg"
	install -m 0644 "$(SYSMON_ICON_FILE)" "$(DESTDIR)$(ICONDIR)/$(SYSMON_DESKTOP_ID).svg"
	install -m 0644 "$(FILES_ICON_FILE)" "$(DESTDIR)$(ICONDIR)/$(FILES_DESKTOP_ID).svg"
	install -m 0644 "$(CLOCK_ICON_FILE)" "$(DESTDIR)$(ICONDIR)/$(CLOCK_DESKTOP_ID).svg"
	install -m 0644 "$(CALENDAR_ICON_FILE)" "$(DESTDIR)$(ICONDIR)/$(CALENDAR_DESKTOP_ID).svg"
	install -m 0644 "$(CLOCKCAL_ICON_FILE)" "$(DESTDIR)$(ICONDIR)/cc.attodao.PaleFlint.ClockCalendar.svg"
	printf '%s\n' \
		'[Desktop Entry]' \
		'Type=Application' \
		'Name=Settings' \
		'Name[ja]=設定' \
		'Comment=pale-flint System & Shell Settings' \
		'Comment[ja]=pale-flint のシステム・シェル設定' \
		'Exec=pale-flint-ctl settings open' \
		'Icon=$(DESKTOP_ID)' \
		'Terminal=false' \
		'Categories=Settings;DesktopSettings;' \
		'StartupWMClass=$(DESKTOP_ID)' \
		'Keywords=settings;preferences;config;wifi;bluetooth;audio;display;power;設定;' \
		> "$(DESTDIR)$(APPSDIR)/$(DESKTOP_ID).desktop"
	chmod 0644 "$(DESTDIR)$(APPSDIR)/$(DESKTOP_ID).desktop"
	printf '%s\n' \
		'[Desktop Entry]' \
		'Type=Application' \
		'Name=System Monitor' \
		'Name[ja]=システムモニタ' \
		'Comment=pale-flint System Monitor & Storage Cleanup' \
		'Comment[ja]=pale-flint システムモニタ・ストレージクリーンアップ' \
		'Exec=pale-flint-ctl sysmon open' \
		'Icon=$(SYSMON_DESKTOP_ID)' \
		'Terminal=false' \
		'Categories=System;Monitor;' \
		'StartupWMClass=$(SYSMON_DESKTOP_ID)' \
		'Keywords=system;monitor;cpu;memory;process;storage;cleanup;nix;システムモニタ;クリーンアップ;' \
		> "$(DESTDIR)$(APPSDIR)/$(SYSMON_DESKTOP_ID).desktop"
	chmod 0644 "$(DESTDIR)$(APPSDIR)/$(SYSMON_DESKTOP_ID).desktop"
	printf '%s\n' \
		'[Desktop Entry]' \
		'Type=Application' \
		'Name=Files' \
		'Name[ja]=ファイル' \
		'Comment=pale-flint File Browser, Archive Manager & OpenCloud Client' \
		'Comment[ja]=pale-flint ファイルブラウザ・アーカイブ・OpenCloud クライアント' \
		'Exec=pale-flint-ctl files open %U' \
		'Icon=$(FILES_DESKTOP_ID)' \
		'Terminal=false' \
		'Categories=System;FileTools;FileManager;Utility;Archiving;' \
		'MimeType=inode/directory;application/zip;application/x-tar;application/gzip;application/x-compressed-tar;application/x-xz-compressed-tar;application/x-bzip2-compressed-tar;application/zstd;application/x-zstd-compressed-tar;application/x-7z-compressed;application/vnd.rar;application/x-rar;' \
		'StartupWMClass=$(FILES_DESKTOP_ID)' \
		'Keywords=files;folders;browser;archive;zip;tar;7z;opencloud;sftp;smb;webdav;ファイル;圧縮;展開;共有;' \
		> "$(DESTDIR)$(APPSDIR)/$(FILES_DESKTOP_ID).desktop"
	chmod 0644 "$(DESTDIR)$(APPSDIR)/$(FILES_DESKTOP_ID).desktop"
	printf '%s\n' \
		'[Desktop Entry]' \
		'Type=Application' \
		'Name=Calendar' \
		'Name[ja]=カレンダー' \
		'Comment=pale-flint Offline-First Calendar & CalDAV Client' \
		'Comment[ja]=pale-flint オフライン対応カレンダー・CalDAV クライアント' \
		'Exec=pale-flint-ctl calendar open %U' \
		'Icon=$(CALENDAR_DESKTOP_ID)' \
		'Terminal=false' \
		'Categories=Office;Calendar;' \
		'MimeType=text/calendar;' \
		'StartupWMClass=cc.attodao.PaleFlint.ClockCalendar' \
		'Keywords=calendar;schedule;events;ics;caldav;holiday;カレンダー;予定;祝日;' \
		> "$(DESTDIR)$(APPSDIR)/$(CALENDAR_DESKTOP_ID).desktop"
	chmod 0644 "$(DESTDIR)$(APPSDIR)/$(CALENDAR_DESKTOP_ID).desktop"
	printf '%s\n' \
		'[Desktop Entry]' \
		'Type=Application' \
		'Name=Clock' \
		'Name[ja]=時計' \
		'Comment=pale-flint World Clock, Alarms, Timers, Focus & Stopwatch' \
		'Comment[ja]=pale-flint 世界時計・アラーム・タイマー・集中・ストップウォッチ' \
		'Exec=pale-flint-ctl clock open' \
		'Icon=$(CLOCK_DESKTOP_ID)' \
		'Terminal=false' \
		'Categories=Utility;Clock;' \
		'StartupWMClass=cc.attodao.PaleFlint.ClockCalendar' \
		'Keywords=clock;world;alarm;timer;focus;pomodoro;stopwatch;standby;時計;アラーム;タイマー;集中;' \
		> "$(DESTDIR)$(APPSDIR)/$(CLOCK_DESKTOP_ID).desktop"
	chmod 0644 "$(DESTDIR)$(APPSDIR)/$(CLOCK_DESKTOP_ID).desktop"
	install -m 0644 LICENSE README.md "$(DESTDIR)$(DOCDIR)/"

uninstall:
	rm -f "$(DESTDIR)$(BINDIR)/pale-flint" \
		"$(DESTDIR)$(BINDIR)/pale-flint-greeter-ui" \
		"$(DESTDIR)$(BINDIR)/pale-flint-apps" \
		"$(DESTDIR)$(BINDIR)/pale-flint-sysmon" \
		"$(DESTDIR)$(BINDIR)/pale-flint-files" \
		"$(DESTDIR)$(BINDIR)/pale-flint-settings" \
		"$(DESTDIR)$(BINDIR)/pale-flint-clock" \
		"$(DESTDIR)$(BINDIR)/pale-flint-calendar" \
		"$(DESTDIR)$(BINDIR)/pale-flint-lock" \
		"$(DESTDIR)$(BINDIR)/pale-flint-ctl" \
		"$(DESTDIR)$(BINDIR)/pale-flintd"
	@for helper in $(HELPERS); do \
		base="$$(basename "$$helper")"; \
		rm -f "$(DESTDIR)$(BINDIR)/pale-flint-$$base"; \
	done
	rm -f "$(DESTDIR)$(APPSDIR)/$(DESKTOP_ID).desktop" \
		"$(DESTDIR)$(ICONDIR)/$(DESKTOP_ID).svg" \
		"$(DESTDIR)$(APPSDIR)/$(SYSMON_DESKTOP_ID).desktop" \
		"$(DESTDIR)$(ICONDIR)/$(SYSMON_DESKTOP_ID).svg" \
		"$(DESTDIR)$(APPSDIR)/$(FILES_DESKTOP_ID).desktop" \
		"$(DESTDIR)$(ICONDIR)/$(FILES_DESKTOP_ID).svg" \
		"$(DESTDIR)$(APPSDIR)/$(CALENDAR_DESKTOP_ID).desktop" \
		"$(DESTDIR)$(ICONDIR)/$(CALENDAR_DESKTOP_ID).svg" \
		"$(DESTDIR)$(APPSDIR)/$(CLOCK_DESKTOP_ID).desktop" \
		"$(DESTDIR)$(ICONDIR)/$(CLOCK_DESKTOP_ID).svg" \
		"$(DESTDIR)$(ICONDIR)/cc.attodao.PaleFlint.ClockCalendar.svg"
	rm -rf "$(DESTDIR)$(PKGDATADIR)" "$(DESTDIR)$(DOCDIR)"
