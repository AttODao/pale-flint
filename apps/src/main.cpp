// SPDX-License-Identifier: GPL-3.0-or-later
#include "AppHost.h"
#include "SingleInstanceServer.h"

#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QString>
#include <QStringList>
#include <QtQml/qqmlextensionplugin.h>
#include <cstdio>

Q_IMPORT_QML_PLUGIN(PaleFlint_NativePlugin)

namespace {

struct AppSpec {
    QString name;
    QString desktopId;
    QString sockEnv;
    QString sockFile;
    QString initEnv;
    QString qmlType;
};

AppSpec resolveAppSpec(const QString &appName) {
    const QString key = appName.trimmed().toLower();
    if (key == QLatin1String("sysmon")) {
        return {
            QStringLiteral("sysmon"),
            QStringLiteral("cc.attodao.PaleFlint.SystemMonitor"),
            QStringLiteral("PALE_FLINT_SYSMON_SOCK"),
            QStringLiteral("pale-flint-sysmon.sock"),
            QStringLiteral("PALE_FLINT_SYSMON_INITIAL_TAB"),
            QStringLiteral("SysmonMain"),
        };
    }
    if (key == QLatin1String("settings")) {
        return {
            QStringLiteral("settings"),
            QStringLiteral("cc.attodao.PaleFlint.Settings"),
            QStringLiteral("PALE_FLINT_SETTINGS_SOCK"),
            QStringLiteral("pale-flint-settings.sock"),
            QStringLiteral("PALE_FLINT_SETTINGS_INITIAL_PAGE"),
            QStringLiteral("SettingsMain"),
        };
    }
    if (key == QLatin1String("clock") || key == QLatin1String("calendar") || key == QLatin1String("clockcalendar")) {
        return {
            QStringLiteral("clockcalendar"),
            QStringLiteral("cc.attodao.PaleFlint.ClockCalendar"),
            QStringLiteral("PALE_FLINT_CLOCK_SOCK"),
            QStringLiteral("pale-flint-clock-calendar.sock"),
            QStringLiteral("PALE_FLINT_CLOCK_INITIAL_ROUTE"),
            QStringLiteral("ClockCalendarMain"),
        };
    }
    return {
        QStringLiteral("files"),
        QStringLiteral("cc.attodao.PaleFlint.Files"),
        QStringLiteral("PALE_FLINT_FILES_SOCK"),
        QStringLiteral("pale-flint-files.sock"),
        QStringLiteral("PALE_FLINT_FILES_INITIAL_PATH"),
        QStringLiteral("FilesMain"),
    };
}

QString detectAppFromArgv0(const QString &argv0) {
    const QString base = QFileInfo(argv0).fileName().toLower();
    if (base.contains(QLatin1String("sysmon"))) {
        return QStringLiteral("sysmon");
    }
    if (base.contains(QLatin1String("settings"))) {
        return QStringLiteral("settings");
    }
    if (base.contains(QLatin1String("calendar"))) {
        return QStringLiteral("calendar");
    }
    if (base.contains(QLatin1String("clock"))) {
        return QStringLiteral("clock");
    }
    if (base.contains(QLatin1String("files"))) {
        return QStringLiteral("files");
    }
    return {};
}

QString resolveSocketPath(const AppSpec &spec) {
    const QString overrideSock = qEnvironmentVariable(spec.sockEnv.toUtf8().constData()).trimmed();
    if (!overrideSock.isEmpty()) {
        return overrideSock;
    }
    const QString xdg = qEnvironmentVariable("XDG_RUNTIME_DIR").trimmed();
    if (!xdg.isEmpty()) {
        return xdg + QLatin1Char('/') + spec.sockFile;
    }
    return {};
}

QString resolveShellSocketPath() {
    const QString overrideSock = qEnvironmentVariable("PALE_FLINT_SOCK").trimmed();
    if (!overrideSock.isEmpty()) {
        return overrideSock;
    }
    const QString xdg = qEnvironmentVariable("XDG_RUNTIME_DIR").trimmed();
    if (!xdg.isEmpty()) {
        return xdg + QStringLiteral("/pale-flint.sock");
    }
    return {};
}

QString resolveShellDir(const QString &exeDir) {
    const QString envDir = qEnvironmentVariable("PALE_FLINT_SHELL_DIR").trimmed();
    if (!envDir.isEmpty() && QDir(envDir).exists()) {
        return QDir(envDir).absolutePath();
    }
    const QString installed = QDir(exeDir + QStringLiteral("/../share/pale-flint/shell")).absolutePath();
    if (QDir(installed).exists()) {
        return installed;
    }
#ifdef PALE_FLINT_DEFAULT_SHELL_DIR
    const QString compiled = QStringLiteral(PALE_FLINT_DEFAULT_SHELL_DIR);
    if (!compiled.isEmpty() && QDir(compiled).exists()) {
        return QDir(compiled).absolutePath();
    }
#endif
    const QString localDev = QDir(QDir::currentPath() + QStringLiteral("/shell")).absolutePath();
    if (QDir(localDev).exists()) {
        return localDev;
    }
    const QString parentDev = QDir(exeDir + QStringLiteral("/../../shell")).absolutePath();
    if (QDir(parentDev).exists()) {
        return parentDev;
    }
    return installed;
}

void printUsage() {
    std::fputs(
        "pale-flint-apps — Compiled C++20/Qt6 Quick host for pale-flint standalone apps\n"
        "\n"
        "Usage:\n"
        "  pale-flint-apps --app <files|sysmon|settings|clock|calendar|clockcalendar> [initial-arg]\n"
        "  pale-flint-files [path]\n"
        "  pale-flint-files --pick-file [--filter <image|all>] [--start-dir <dir>] [--title <text>]\n"
        "  pale-flint-sysmon [tab]\n"
        "  pale-flint-settings [page]\n"
        "  pale-flint-clock [world|alarms|timers|stopwatch|standby]\n"
        "  pale-flint-calendar [month|week|day|agenda]\n",
        stdout);
}

} // namespace

