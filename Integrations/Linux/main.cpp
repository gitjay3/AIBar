#include "DesktopController.h"
#include "ProviderIconProvider.h"
#ifdef Q_OS_WIN
#include "WindowsToast.h"
#endif

#include <QApplication>
#include <QColor>
#include <QCommandLineParser>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QIcon>
#include <QJsonDocument>
#include <QLocalSocket>
#include <QLockFile>
#include <QMenu>
#include <QPainter>
#include <QPointer>
#include <QRegularExpression>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QStandardPaths>
#include <QSystemTrayIcon>
#include <QThread>
#include <QTranslator>
#include <QLocale>
#include <QWindow>
#ifdef Q_OS_WIN
#include <QCursor>
#include <QScreen>
#define NOMINMAX
#include <windows.h>
#include <dwmapi.h>
#include <shellapi.h>
#endif
#include <algorithm>
#include <cstdio>
#include <functional>
#include <memory>
#ifndef Q_OS_WIN
#include <unistd.h>
#endif

#ifdef Q_OS_WIN
// WinEvent callbacks are plain function pointers; this forwards foreground changes to the taskbar widget.
static std::function<void()> g_foregroundChanged;
static void CALLBACK onForegroundChanged(HWINEVENTHOOK, DWORD, HWND, LONG, LONG, DWORD, DWORD) {
    if (g_foregroundChanged) g_foregroundChanged();
}
#endif

#ifdef Q_OS_WIN
static constexpr auto kAppBrand = "AIBar";
// AppUserModelID for toasts and taskbar identity; must match the installer shortcut's AppUserModelID.
static constexpr auto kToastAppId = L"AIBar.Desktop";
#else
static constexpr auto kAppBrand = "CodexBar";
#endif

static QByteArray request(const QString &socketPath, const QJsonObject &message) {
    QLocalSocket socket;
    socket.connectToServer(socketPath);
    if (!socket.waitForConnected(500)) return {};
    socket.write(QJsonDocument(message).toJson(QJsonDocument::Compact) + '\n');
    if (!socket.waitForBytesWritten(1000)) return {};
    QElapsedTimer deadline; deadline.start();
    QByteArray reply;
    while (deadline.elapsed() < 3000 && reply.size() < 4 * 1024 * 1024) {
        reply += socket.readAll();
        if (reply.contains('\n')) return reply;
        if (!socket.waitForReadyRead(qMax(1, 3000 - int(deadline.elapsed())))) {
            reply += socket.readAll();
            return reply.contains('\n') ? reply : QByteArray();
        }
    }
    return {};
}