int main(int argc, char *argv[]) {
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    // Parse --app / --pick-file / -h before QGuiApplication takes over Qt flags.
    QString selectedApp = (argc > 0) ? detectAppFromArgv0(QString::fromLocal8Bit(argv[0])) : QString();
    QString positionalArg;
    bool pickerMode = false;
    QString pickerFilter;
    QString pickerTitle;
    QString startDir;
    for (int i = 1; i < argc; ++i) {
        const QString a = QString::fromLocal8Bit(argv[i]);
        if (a == QLatin1String("-h") || a == QLatin1String("--help")) {
            printUsage();
            return 0;
        }
        if (a == QLatin1String("--app") && i + 1 < argc) {
            selectedApp = QString::fromLocal8Bit(argv[++i]);
        } else if (a.startsWith(QLatin1String("--app="))) {
            selectedApp = a.mid(6);
        } else if (a == QLatin1String("--pick-file")) {
            pickerMode = true;
        } else if (a == QLatin1String("--filter") && i + 1 < argc) {
            pickerFilter = QString::fromLocal8Bit(argv[++i]);
        } else if (a.startsWith(QLatin1String("--filter="))) {
            pickerFilter = a.mid(9);
        } else if (a == QLatin1String("--start-dir") && i + 1 < argc) {
            startDir = QString::fromLocal8Bit(argv[++i]);
        } else if (a.startsWith(QLatin1String("--start-dir="))) {
            startDir = a.mid(12);
        } else if (a == QLatin1String("--title") && i + 1 < argc) {
            pickerTitle = QString::fromLocal8Bit(argv[++i]);
        } else if (a.startsWith(QLatin1String("--title="))) {
            pickerTitle = a.mid(8);
        } else if (!a.startsWith(QLatin1Char('-')) && positionalArg.isEmpty()) {
            positionalArg = a;
        }
    }

    if (selectedApp.isEmpty()) {
        selectedApp = QStringLiteral("files");
    }
    const QString rawAppKey = selectedApp.trimmed().toLower();
    const AppSpec spec = resolveAppSpec(selectedApp);
    if (!startDir.isEmpty()) {
        positionalArg = startDir;
    } else if (positionalArg.isEmpty()) {
        positionalArg = qEnvironmentVariable(spec.initEnv.toUtf8().constData()).trimmed();
    }
    if (positionalArg.isEmpty()) {
        if (rawAppKey == QLatin1String("clock")) {
            positionalArg = QStringLiteral("clock/alarms");
        } else if (rawAppKey == QLatin1String("calendar")) {
            positionalArg = QStringLiteral("calendar/month");
        }
    }

    QGuiApplication app(argc, argv);
    app.setOrganizationName(QStringLiteral("AttODao"));
    app.setOrganizationDomain(QStringLiteral("attodao.cc"));
    app.setApplicationName(QStringLiteral("pale-flint-") + spec.name);
    app.setDesktopFileName(spec.desktopId);

    const QString sockPath = resolveSocketPath(spec);
    SingleInstanceServer singleInstance;
    if (!pickerMode) {
        if (spec.name == QLatin1String("settings") &&
            qEnvironmentVariable("PALE_FLINT_SETTINGS_STANDALONE").trimmed() != QLatin1String("1")) {
            const QString shellSock = resolveShellSocketPath();
            if (!shellSock.isEmpty() &&
                SingleInstanceServer::tryForwardToRunning(shellSock, QStringLiteral("settings"),
                                                          QStringLiteral("open"), positionalArg)) {
                return 0;
            }
        }
        if (!sockPath.isEmpty() &&
            SingleInstanceServer::tryForwardToRunning(sockPath, spec.name, QStringLiteral("open"), positionalArg)) {
            return 0;
        }
        if (!sockPath.isEmpty()) {
            singleInstance.listen(sockPath);
        }
    }

    const QString shellDir = resolveShellDir(QCoreApplication::applicationDirPath());
    AppHost host(spec.name, positionalArg, shellDir, pickerMode, pickerFilter, pickerTitle);
    if (!pickerMode) {
        QObject::connect(&singleInstance, &SingleInstanceServer::commandReceived,
                         &host, &AppHost::dispatchCommand);
    }

    QQmlApplicationEngine engine;
    engine.addImportPath(shellDir);
    engine.rootContext()->setContextProperty(QStringLiteral("AppHost"), &host);

    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(1); },
        Qt::QueuedConnection);

    engine.loadFromModule(QStringLiteral("PaleFlint.Native"), spec.qmlType);
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }

    return app.exec();
}