int main(int argc, char **argv) {
    // IPC clients do not load a GUI platform plugin or instantiate a second backend.
    auto application = std::make_unique<QCoreApplication>(argc, argv);
    QCoreApplication::setApplicationName("codexbar-linux");
    QCoreApplication::setApplicationVersion(QStringLiteral(CODEXBAR_DESKTOP_VERSION));
#ifdef Q_OS_WIN
    // Like the bundled CLI, the Windows package reads the VERSION file beside it, so a release can reuse a build
    // made before its tag (Scripts/windows/package-desktop.ps1 -SkipBuild).
    QFile versionFile(QCoreApplication::applicationDirPath() + QStringLiteral("/VERSION"));
    if (versionFile.open(QIODevice::ReadOnly)) {
        const auto stamped = QString::fromUtf8(versionFile.readAll()).trimmed();
        if (!stamped.isEmpty()) QCoreApplication::setApplicationVersion(stamped);
    }
#endif
    QCommandLineParser parser;
#ifdef Q_OS_WIN
    parser.setApplicationDescription("AIBar for Windows · Qt tray app");
#else
    parser.setApplicationDescription("CodexBar desktop for Linux · Qt windows and optional tray");
#endif
    parser.addHelpOption(); parser.addVersionOption();
    for (const auto &name : {"snapshot", "refresh", "settings", "spending", "usage", "quick-view", "quit", "background", "no-tray"})
        parser.addOption(QCommandLineOption(name, QString("%1 the running desktop app").arg(name)));
    parser.addOption(QCommandLineOption("autostart", "Set login startup: enable, disable, status", "action"));
    parser.addOption(QCommandLineOption("configure", "Update desktop settings through local IPC", "json"));
    parser.addOption(QCommandLineOption("cli", QString("%1 CLI executable for a new instance").arg(kAppBrand), "path"));
    parser.addOption(QCommandLineOption("with-spending", "With --snapshot, refresh local spending when its cache is stale"));
    parser.process(*application);
#ifdef Q_OS_WIN
    // Like the macOS menu bar app, a plain launch only adds the tray icon; clicking it opens the dropdown.
    QString command = "background";
#else
    QString command = "usage";
#endif
    for (const auto &name : {"background", "usage", "quick-view", "settings", "spending", "refresh", "snapshot", "quit", "configure", "autostart"})
        if (parser.isSet(name)) command = name;
    const bool clientOnly = QStringList{"snapshot", "refresh", "quit", "configure", "autostart"}.contains(command);
    const bool noTray = parser.isSet("no-tray");
    const auto cli = parser.value("cli");
    QJsonObject message{{"command", command}};
    if (command == "autostart") message["action"] = parser.value("autostart");
    if (command == "snapshot" && parser.isSet("with-spending")) message["spending"] = true;
    if (command == "configure") {
        QJsonParseError error;
        const auto document = QJsonDocument::fromJson(parser.value("configure").toUtf8(), &error);
        if (error.error != QJsonParseError::NoError || !document.isObject()) {
            std::fputs("--configure requires a JSON object\n", stderr); return 2;
        }
        message["settings"] = document.object();
    }
#ifdef Q_OS_WIN
    // A plain relaunch while AIBar runs (Start menu, desktop shortcut) opens Settings. With the tray icon hidden this
    // is the way back in when the taskbar widget cannot be shown. Login autostart passes --background explicitly.
    if (command == "background" && !parser.isSet("background")) message["command"] = "settings";
    // This launch holds the user's last input; let the running instance bring its window to the foreground.
    AllowSetForegroundWindow(ASFW_ANY);
#endif
#ifdef Q_OS_WIN
    // RuntimeLocation is the home folder on Windows; keep the lock under %LOCALAPPDATA%, which only this user can
    // write. The IPC endpoint is a named pipe: pipe names are machine-wide, so include the account name.
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/codexbar-desktop";
    if (!QDir().mkpath(runtime)) { std::fputs("Cannot create a private runtime directory\n", stderr); return 1; }
    const auto socketPath = "codexbar-desktop-" + qEnvironmentVariable("USERNAME").toLower();
#else
    QString runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (runtime.isEmpty()) runtime = QDir::tempPath() + "/codexbar-" + QString::number(getuid());
    runtime += "/codexbar-linux";
    if (!QDir().mkpath(runtime) || QFileInfo(runtime).ownerId() != getuid() || QFileInfo(runtime).isSymLink()) {
        std::fputs("Cannot create a private runtime directory\n", stderr); return 1;
    }
    QFile::setPermissions(runtime, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    const auto socketPath = runtime + "/desktop.sock";
#endif
    auto reply = request(socketPath, message);
    if (!reply.isEmpty()) {
        std::fwrite(reply.constData(), 1, reply.size(), stdout);
        return QJsonDocument::fromJson(reply).object().value("ok").toBool(true) ? 0 : 1;
    }
    if (clientOnly) { std::fprintf(stderr, "%s is not running\n", kAppBrand); return 1; }
    QLockFile lock(runtime + "/desktop.lock");
    if (!lock.tryLock(0)) {
        // Another launch may still be loading QML. Never remove its live socket.
        for (int attempt = 0; attempt < 10 && reply.isEmpty(); ++attempt) {
            QThread::msleep(100); reply = request(socketPath, message);
        }
        if (reply.isEmpty()) { std::fprintf(stderr, "%s is already starting; retry shortly\n", kAppBrand); return 1; }
        return 0;
    }
    application.reset();
    QApplication app(argc, argv);
    app.setApplicationName("codexbar-linux");
    app.setApplicationDisplayName(kAppBrand);
    app.setDesktopFileName("com.steipete.CodexBar");
    app.setQuitOnLastWindowClosed(false);
#ifdef Q_OS_WIN
    const QIcon appIcon(QStringLiteral(":/icon.png"));
#else
    const QIcon appIcon(QStringLiteral(":/icon.svg"));
#endif
    app.setWindowIcon(appIcon);
#ifdef Q_OS_WIN
    // Windows 11 look (Qt 6.8+); the Linux build keeps Fusion so tiled desktops render consistently.
    QQuickStyle::setStyle("FluentWinUI3");
    // Toasts from an unpackaged app need a registered AppUserModelID (display name + icon) set before any window.
    // The installer's Start menu shortcut carries the same ID (Scripts/windows/installer.iss).
    {
        const auto toastIcon = runtime + "/toast-icon.png";
        appIcon.pixmap(256, 256).save(toastIcon, "PNG");
        WindowsToast::registerApp(kToastAppId, QString(kAppBrand).toStdWString(),
            QDir::toNativeSeparators(toastIcon).toStdWString());
    }
#else
    QQuickStyle::setStyle("Fusion");
#endif
    // Install the system locale translator before DesktopController loads settings so startup config errors translate.
    QTranslator translator;
    QString appliedLanguage;
    auto installLanguage = [&](QString language) -> bool {
        if (language == "system") language = QLocale::system().name().section('_', 0, 0);
        if (language == appliedLanguage) return false;
        appliedLanguage = language;
        QCoreApplication::removeTranslator(&translator);
        if (language != "en" && translator.load(":/i18n/qml_" + language)) QCoreApplication::installTranslator(&translator);
        return true;
    };
    installLanguage("system");
    DesktopController controller(cli);
    if (!controller.listen(socketPath)) { std::fputs("Cannot start local IPC\n", stderr); return 1; }
#ifndef Q_OS_WIN
    QPalette systemPalette = app.palette();
    bool themeApplied = false;
    auto updateTheme = [&] {
        if (!themeApplied) systemPalette = app.palette();
        QPalette palette = systemPalette;
        themeApplied = false;
        if (controller.settings().value("followOmarchyTheme").toBool()) {
            const auto state = qEnvironmentVariable("XDG_STATE_HOME", QDir::homePath() + "/.local/state");
            QFile file(state + "/omarchy/current/theme/colors.toml");
            if (file.open(QIODevice::ReadOnly) && file.size() <= 65536) {
                const auto text = QString::fromUtf8(file.readAll());
                QMap<QString, QColor> colors;
                const QRegularExpression pattern("^([a-z_]+)\\s*=\\s*[\"'](#[0-9a-fA-F]{6})[\"']", QRegularExpression::MultilineOption);
                auto matches = pattern.globalMatch(text);
                while (matches.hasNext()) { const auto match = matches.next(); colors[match.captured(1)] = QColor(match.captured(2)); }
                if (colors.contains("background") && colors.contains("foreground") && colors.contains("accent")) {
                    themeApplied = true;
                    const auto background = colors["background"], foreground = colors["foreground"];
                    for (const auto role : {QPalette::Window, QPalette::Base, QPalette::Button, QPalette::ToolTipBase}) palette.setColor(role, background);
                    for (const auto role : {QPalette::WindowText, QPalette::Text, QPalette::ButtonText, QPalette::ToolTipText}) palette.setColor(role, foreground);
                    palette.setColor(QPalette::AlternateBase, colors.value("lighter_background", background.lighter(120)));
                    palette.setColor(QPalette::Highlight, colors["accent"]);
                    palette.setColor(QPalette::HighlightedText, background);
                    for (const auto role : {QPalette::WindowText, QPalette::Text, QPalette::ButtonText})
                        palette.setColor(QPalette::Disabled, role, colors.value("dark_foreground", foreground.darker(150)));
                }
            }
        }
        if (app.palette() != palette) app.setPalette(palette);
    };
    QTimer themeTimer;
    QObject::connect(&themeTimer, &QTimer::timeout, &app, updateTheme);
    QObject::connect(&controller, &DesktopController::settingsChanged, &app, updateTheme);
    themeTimer.start(10000); updateTheme();
#endif
    QQmlApplicationEngine engine;
    // Language: "system" follows the Windows/desktop locale; English is the source language.
    auto applyLanguage = [&] {
        if (!installLanguage(controller.settings().value("language").toString())) return;
        engine.retranslate();
        // Usage rows are labeled in the controller's JS engine; rebuild them in the new language.
        controller.refresh();
    };
    installLanguage(controller.settings().value("language").toString());
    QObject::connect(&controller, &DesktopController::settingsChanged, &app, applyLanguage);
    engine.addImageProvider("provider-icon", new ProviderIconProvider);
    QObject::connect(&engine, &QQmlApplicationEngine::quit, &app, &QCoreApplication::quit);
    engine.rootContext()->setContextProperty("desktop", &controller);
    engine.load(QUrl("qrc:/qml/Main.qml"));
    if (engine.rootObjects().isEmpty()) return 1;
    QSystemTrayIcon tray(appIcon);
    QMenu menu;
    // Windows: false while the taskbar layout cannot show the widget (vertical or auto-hide), which forces the tray
    // icon visible; refreshTrayVisibility re-applies it (set once updateTray exists).
    auto taskbarWidgetUsable = std::make_shared<bool>(true);
    std::function<void()> refreshTrayVisibility;
#ifndef Q_OS_WIN // On Windows a left click opens the dropdown, which already shows usage.
    menu.addAction("Quick View", &controller, [&controller] { controller.showWindow("quick-view"); });
    menu.addAction("Usage & Spend…", &controller, [&controller] { controller.showWindow("usage"); });
#else
    // Shared by the tray icon and the taskbar widget's right-click menu.
    auto *showTrayAction = menu.addAction(QString());
    showTrayAction->setCheckable(true);
    showTrayAction->setChecked(controller.settings().value("showTray").toBool());
    QObject::connect(showTrayAction, &QAction::triggered, &controller, [&controller](bool checked) {
        controller.saveSettings(QVariantMap{{"showTray", checked}});
    });
    // Also reverts the check mark when the save is refused (e.g. an invalid linux.json blocks saving).
    QObject::connect(&controller, &DesktopController::settingsChanged, showTrayAction, [&controller, showTrayAction] {
        showTrayAction->setChecked(controller.settings().value("showTray").toBool());
    });
#endif
    auto *settingsAction = menu.addAction(QString(), &controller, [&controller] { controller.showWindow("settings"); });
    menu.addSeparator();
    auto *refreshAction = menu.addAction(QString(), &controller, [&controller] { controller.refresh(); controller.refreshCosts(); });
    auto *quitAction = menu.addAction(QString(), &app, &QCoreApplication::quit);
    auto retranslateTray = [
#ifdef Q_OS_WIN
        showTrayAction,
#endif
        settingsAction, refreshAction, quitAction] {
#ifdef Q_OS_WIN
        showTrayAction->setText(QCoreApplication::translate("Tray", "Show tray icon"));
#endif
        settingsAction->setText(QCoreApplication::translate("Tray", "Settings…"));
        refreshAction->setText(QCoreApplication::translate("Tray", "Refresh"));
        quitAction->setText(QCoreApplication::translate("Tray", "Quit %1").arg(kAppBrand));
    };
    retranslateTray();
    // Connected after applyLanguage, so the new translator is installed first.
    QObject::connect(&controller, &DesktopController::settingsChanged, &menu, retranslateTray);
    tray.setContextMenu(&menu);
#ifdef Q_OS_WIN
    // Windows toasts work with the tray icon hidden; clicking one opens the Quick View. The tray balloon is
    // only a fallback when WinRT rejects the toast (it needs a visible icon to appear at all).
    QObject::connect(&controller, &DesktopController::notificationRequested, &tray,
        [&tray, &controller](const QString &title, const QString &body) {
            QPointer<DesktopController> target(&controller);
            const bool shown = WindowsToast::show(kToastAppId, title.toStdWString(), body.toStdWString(), [target] {
                // Runs on a thread-pool thread; hop to the GUI thread.
                if (target) QMetaObject::invokeMethod(target.data(), [target] {
                    if (target) target->showWindow("quick-view");
                }, Qt::QueuedConnection);
            });
            if (!shown && tray.isVisible()) tray.showMessage(title, body, QSystemTrayIcon::Information, 8000);
        });
#else
    QObject::connect(&controller, &DesktopController::notificationRequested, &tray,
        [&tray](const QString &title, const QString &body) { tray.showMessage(title, body, QSystemTrayIcon::Information, 8000); });
#endif
#ifdef Q_OS_WIN
    // Windows: the Quick View acts as a dropdown anchored to the tray icon, hidden again on focus loss.
    auto *dropdown = qobject_cast<QWindow *>(engine.rootObjects().first()->property("quickView").value<QObject *>());
    if (!dropdown) return 1;
    dropdown->setFlags(Qt::Tool | Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint);
    // Rounded corners like system flyouts (Windows 11 build 22000+; ignored on Windows 10).
    // Re-applied when shown because setFlags() in Pin compact recreates the native HWND.
    auto applyRoundedCorners = [dropdown] {
        const DWM_WINDOW_CORNER_PREFERENCE corners = DWMWCP_ROUND;
        DwmSetWindowAttribute(reinterpret_cast<HWND>(dropdown->winId()), DWMWA_WINDOW_CORNER_PREFERENCE, &corners, sizeof corners);
    };
    applyRoundedCorners();
    QElapsedTimer sinceAutoHide;
    // Capture the clicked monitor once and anchor to its notification-area corner (native Windows 11 flyout style).
    // Avoiding QSystemTrayIcon::geometry() prevents jumps between the hidden overflow flyout and a pinned taskbar icon,
    // and avoids Qt 6 high-DPI / stale-rect bugs when the Windows 11 overflow popup closes immediately on click.
    QPointer<QScreen> dropdownScreen;
    auto captureDropdownScreen = [&dropdownScreen] {
        auto *screen = QGuiApplication::screenAt(QCursor::pos());
        if (!screen) screen = QGuiApplication::primaryScreen();
        dropdownScreen = screen;
    };
    auto placeDropdown = [&dropdownScreen, dropdown] {
        if (!dropdown->isVisible() || dropdown->property("pinned").toBool()) return;
        auto *screen = dropdownScreen ? dropdownScreen.data() : QGuiApplication::primaryScreen();
        if (!screen) return;
        const auto full = screen->geometry();
        const auto bounds = screen->availableGeometry();
        if (bounds.isEmpty()) return;
        const int margin = 12;
        dropdown->setProperty("trayWorkArea", (bounds.size() - QSize(2 * margin, 2 * margin)).expandedTo(QSize(1, 1)));
        const auto size = dropdown->frameGeometry().size();
        const int minX = bounds.left() + margin;
        const int maxX = std::max(minX, bounds.right() - size.width() + 1 - margin);
        const int minY = bounds.top() + margin;
        const int maxY = std::max(minY, bounds.bottom() - size.height() + 1 - margin);
        const bool taskbarLeft = bounds.left() > full.left();
        const bool taskbarTop = bounds.top() > full.top();
        const int x = std::clamp(taskbarLeft ? minX : maxX, minX, maxX);
        const int y = std::clamp(taskbarTop ? minY : maxY, minY, maxY);
        if (dropdown->framePosition() != QPoint(x, y))
            dropdown->setFramePosition({x, y});
    };
    QObject::connect(dropdown, &QWindow::visibleChanged, dropdown, [dropdown, applyRoundedCorners, placeDropdown](bool visible) {
        if (visible && !dropdown->property("pinned").toBool()) {
            applyRoundedCorners();
            QTimer::singleShot(0, dropdown, placeDropdown);
        }
    });
    QObject::connect(&controller, &DesktopController::windowRequested, dropdown, [dropdown, captureDropdownScreen, placeDropdown](const QString &page) {
        if (page == "quick-view" && !dropdown->property("pinned").toBool()) {
            captureDropdownScreen();
            QTimer::singleShot(0, dropdown, placeDropdown);
        }
    });
    QObject::connect(dropdown, &QWindow::activeChanged, dropdown, [dropdown, &sinceAutoHide] {
        if (!dropdown->isActive() && dropdown->isVisible() && !dropdown->property("pinned").toBool()) {
            dropdown->hide();
            sinceAutoHide.start();
        }
    });
    // Re-anchor in the same event as the resize: deferring it showed the grown window at its old position for a
    // frame before it jumped back to the tray corner.
    QObject::connect(dropdown, &QWindow::heightChanged, dropdown, [dropdown, placeDropdown] {
        if (dropdown->isVisible() && !dropdown->property("pinned").toBool()) placeDropdown();
    });
    QObject::connect(dropdown, &QWindow::widthChanged, dropdown, [dropdown, placeDropdown] {
        if (dropdown->isVisible() && !dropdown->property("pinned").toBool()) placeDropdown();
    });
    QObject::connect(&tray, &QSystemTrayIcon::activated, &controller,
        [&controller, dropdown, captureDropdownScreen, placeDropdown, &sinceAutoHide](QSystemTrayIcon::ActivationReason reason) {
            if (reason != QSystemTrayIcon::Trigger) return;
            // Clicking the icon first deactivates an open dropdown; do not reopen it in the same click.
            if (dropdown->isVisible() || (sinceAutoHide.isValid() && sinceAutoHide.elapsed() < 300)) {
                dropdown->hide();
                return;
            }
            captureDropdownScreen();
            controller.showWindow("quick-view");
            placeDropdown();
        });

    // Windows taskbar-docked compact usage widget: sits left of TrayNotifyWnd without stealing focus.
    auto *taskbarWidget = qobject_cast<QWindow *>(engine.rootObjects().first()->property("taskbarWidget").value<QObject *>());
    if (taskbarWidget) {
        auto readTaskbarDark = []() -> bool {
            DWORD light = 0;
            DWORD size = sizeof(light);
            if (RegGetValueW(HKEY_CURRENT_USER,
                    L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
                    L"SystemUsesLightTheme", RRF_RT_REG_DWORD, nullptr, &light, &size) == ERROR_SUCCESS) {
                return light == 0;
            }
            return true;
        };
        // No-activate and tool-window styles come from the QML flags (Qt.WindowDoesNotAcceptFocus maps to
        // WS_EX_NOACTIVATE, Qt.Tool to WS_EX_TOOLWINDOW), applied when the native window is created.
        auto isFullscreenOnMonitor = [](HMONITOR mon, HWND tray, HWND selfHwnd) -> bool {
            // QUNS_BUSY is not trusted: it can stay set for minutes with only the desktop or a console in front,
            // and fires for maximized windows on a secondary monitor without a taskbar. The geometry check
            // below decides that case; exclusive D3D fullscreen and presentation mode remain authoritative.
            QUERY_USER_NOTIFICATION_STATE state = QUNS_ACCEPTS_NOTIFICATIONS;
            if (SUCCEEDED(SHQueryUserNotificationState(&state)) &&
                (state == QUNS_RUNNING_D3D_FULL_SCREEN || state == QUNS_PRESENTATION_MODE)) {
                return true;
            }
            HWND fg = GetForegroundWindow();
            if (!fg || fg == tray || fg == selfHwnd) return false;
            wchar_t cls[64]{};
            GetClassNameW(fg, cls, 64);
            // Shell flyouts (hidden-icons overflow, Start, Search, Quick Settings) are hosted in monitor-sized
            // transparent windows; treating them as fullscreen apps hid the widget and made it flicker.
            for (const wchar_t *shell : {L"Progman", L"WorkerW", L"Shell_TrayWnd", L"Shell_SecondaryTrayWnd",
                     L"XamlExplorerHostIslandWindow", L"TopLevelWindowForOverflowXamlIsland",
                     L"NotifyIconOverflowWindow", L"Windows.UI.Core.CoreWindow"})
                if (wcscmp(cls, shell) == 0) return false;
            if (MonitorFromWindow(fg, MONITOR_DEFAULTTONEAREST) != mon) return false;
            MONITORINFO mi{}; mi.cbSize = sizeof(mi);
            RECT fgRect{};
            if (!GetMonitorInfoW(mon, &mi) || !GetWindowRect(fg, &fgRect)) return false;
            if (fgRect.left > mi.rcMonitor.left || fgRect.top > mi.rcMonitor.top ||
                fgRect.right < mi.rcMonitor.right || fgRect.bottom < mi.rcMonitor.bottom) return false;
            // Monitor-sized, but possibly a shell surface that leaves the taskbar on top: Explorer itself, or the
            // Start/Search/Widgets/touch-keyboard hosts, which can stay foreground after they are dismissed.
            DWORD fgPid = 0, trayPid = 0;
            GetWindowThreadProcessId(fg, &fgPid);
            GetWindowThreadProcessId(tray, &trayPid);
            if (!fgPid || fgPid == trayPid) return false;
            if (HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, fgPid)) {
                wchar_t path[MAX_PATH]{};
                DWORD length = MAX_PATH;
                const bool named = QueryFullProcessImageNameW(process, 0, path, &length);
                CloseHandle(process);
                if (named) {
                    const auto exe = QFileInfo(QString::fromWCharArray(path, int(length))).fileName().toLower();
                    if (QStringList{"startmenuexperiencehost.exe", "searchhost.exe", "searchapp.exe",
                            "shellexperiencehost.exe", "shellhost.exe", "textinputhost.exe",
                            "microsoftstartfeedprovider.exe", "widgets.exe"}.contains(exe))
                        return false;
                }
            }
            return true;
        };
        auto taskbarState = std::make_shared<QPair<QPoint, int>>(QPoint(-99999, -99999), 0);
        auto syncTaskbarWidget = [&, taskbarWidget, readTaskbarDark, isFullscreenOnMonitor, taskbarState] {
            // The widget is always on in the Windows app (--no-tray aside); the tray icon is what is optional.
            if (noTray) {
                if (taskbarWidget->isVisible()) taskbarWidget->hide();
                return;
            }
            HWND trayHwnd = FindWindowW(L"Shell_TrayWnd", nullptr);
            if (!trayHwnd || !IsWindowVisible(trayHwnd)) {
                if (taskbarWidget->isVisible()) taskbarWidget->hide();
                return;
            }
            RECT trayRect{};
            if (!GetWindowRect(trayHwnd, &trayRect)) return;
            HMONITOR mon = MonitorFromWindow(trayHwnd, MONITOR_DEFAULTTONEAREST);
            MONITORINFO mi{}; mi.cbSize = sizeof(mi);
            if (!GetMonitorInfoW(mon, &mi)) return;
            // Detect auto-hidden taskbar slid off-screen or vertical taskbar (unsupported layout).
            const int trayW = trayRect.right - trayRect.left;
            const int trayH = trayRect.bottom - trayRect.top;
            const bool horizontal = trayW > trayH;
            const bool onScreen = trayRect.bottom > mi.rcMonitor.top + 16 && trayRect.top < mi.rcMonitor.bottom - 16;
            // A vertical or auto-hiding taskbar cannot host the widget for good (unlike a passing fullscreen app or a
            // hover-revealed taskbar), so the tray icon comes back even if the user hid it.
            APPBARDATA appBar{}; appBar.cbSize = sizeof(appBar);
            const bool autoHide = (SHAppBarMessage(ABM_GETSTATE, &appBar) & ABS_AUTOHIDE) != 0;
            const bool usable = horizontal && !autoHide;
            if (*taskbarWidgetUsable != usable) {
                *taskbarWidgetUsable = usable;
                if (refreshTrayVisibility) refreshTrayVisibility();
            }
            HWND widgetHwnd = reinterpret_cast<HWND>(taskbarWidget->winId());
            if (!horizontal || !onScreen || isFullscreenOnMonitor(mon, trayHwnd, widgetHwnd)) {
                if (taskbarWidget->isVisible()) taskbarWidget->hide();
                return;
            }
            if ((taskbarState->second++ % 2) == 0) {
                // Every ~3 s: the "Animation effects" switch can change while AIBar runs.
                controller.refreshMotionPreference();
                const bool dark = readTaskbarDark();
                if (taskbarWidget->property("taskbarDark").toBool() != dark)
                    taskbarWidget->setProperty("taskbarDark", dark);
            }
            const UINT dpi = GetDpiForWindow(trayHwnd);
            const double dpr = dpi > 0 ? dpi / 96.0 : 1.0;
            const int targetLogicalH = std::clamp(qRound(trayH / dpr) - 10, 28, 38);
            if (taskbarWidget->property("barHeight").toInt() != targetLogicalH)
                taskbarWidget->setProperty("barHeight", targetLogicalH);
            const int wPx = qRound(taskbarWidget->width() * dpr);
            const int hPx = qRound(taskbarWidget->height() * dpr);
            const int gapPx = qRound(6 * dpr);
            HWND notifyHwnd = FindWindowExW(trayHwnd, nullptr, L"TrayNotifyWnd", nullptr);
            RECT notifyRect{};
            int xPx = trayRect.right - wPx - qRound(200 * dpr);
            if (notifyHwnd && GetWindowRect(notifyHwnd, &notifyRect) && notifyRect.left > trayRect.left)
                xPx = notifyRect.left - wPx - gapPx;
            // Other taskbar widgets (TrafficMonitor and its forks) embed themselves as children of
            // Shell_TrayWnd at this same spot; step left past any non-Explorer child we would cover.
            DWORD explorerPid = 0;
            GetWindowThreadProcessId(trayHwnd, &explorerPid);
            const DWORD selfPid = GetCurrentProcessId();
            for (int pass = 0; pass < 4; ++pass) {
                bool moved = false;
                for (HWND child = GetWindow(trayHwnd, GW_CHILD); child; child = GetWindow(child, GW_HWNDNEXT)) {
                    DWORD childPid = 0;
                    GetWindowThreadProcessId(child, &childPid);
                    RECT childRect{};
                    if (!childPid || childPid == explorerPid || childPid == selfPid || !IsWindowVisible(child) ||
                        !GetWindowRect(child, &childRect) || childRect.right <= childRect.left) continue;
                    if (childRect.right > xPx && childRect.left < xPx + wPx) {
                        xPx = childRect.left - wPx - gapPx;
                        moved = true;
                    }
                }
                if (!moved) break;
            }
            xPx = std::max<int>(trayRect.left + qRound(8 * dpr), xPx);
            const int yPx = trayRect.top + (trayH - hPx) / 2;
            const bool wasVisible = taskbarWidget->isVisible();
            if (!wasVisible) {
                taskbarWidget->show();
                widgetHwnd = reinterpret_cast<HWND>(taskbarWidget->winId());
            }
            // Only re-raise above Shell_TrayWnd if the taskbar jumped above us or coordinates changed.
            bool trayAboveUs = !wasVisible;
            if (!trayAboveUs && widgetHwnd) {
                HWND cursor = GetWindow(widgetHwnd, GW_HWNDPREV);
                for (int steps = 0; cursor && steps < 32; ++steps, cursor = GetWindow(cursor, GW_HWNDPREV)) {
                    if (cursor == trayHwnd) { trayAboveUs = true; break; }
                }
            }
            const QPoint nextPos(xPx, yPx);
            if (widgetHwnd && (trayAboveUs || nextPos != taskbarState->first)) {
                SetWindowPos(widgetHwnd, HWND_TOPMOST, xPx, yPx, 0, 0, SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOOWNERZORDER);
                taskbarState->first = nextPos;
            }
        };
        QObject::connect(&controller, &DesktopController::quickViewToggleRequested, dropdown,
            [&controller, dropdown, taskbarWidget, captureDropdownScreen, placeDropdown, &sinceAutoHide] {
                const int clickedIdx = taskbarWidget->property("selectedIndex").toInt();
                const int currentIdx = dropdown->property("selectedIndex").toInt();
                if (dropdown->isVisible()) {
                    if (clickedIdx != currentIdx) {
                        dropdown->setProperty("selectedIndex", clickedIdx);
                        dropdown->raise();
                        dropdown->requestActivate();
                        return;
                    }
                    dropdown->hide();
                    return;
                }
                if (sinceAutoHide.isValid() && sinceAutoHide.elapsed() < 300 && clickedIdx == currentIdx) {
                    return;
                }
                dropdown->setProperty("selectedIndex", clickedIdx);
                captureDropdownScreen();
                controller.showWindow("quick-view");
                placeDropdown();
            });
        QObject::connect(&controller, &DesktopController::trayMenuRequested, &menu, [&menu] {
            // The widget never activates, so this process is not foreground, and only the foreground thread
            // can capture the mouse: a click elsewhere would not dismiss the menu. As Qt's own tray menu does
            // (SetForegroundWindow before TrackPopupMenu), take the foreground before the popup grabs the
            // mouse. The right-click that got us here is this process's last input, which permits it.
            if (HWND menuHwnd = reinterpret_cast<HWND>(menu.winId())) SetForegroundWindow(menuHwnd);
            menu.popup(QCursor::pos());
        });
        QObject::connect(&app, &QGuiApplication::applicationStateChanged, &menu, [&menu](Qt::ApplicationState state) {
            if (state != Qt::ApplicationActive && menu.isVisible()) menu.close();
        });
        auto *taskbarTimer = new QTimer(taskbarWidget);
        QObject::connect(taskbarTimer, &QTimer::timeout, taskbarWidget, syncTaskbarWidget);
        QObject::connect(&controller, &DesktopController::settingsChanged, taskbarWidget, syncTaskbarWidget);
        QObject::connect(taskbarWidget, &QWindow::widthChanged, taskbarWidget, syncTaskbarWidget);
        QObject::connect(taskbarWidget, &QWindow::heightChanged, taskbarWidget, syncTaskbarWidget);
        taskbarTimer->start(1500);
        QTimer::singleShot(150, taskbarWidget, syncTaskbarWidget);
        // Clicking the taskbar (e.g. the hidden-icons chevron) raises Shell_TrayWnd above the widget. Waiting for
        // the 500 ms poll left it covered for a moment, so re-sync as soon as the foreground window changes,
        // and once more after Explorer finishes its own z-order update.
        g_foregroundChanged = [taskbarWidget, syncTaskbarWidget] {
            QTimer::singleShot(0, taskbarWidget, syncTaskbarWidget);
            QTimer::singleShot(80, taskbarWidget, syncTaskbarWidget);
        };
        HWINEVENTHOOK foregroundHook = SetWinEventHook(EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, nullptr,
            onForegroundChanged, 0, 0, WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
        QObject::connect(&app, &QCoreApplication::aboutToQuit, [foregroundHook] {
            if (foregroundHook) UnhookWinEvent(foregroundHook);
            g_foregroundChanged = nullptr;
        });
    }
#else
    QObject::connect(&tray, &QSystemTrayIcon::activated, &controller, [&controller](QSystemTrayIcon::ActivationReason reason) {
        if (reason == QSystemTrayIcon::Trigger || reason == QSystemTrayIcon::DoubleClick)
            controller.showWindow(controller.settings().value("compactQuickView").toBool() ? "quick-view" : "usage");
    });
#endif
    auto updateTray = [&] {
#ifdef Q_OS_WIN
        tray.setVisible(!noTray && (controller.settings().value("showTray").toBool() || !*taskbarWidgetUsable));
#else
        tray.setVisible(!noTray && controller.settings().value("showTray").toBool());
#endif
        const bool used = controller.settings().value("quotaDisplay") == "used";
        tray.setToolTip(QString("%1 · ").arg(kAppBrand) + (controller.summary().isEmpty()
                ? QCoreApplication::translate("Tray", "Usage unavailable") : controller.summary()) +
            " · " + (used ? QCoreApplication::translate("Tray", "used") : QCoreApplication::translate("Tray", "remaining")) +
            (controller.stale() ? " · " + QCoreApplication::translate("Tray", "out of date") : QString()));
#ifdef Q_OS_WIN
        // Windows shows live usage meters on the taskbar widget, so the tray icon always uses the app logo.
        tray.setIcon(appIcon);
        return;
#else
        if (controller.settings().value("trayStyle") == "icon") { tray.setIcon(appIcon); return; }
        QVariantList windows;
        if (!controller.entries().isEmpty()) windows = controller.entries().first().toMap().value("windows").toList();
        QPixmap pixmap(64, 64); pixmap.fill(Qt::transparent);
        QPainter painter(&pixmap); painter.setRenderHint(QPainter::Antialiasing);
        painter.setPen(Qt::NoPen);
        for (int index = 0; index < 2; ++index) {
            const QRectF track(5, 12 + index * 25, 54, 15);
            painter.setBrush(QColor("#777777")); painter.drawRoundedRect(track, 4, 4);
            if (index >= windows.size()) continue;
            const double remaining = qBound(0.0, windows[index].toMap().value("remaining").toDouble(), 100.0);
            const bool warning = controller.settings().value("warningColors").toBool() &&
                remaining <= controller.settings().value("notifyThreshold").toInt();
            painter.setBrush(controller.stale() ? QColor("#aaaaaa") : warning ? QColor("#e59642") : QApplication::palette().highlight().color());
            const double value = controller.settings().value("quotaDisplay") == "used" ? 100 - remaining : remaining;
            painter.drawRoundedRect(QRectF(track.x(), track.y(), track.width() * value / 100, track.height()), 4, 4);
        }
        painter.end(); tray.setIcon(QIcon(pixmap));
#endif
    };
    refreshTrayVisibility = updateTray;
    QObject::connect(&controller, &DesktopController::changed, &tray, updateTray);
    QObject::connect(&controller, &DesktopController::settingsChanged, &tray, updateTray);
    updateTray();
    if (command != "background") QTimer::singleShot(0, &controller, [&] { controller.showWindow(command); });
    return app.exec();
}
