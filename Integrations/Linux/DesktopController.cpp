#include "DesktopController.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDesktopServices>
#ifndef Q_OS_WIN
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#endif
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHostAddress>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocalSocket>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QPainterPath>
#include <QScreen>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QTcpSocket>
#include <QUrl>
#include <QUrlQuery>
#include <QUuid>
#include <algorithm>
#include <memory>
#ifndef Q_OS_WIN
#include <csignal>
#include <unistd.h>
#else
#define NOMINMAX
#include <windows.h>
#endif

namespace {
#ifdef Q_OS_WIN
constexpr auto kAppBrand = "AIBar";
constexpr auto kDefaultCli = "aibar-cli";
#else
constexpr auto kAppBrand = "CodexBar";
constexpr auto kDefaultCli = "codexbar";
#endif

QJSValue module(QJSEngine &engine, const QString &path, const QString &exports) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) qFatal("Missing bundled model");
    auto result = engine.evaluate("(function(){\n" + QString::fromUtf8(file.readAll()) +
        "\nreturn {" + exports + "};})()", path);
    if (result.isError()) qFatal("Unable to load bundled model");
    return result;
}
void stop(QProcess &process) {
    if (process.state() == QProcess::NotRunning) return;
#ifndef Q_OS_WIN
    const auto pid = process.processId();
    if (pid > 0) ::kill(-pid, SIGKILL);
#endif
    process.kill();
    process.waitForFinished(1000);
}
}

DesktopController::DesktopController(const QString &cliOverride, QObject *parent) : QObject(parent) {
    // Usage.js labels rows with qsTr(); a plain QJSEngine needs the translation extension for that.
    m_engine.installExtensions(QJSEngine::TranslationExtension);
    m_usageModel = module(m_engine, ":/Shared/Usage.js", "rows:rows, costs:costs, command:command, summary:summary, barSegments:barSegments, resetText:resetText");
    m_noticeModel = module(m_engine, ":/Shared/Notifications.js", "transition:transition, summary:summary");
    m_noticeState = m_engine.newObject();
    refreshMotionPreference();
    loadSettings(cliOverride);
    loadProviders();
    loadSavedCredentials();
    connect(&m_poll, &QTimer::timeout, this, &DesktopController::refresh);
    m_poll.start(m_settings.value("refreshSeconds").toInt() * 1000);
    connect(&m_clock, &QTimer::timeout, this, &DesktopController::changed);
    m_clock.start(30000);
    QTimer::singleShot(0, this, &DesktopController::refresh);
#ifdef Q_OS_WIN
    m_updateInfo = {
        {"state", QStringLiteral("idle")},
        {"currentVersion", QCoreApplication::applicationVersion()},
        {"latestVersion", QString()},
        {"downloadUrl", QString()},
        {"releaseUrl", QString()},
        {"isPortable", !QFile::exists(QCoreApplication::applicationDirPath() + QStringLiteral("/unins000.exe"))}
    };
    connect(&m_updateTimer, &QTimer::timeout, this, [this] { checkForUpdates(false); });
    m_updateTimer.start(24 * 60 * 60 * 1000);
    QTimer::singleShot(15000, this, [this] { checkForUpdates(false); });
#endif
}

DesktopController::~DesktopController() {
    if (m_updateReply) { m_updateReply->disconnect(this); m_updateReply->abort(); m_updateReply->deleteLater(); }
    m_usage.disconnect(this); m_cost.disconnect(this); m_catalog.disconnect(this); m_creds.disconnect(this); m_copilotAuth.disconnect(this);
    stop(m_usage); stop(m_cost); stop(m_catalog); stop(m_creds); stop(m_copilotAuth);
    const auto providers = m_pkceSessions.keys();
    for (const auto &provider : providers) stopPkceOAuth(provider);
}

void DesktopController::fitQuickView(QWindow *window, bool compact) {
    if (!window || !window->screen() || QGuiApplication::platformName() != QStringLiteral("xcb")) return;
    QRegion mask;
    if (compact) {
        QPainterPath outline;
        const auto radius = window->height() / 2.0;
        outline.addRoundedRect(QRectF(QPointF(), window->size()), radius, radius);
        mask = QRegion(outline.toFillPolygon().toPolygon());
    }
    window->setMask(mask);
    const auto bounds = window->screen()->availableGeometry();
    const auto frame = window->frameGeometry();
    const auto x = std::clamp(frame.x(), bounds.x(), std::max(bounds.x(), bounds.right() - frame.width() + 1));
    const auto y = std::clamp(frame.y(), bounds.y(), std::max(bounds.y(), bounds.bottom() - frame.height() + 1));
    if (frame.topLeft() != QPoint(x, y)) window->setFramePosition({x, y});
}

void DesktopController::fitDesktopWindow(QWindow *window) {
#ifdef Q_OS_WIN
    if (!window || !window->screen() || window->visibility() != QWindow::Windowed) return;
    const auto bounds = window->screen()->availableGeometry();
    if (bounds.isEmpty()) return;
    const auto margins = window->frameMargins();
    const QSize frameInsets(margins.left() + margins.right(), margins.top() + margins.bottom());
    const auto size = window->size().boundedTo(bounds.size() - frameInsets).expandedTo(window->minimumSize());
    if (size != window->size()) window->resize(size);
    const auto frameSize = size + frameInsets;
    const auto position = window->framePosition();
    const int x = std::clamp(position.x(), bounds.x(), std::max(bounds.x(), bounds.right() - frameSize.width() + 1));
    const int y = std::clamp(position.y(), bounds.y(), std::max(bounds.y(), bounds.bottom() - frameSize.height() + 1));
    if (position != QPoint(x, y)) window->setFramePosition({x, y});
#else
    Q_UNUSED(window);
#endif
}

QJSValue DesktopController::call(const QJSValue &model, const QString &function, const QJSValueList &args) const {
    return model.property(function).call(args);
}

bool DesktopController::validate(QVariantMap &values) {
    if (!QRegularExpression("^[a-z0-9-]{1,80}$").match(values.value("provider").toString()).hasMatch()) {
        m_configError = tr("Enter a provider ID such as codex, claude, both, or enabled."); return false;
    }
    if (!QStringList{"auto", "oauth", "cli", "api", "web"}.contains(values.value("source").toString())) {
        m_configError = tr("Unsupported provider source."); return false;
    }
    if (!QStringList{"system", "en", "ko"}.contains(values.value("language").toString())) {
        m_configError = tr("Unsupported language."); return false;
    }
    if (values.value("executable").toString().trimmed().isEmpty()) {
        m_configError = tr("Specify the %1 CLI executable.").arg(kAppBrand); return false;
    }
    for (const auto &key : {"refreshSeconds", "accountIndex", "notifyThreshold", "barProviders"}) {
        bool ok = false;
        const int number = values.value(key).toInt(&ok);
        const int min = QString(key) == "refreshSeconds" ? 60 : QString(key) == "notifyThreshold" ? 1 : 0;
        const int max = QString(key) == "refreshSeconds" ? 3600 : QString(key) == "notifyThreshold" ? 99
            : QString(key) == "barProviders" ? 80 : 999;
        if (!ok || number < min || number > max) { m_configError = tr("Invalid %1.").arg(key); return false; }
        values[key] = number;
    }
    const auto order = values.value("providerOrder").toStringList();
    if (order.size() > 80 || (values.value("provider") == "custom" && order.isEmpty())) {
        m_configError = tr("Choose at least one provider (maximum 80)."); return false;
    }
    QStringList unique;
    for (const auto &id : order) {
        if (!QRegularExpression("^[a-z0-9-]{1,80}$").match(id).hasMatch() ||
            QStringList{"all", "both", "enabled", "custom"}.contains(id) || unique.contains(id)) {
            m_configError = tr("The provider list contains an invalid or duplicate ID."); return false;
        }
        unique.append(id);
    }
    values["providerOrder"] = unique;
    if (!QStringList{"remaining", "used"}.contains(values.value("quotaDisplay").toString()) ||
        !QStringList{"countdown", "absolute", "both"}.contains(values.value("resetDisplay").toString()) ||
        !QStringList{"meters", "icon"}.contains(values.value("trayStyle").toString())) {
        m_configError = tr("Unsupported display preference."); return false;
    }
    // Last provider shown by the Windows taskbar widget; empty means the first active provider.
    const auto taskbarProvider = values.value("taskbarProvider").toString();
    if (!taskbarProvider.isEmpty() && !QRegularExpression("^[a-z0-9-]{1,80}$").match(taskbarProvider).hasMatch()) {
        m_configError = tr("Unsupported display preference."); return false;
    }
    values["taskbarProvider"] = taskbarProvider;
    for (const auto &key : {"allAccounts", "showIdentity", "showCosts", "showStatus", "notifications", "showTray", "compactQuickView", "refreshOnOpen", "showPace", "showBarDetail", "showScopedCaps", "warningColors", "followOmarchyTheme"})
        values[key] = values.value(key).toBool();
    return true;
}

void DesktopController::loadSettings(const QString &cliOverride) {
#ifdef Q_OS_WIN
    const QString defaultTrayStyle = QStringLiteral("icon");
#else
    const QString defaultTrayStyle = QStringLiteral("meters");
#endif
    m_settings = {{"executable", QString::fromLatin1(kDefaultCli)}, {"provider", "codex"}, {"source", "auto"},
        {"refreshSeconds", 300}, {"accountIndex", 0}, {"notifyThreshold", 10}, {"allAccounts", false},
        {"showIdentity", false}, {"showCosts", true}, {"showStatus", true}, {"notifications", false}, {"showTray", true}, {"compactQuickView", false}, {"refreshOnOpen", false}, {"providerOrder", QStringList{}},
        {"quotaDisplay", "remaining"}, {"resetDisplay", "countdown"}, {"showPace", false},
        {"showBarDetail", false}, {"showScopedCaps", false}, {"barProviders", 2},
        {"warningColors", true}, {"trayStyle", defaultTrayStyle}, {"taskbarProvider", QString()}, {"followOmarchyTheme", false}, {"language", "system"}};
    m_configPath = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/codexbar/linux.json";
    QFile file(m_configPath);
    QVariantMap candidate = m_settings;
    if (file.open(QIODevice::ReadOnly)) {
        QJsonParseError parse;
        const auto document = QJsonDocument::fromJson(file.readAll(), &parse);
        if (parse.error != QJsonParseError::NoError || !document.isObject()) {
            m_configBlocked = true;
            m_configError = tr("Invalid linux.json. Fix or remove it and restart %1 before saving.").arg(kAppBrand);
        } else {
            const auto loaded = document.object().toVariantMap();
            for (auto it = loaded.begin(); it != loaded.end(); ++it) if (candidate.contains(it.key())) candidate[it.key()] = it.value();
#ifdef Q_OS_WIN
            // Upgrade saved legacy default or broken/moved CLI path when bundled aibar-cli.exe exists beside AIBar.exe.
            const auto bundledCli = QCoreApplication::applicationDirPath() + "/aibar-cli.exe";
            const auto savedExe = candidate.value("executable").toString();
            const bool brokenPath = savedExe != QStringLiteral("aibar-cli") &&
                !QFile::exists(savedExe) && QStandardPaths::findExecutable(savedExe).isEmpty();
            if ((savedExe == QStringLiteral("codexbar") || brokenPath) && QFile::exists(bundledCli)) {
                candidate["executable"] = QStringLiteral("aibar-cli");
            }
#endif
            if (validate(candidate)) m_settings = candidate;
            else m_configBlocked = true;
        }
    }
    if (file.exists() && !file.isOpen()) {
        m_configBlocked = true;
        m_configError = tr("Cannot read linux.json. Check permissions and restart %1.").arg(kAppBrand);
    }
    if (!cliOverride.isEmpty()) m_settings["executable"] = cliOverride;
}

QString DesktopController::cliExecutable() const {
    const auto configured = m_settings.value("executable").toString();
#ifdef Q_OS_WIN
    // Resolve the default bundled CLI at launch time (and recover if a saved absolute path was moved/deleted).
    const auto branded = QCoreApplication::applicationDirPath() + "/aibar-cli.exe";
    const auto legacy = QCoreApplication::applicationDirPath() + "/codexbar.exe";
    const bool useBundled = configured == QStringLiteral("aibar-cli") ||
        configured == QStringLiteral("codexbar") ||
        (!QFile::exists(configured) && QStandardPaths::findExecutable(configured).isEmpty());
    if (useBundled) {
        if (QFile::exists(branded)) return QDir::toNativeSeparators(branded);
        if (QFile::exists(legacy)) return QDir::toNativeSeparators(legacy);
    }
#endif
    return configured;
}

// Windows Settings > Accessibility > Visual effects > "Animation effects". QML turns transitions into instant
// changes when it is off. Qt has no API for it; main.cpp re-reads it every few seconds with the taskbar theme.
void DesktopController::refreshMotionPreference() {
    bool reduce = false;
#ifdef Q_OS_WIN
    BOOL animate = TRUE;
    if (SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &animate, 0)) reduce = !animate;
#endif
    if (reduce == m_reduceMotion) return;
    m_reduceMotion = reduce;
    emit motionChanged();
}

bool DesktopController::writeSettingsFile(const QVariantMap &values) {
    QDir().mkpath(QFileInfo(m_configPath).absolutePath());
    QSaveFile file(m_configPath);
    if (!file.open(QIODevice::WriteOnly)) { m_configError = tr("Cannot write application settings."); return false; }
    file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    const auto encoded = QJsonDocument::fromVariant(values).toJson(QJsonDocument::Indented);
    if (file.write(encoded) != encoded.size() || !file.commit()) {
        m_configError = tr("Cannot save application settings."); return false;
    }
    return true;
}

// The taskbar widget remembers the provider last scrolled to. Unlike saveSettings this is a view preference:
// it must not reset notification state, restart the poll timer, or emit settingsChanged on every scroll.
void DesktopController::rememberTaskbarProvider(const QString &provider) {
    if (m_configBlocked || m_settings.value("taskbarProvider").toString() == provider) return;
    QVariantMap next = m_settings;
    next["taskbarProvider"] = provider;
    // Best effort: keep whatever error the settings window is already showing.
    const auto previousError = m_configError;
    if (validate(next) && writeSettingsFile(next)) m_settings = next;
    m_configError = previousError;
}

bool DesktopController::saveSettings(const QVariantMap &changes) {
    if (m_configBlocked) { emit settingsChanged(); return false; }
    QVariantMap next = m_settings;
    for (auto it = changes.begin(); it != changes.end(); ++it) {
        if (!next.contains(it.key())) { m_configError = tr("Unknown setting: %1").arg(it.key()); emit settingsChanged(); return false; }
        next[it.key()] = it.value();
    }
    if (!validate(next)) { emit settingsChanged(); return false; }
    if (!writeSettingsFile(next)) { emit settingsChanged(); return false; }
    const bool cliChanged = next.value("executable") != m_settings.value("executable");
    const bool costsChanged = next.value("showCosts") != m_settings.value("showCosts");
    bool queryChanged = false;
    for (const auto &key : {"provider", "providerOrder", "source", "executable", "accountIndex", "allAccounts", "showIdentity", "showStatus"})
        queryChanged = queryChanged || next.value(key) != m_settings.value(key);
    m_settings = next; m_configError.clear();
    if (queryChanged) {
        ++m_generation;
        m_usageDeadline.stop();
        m_usage.disconnect(this); stop(m_usage);
        m_usageBatch = false; m_pendingProviders.clear();
        m_entries.clear(); m_error.clear(); m_updated = 0;
    }
    if (queryChanged || costsChanged) {
        m_costDeadline.stop();
        m_cost.disconnect(this); stop(m_cost);
        m_spending.clear(); m_costError.clear(); m_costUpdated = 0;
    }
    if (cliChanged) {
        m_catalogDeadline.stop();
        m_credsDeadline.stop();
        m_catalog.disconnect(this); stop(m_catalog);
        m_creds.disconnect(this); stop(m_creds);
        m_providers.clear();
        m_savedCredentials.clear();
        loadProviders();
        loadSavedCredentials();
    }
    updateLabels();
    m_noticeState = m_engine.newObject();
    m_poll.start(m_settings.value("refreshSeconds").toInt() * 1000);
    emit settingsChanged(); emit changed();
    if (queryChanged) refresh();
    if (costsChanged && m_settings.value("showCosts").toBool()) refreshCosts();
    return true;
}

bool DesktopController::stale() const {
    return m_updated > 0 && (!m_error.isEmpty() || QDateTime::currentMSecsSinceEpoch() - m_updated >
        qMax(600000, m_settings.value("refreshSeconds").toInt() * 2000));
}

QString DesktopController::updated() const {
    return m_updated ? QDateTime::fromMSecsSinceEpoch(m_updated).toLocalTime().toString("HH:mm") : QString();
}

void DesktopController::refresh() {
    if (busy()) return;
    m_usageBatch = true; m_batchFailed = false; m_batchEntries.clear();
    m_pendingProviders = m_settings.value("provider") == "custom" ? m_settings.value("providerOrder").toStringList() :
        QStringList{m_settings.value("provider").toString()};
    nextProvider();
}

void DesktopController::nextProvider() {
    if (m_usage.state() != QProcess::NotRunning) return;
    if (m_pendingProviders.isEmpty()) return;
    m_currentProvider = m_pendingProviders.takeFirst();
    auto selection = m_settings;
    selection["provider"] = m_currentProvider;
    selection["executable"] = cliExecutable();
    if (m_settings.value("provider") == "custom") { selection["accountIndex"] = 0; selection["allAccounts"] = false; }
    const auto args = call(m_usageModel, "command", {m_engine.toScriptValue(selection)}).toVariant().toStringList();
    probe(m_usage, args, false);
}

void DesktopController::refreshCosts() {
    if (costBusy() || !m_settings.value("showCosts").toBool()) return;
    probe(m_cost, {cliExecutable(), "cost", "--provider", "both", "--format", "json", "--days", "30"}, true);
}

void DesktopController::probe(QProcess &process, const QStringList &command, bool cost) {
    QTimer &deadline = cost ? m_costDeadline : m_usageDeadline;
    deadline.stop();
    deadline.disconnect();
    deadline.setSingleShot(true);
    process.disconnect(this);
    auto output = std::make_shared<QByteArray>();
    auto complete = std::make_shared<bool>(false);
    const int generation = m_generation;
    connect(&deadline, &QTimer::timeout, &process, [&process] { stop(process); });
    auto finish = [this, &process, &deadline, output, complete, generation, cost](bool failed, bool failedToStart = false) {
        if (*complete) return;
        *complete = true; deadline.stop();
        if (generation != m_generation) {
            if (!cost) { m_usageBatch = false; m_pendingProviders.clear(); }
            QTimer::singleShot(0, this, cost ? &DesktopController::refreshCosts : &DesktopController::refresh);
            return;
        }
        output->append(process.readAllStandardOutput());
        QJSValueList arguments{QString::fromUtf8(*output)};
        if (!cost) arguments.append(m_settings.value("showIdentity").toBool());
        const auto parsed = call(m_usageModel, cost ? "costs" : "rows", arguments);
        const bool invalid = failed || parsed.isError() || !parsed.isArray() || output->size() > 8 * 1024 * 1024;
        if (cost) {
            if (invalid) m_costError = tr("Local spending could not be refreshed. Previous data may be stale.");
            else { m_spending = parsed.toVariant().toList(); m_costError.clear(); m_costUpdated = QDateTime::currentMSecsSinceEpoch(); }
        } else {
            const bool custom = m_settings.value("provider") == "custom";
            const bool specific = !QStringList{"all", "both", "enabled"}.contains(m_currentProvider);
            auto rows = invalid ? QVariantList{} : parsed.toVariant().toList();
            const auto failedRow = [](const QVariant &row) { return row.toMap().value("failed").toBool(); };
            QString failure;
            if (failedToStart) {
                failure = tr("Could not start %1. Check the CLI path in Advanced settings.").arg(cliExecutable());
            } else if (rows.size() == 1 && rows.first().toMap().value("provider") == "cli" && failedRow(rows.first())) {
                failure = rows.first().toMap().value("error").toString();
                rows.clear();
            }
            // An older CLI can answer with its enabled providers when it doesn't recognise the requested ID.
            if (custom)
                rows.erase(std::remove_if(rows.begin(), rows.end(), [this](const QVariant &row) {
                    return row.toMap().value("provider") != m_currentProvider; }), rows.end());
            if (invalid || !failure.isEmpty() || (specific && std::all_of(rows.cbegin(), rows.cend(), failedRow))) {
                m_batchFailed = true;
                if (!rows.isEmpty() && failure.isEmpty()) failure = rows.first().toMap().value("error").toString();
                const auto message = failure.isEmpty() ? tr("Usage unavailable") : failure;
                const auto count = m_batchEntries.size();
                for (const auto &entry : m_entries) {
                    auto retained = entry.toMap();
                    if (custom && retained.value("provider") != m_currentProvider) continue;
                    retained["failed"] = true;
                    retained["error"] = message;
                    m_batchEntries.append(retained);
                }
                if (count == m_batchEntries.size()) {
                    if (!rows.isEmpty()) m_batchEntries.append(rows);
                    else if (specific) m_batchEntries.append(QVariantMap{{"provider", m_currentProvider},
                        {"windows", QVariantList{}}, {"error", message}, {"failed", true}});
                }
            } else {
                m_batchFailed = m_batchFailed || std::any_of(rows.cbegin(), rows.cend(), failedRow);
                m_batchEntries.append(rows);
            }
            if (!m_pendingProviders.isEmpty()) {
                QTimer::singleShot(0, this, &DesktopController::nextProvider);
                return;
            }
            m_usageBatch = false;
            m_entries = m_batchEntries;
            updateLabels();
            QVariantList succeededEntries;
            bool statusCleared = false;
            for (const auto &entry : m_entries) {
                const auto map = entry.toMap();
                if (!map.value("failed").toBool()) {
                    succeededEntries.append(entry);
                    const auto id = map.value("provider").toString();
                    const auto prev = m_accountStatus.value(id).toMap().value("result").toString();
                    if (prev == "signedOut" || prev == "cancelled" || prev == "oauthFailed" || prev == "authorized") {
                        m_accountStatus.remove(id);
                        statusCleared = true;
                    }
                }
            }
            if (statusCleared) emit accountStatusChanged();
            if (!succeededEntries.isEmpty()) {
                m_updated = QDateTime::currentMSecsSinceEpoch();
                updateNotifications(succeededEntries);
            }
            if (m_batchFailed) {
                m_error = succeededEntries.isEmpty() && !failure.isEmpty() ? failure :
                    tr("Some usage could not be refreshed.");
                if (succeededEntries.isEmpty()) m_noticeState = m_engine.newObject();
            } else {
                m_error.clear();
            }
        }
        emit changed();
    };
    connect(&process, &QProcess::readyReadStandardOutput, this, [&process, output] {
        output->append(process.readAllStandardOutput());
        if (output->size() > 8 * 1024 * 1024) stop(process);
    });
    connect(&process, &QProcess::readyReadStandardError, this, [&process] { process.readAllStandardError(); });
    connect(&process, &QProcess::finished, this, [finish](int, QProcess::ExitStatus status) { finish(status != QProcess::NormalExit, false); });
    connect(&process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) finish(true, true);
    });
#ifndef Q_OS_WIN
    process.setChildProcessModifier([] { ::setsid(); });
#endif
    process.start(command.first(), command.mid(1));
    if (!*complete) deadline.start(60000);
    emit changed();
}

void DesktopController::updateNotifications(const QVariantList &entries) {
    const auto result = call(m_noticeModel, "transition", {m_noticeState, m_engine.toScriptValue(entries),
        m_settings.value("notifyThreshold").toInt()});
    if (result.isError()) return;
    m_noticeState = result.property("state");
    if (!m_settings.value("notifications").toBool()) return;
    for (const auto &item : result.property("events").toVariant().toList()) {
        auto event = item.toMap();
#ifdef Q_OS_WIN
        emit notificationRequested("AIBar · " + event.value("provider").toString(), event.value("message").toString());
#else
        auto message = QDBusMessage::createMethodCall("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
            "org.freedesktop.Notifications", "Notify");
        message.setArguments({"CodexBar", uint(0), "codexbar", "CodexBar · " + event.value("provider").toString(),
            event.value("message").toString(), QStringList(), QVariantMap(), 8000});
        QDBusConnection::sessionBus().asyncCall(message);
#endif
    }
}

void DesktopController::copySummary() {
    QGuiApplication::clipboard()->setText(call(m_noticeModel, "summary", {m_engine.toScriptValue(m_entries)}).toString());
}

void DesktopController::showWindow(const QString &page) {
    if (page == "spending" && QDateTime::currentMSecsSinceEpoch() - m_costUpdated > 300000) refreshCosts();
    if ((page == "usage" || page == "quick-view") && m_settings.value("refreshOnOpen").toBool()) refresh();
    emit windowRequested(page);
}

void DesktopController::updateLabels() {
    const auto rows = m_engine.toScriptValue(m_entries);
    const auto mode = m_settings.value("quotaDisplay").toString();
    m_summary = call(m_usageModel, "summary", {rows, mode}).toString();
    // The bar keeps its single leading percentage until these are switched on, so an upgrade
    // changes nothing; the limit is display only and never stops a provider being polled.
    auto options = m_engine.newObject();
    options.setProperty("detail", m_settings.value("showBarDetail").toBool());
    options.setProperty("pace", m_settings.value("showPace").toBool());
    options.setProperty("scopedCaps", m_settings.value("showScopedCaps").toBool());
    options.setProperty("maxProviders", m_settings.value("barProviders").toInt());
    m_barEntries = QJsonArray::fromVariantList(
        call(m_usageModel, "barSegments", {rows, mode, options}).toVariant().toList());
}

QJsonObject DesktopController::snapshot() const {
    static const auto extraKeySalt = QUuid::createUuid().toRfc4122();
    QJsonArray compact;
    for (const auto &entry : m_entries) {
        auto row = entry.toMap();
        QJsonArray windows;
        for (const auto &item : row.value("windows").toList()) {
            auto window = item.toMap();
            const auto key = window.value("key").toString();
            if (key.startsWith("extra:")) {
                // Keep provider-controlled IDs opaque over IPC and stable within this backend process.
                const auto identity = row.value("provider").toString() + "/" + key;
                window["key"] = "extra:" + QString::fromLatin1(
                    QCryptographicHash::hash(extraKeySalt + identity.toUtf8(), QCryptographicHash::Sha256).toHex());
            }
            const auto remaining = window.value("remaining").toDouble();
            window["displayValue"] = m_settings.value("quotaDisplay") == "used" ? 100 - remaining : remaining;
            window["displaySuffix"] = m_settings.value("quotaDisplay") == "used" ? "used" : "left";
            window["warning"] = m_settings.value("warningColors").toBool() && remaining <= m_settings.value("notifyThreshold").toInt();
            // This model contains no identity; display fields keep adapters consistent with native windows.
            window["resetText"] = call(m_usageModel, "resetText",
                {window.value("resetsAt").toString(), double(QDateTime::currentMSecsSinceEpoch()), m_settings.value("resetDisplay").toString()}).toString();
            windows.append(QJsonObject::fromVariantMap(window));
        }
        // Plan, status and balances carry no account identity; accountLabel stays out of IPC.
        compact.append(QJsonObject{{"provider", row.value("provider").toString()},
            {"windows", windows},
            {"error", row.value("error").toString()},
            {"plan", row.value("plan").toString()},
            {"status", row.value("status").toString()},
            {"statusLevel", row.value("statusLevel").toString()},
            {"updatedAt", row.value("updatedAt").toString()},
            {"credits", QJsonValue::fromVariant(row.value("credits"))},
            {"extraUsage", QJsonValue::fromVariant(row.value("extraUsage"))},
            {"resetCredits", QJsonValue::fromVariant(row.value("resetCredits"))}});
    }
    QJsonArray spending;
    for (const auto &item : m_spending) {
        const auto row = item.toMap();
        spending.append(QJsonObject{{"provider", row.value("provider").toString()},
            {"today", QJsonValue::fromVariant(row.value("today"))},
            {"month", QJsonValue::fromVariant(row.value("month"))},
            {"tokens", QJsonValue::fromVariant(row.value("tokens"))},
            {"provenance", row.value("provenance").toString()},
            {"error", row.value("error").toString()}});
    }
    return {{"schemaVersion", 1}, {"pid", QCoreApplication::applicationPid()}, {"summary", m_summary}, {"barEntries", m_barEntries},
        {"entries", compact}, {"quotaDisplay", m_settings.value("quotaDisplay").toString()}, {"busy", busy()}, {"stale", stale()}, {"error", m_error},
        {"updated", updated()}, {"costBusy", costBusy()}, {"costProviders", m_spending.size()}, {"costError", m_costError}, {"spending", spending}};
}

bool DesktopController::listen(const QString &socketPath) {
    m_server.setSocketOptions(QLocalServer::UserAccessOption);
    QLocalServer::removeServer(socketPath); // Caller holds the exclusive application lock.
    if (!m_server.listen(socketPath)) return false;
    connect(&m_server, &QLocalServer::newConnection, this, [this] {
        while (auto *socket = m_server.nextPendingConnection()) {
            socket->setReadBufferSize(65537);
            auto input = std::make_shared<QByteArray>();
            auto handled = std::make_shared<bool>(false);
            connect(socket, &QLocalSocket::disconnected, socket, &QObject::deleteLater);
            QTimer::singleShot(3000, socket, [socket] { socket->disconnectFromServer(); });
            connect(socket, &QLocalSocket::readyRead, this, [this, socket, input, handled] {
                if (*handled) return;
                input->append(socket->readAll());
                if (input->size() > 65536) { *handled = true; socket->disconnectFromServer(); return; }
                if (!input->contains('\n')) return;
                *handled = true;
                const auto request = QJsonDocument::fromJson(input->left(input->indexOf('\n'))).object();
                const auto command = request.value("command").toString();
                QJsonObject response{{"ok", true}};
                if (command == "snapshot" || command == "background") {
                    // Panel adapters may opt in to spending without opening the window; reuse its five-minute
                    // cache, and after a failed scan retry at most every few seconds so polling stays bounded.
                    const auto now = QDateTime::currentMSecsSinceEpoch();
                    if (request.value("spending").toBool() && !costBusy() && now - m_costUpdated > 300000 &&
                        (m_costError.isEmpty() || now - m_costRequested > 5000)) {
                        m_costRequested = now;
                        refreshCosts();
                    }
                    response = snapshot();
                }
                else if (command == "autostart") {
                    const auto action = request.value("action").toString();
                    const bool ok = action == "status" || ((action == "enable" || action == "disable") && setLaunchAtLogin(action == "enable"));
                    response = {{"ok", ok}, {"enabled", launchAtLogin()}};
                }
                else if (command == "refresh") { refresh(); refreshCosts(); }
                else if (command == "settings" || command == "usage" || command == "spending" || command == "quick-view") showWindow(command);
                else if (command == "configure" && request.value("settings").isObject()) {
                    const bool ok = saveSettings(request.value("settings").toObject().toVariantMap());
                    response = {{"ok", ok}, {"error", m_configError}};
                } else if (command == "quit") QTimer::singleShot(100, qApp, &QCoreApplication::quit);
                else response = {{"ok", false}, {"error", "Unknown command"}};
                socket->write(QJsonDocument(response).toJson(QJsonDocument::Compact) + '\n');
                socket->disconnectFromServer();
            });
        }
    });
    return true;
}

void DesktopController::loadProviders() {
#ifdef Q_OS_WIN
    for (const auto &id : {"codex", "claude", "copilot", "openrouter", "antigravity", "gemini"}) {
#else
    for (const auto &id : {"codex", "claude", "cursor", "gemini", "copilot", "antigravity"}) {
#endif
        m_providers.append(QVariantMap{
            {"provider", id},
            {"displayName", QString(id)},
            {"supportsApiKey", false},
            {"envVars", QStringList{}},
            {"sourceModes", QStringList{"auto"}},
            {"setupHint", QString()}
        });
    }
    m_catalogDeadline.stop();
    m_catalogDeadline.disconnect();
    m_catalogDeadline.setSingleShot(true);
    m_catalog.disconnect(this);
    auto output = std::make_shared<QByteArray>();
    auto complete = std::make_shared<bool>(false);
    connect(&m_catalogDeadline, &QTimer::timeout, &m_catalog, [this] { stop(m_catalog); });
    connect(&m_catalog, &QProcess::readyReadStandardOutput, this, [this, output] {
        output->append(m_catalog.readAllStandardOutput());
        if (output->size() > 1024 * 1024) stop(m_catalog);
    });
    connect(&m_catalog, &QProcess::readyReadStandardError, this, [this] { m_catalog.readAllStandardError(); });
    connect(&m_catalog, &QProcess::errorOccurred, this, [this, complete](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart || *complete) return;
        *complete = true;
        m_catalogDeadline.stop();
    });
    connect(&m_catalog, &QProcess::finished, this, [this, output, complete](int code, QProcess::ExitStatus status) {
        if (*complete) return;
        *complete = true;
        m_catalogDeadline.stop();
        output->append(m_catalog.readAllStandardOutput());
        if (code || status != QProcess::NormalExit || output->size() > 1024 * 1024) return;
        const auto document = QJsonDocument::fromJson(*output);
        if (!document.isArray()) return;
        QVariantList providers;
        for (const auto &item : document.array()) {
            const auto row = item.toObject();
            const auto id = row.value("provider").toString();
            const auto name = row.value("displayName").toString();
            if (!QRegularExpression("^[a-z0-9-]{1,80}$").match(id).hasMatch() || name.isEmpty()) continue;
            const auto auth = row.value("authentication").toObject();
            QStringList envVars, sourceModes;
            const QRegularExpression authEnvPattern("KEY|TOKEN|COOKIE|SECRET|AUTH", QRegularExpression::CaseInsensitiveOption);
            for (const auto &entry : auth.value("environmentVariables").toArray()) {
                const auto v = entry.toString().trimmed();
                if (!v.isEmpty() && authEnvPattern.match(v).hasMatch() && envVars.size() < 2) envVars.append(v);
            }
            for (const auto &entry : auth.value("sourceModes").toArray()) {
                const auto v = entry.toString().trimmed();
                if (!v.isEmpty() && sourceModes.size() < 8) sourceModes.append(v);
            }
            QString setupHint;
            for (const auto &routeValue : row.value("setup").toObject().value("routes").toArray()) {
                const auto hint = routeValue.toObject().value("hint").toString().trimmed();
                if (!hint.isEmpty()) { setupHint = hint.left(240); break; }
            }
            if (setupHint.isEmpty()) {
                setupHint = auth.value("tokenAccounts").toObject().value("setupHint").toString().trimmed().left(240);
            }
            providers.append(QVariantMap{
                {"provider", id},
                {"displayName", name.left(100)},
                {"supportsApiKey", auth.value("supportsConfigAPIKey").toBool()},
                {"envVars", envVars},
                {"sourceModes", sourceModes},
                {"setupHint", setupHint}
            });
        }
        if (!providers.isEmpty()) { m_providers = providers; emit settingsChanged(); }
    });
#ifndef Q_OS_WIN
    m_catalog.setChildProcessModifier([] { ::setsid(); });
#endif
    m_catalog.start(cliExecutable(), {"config", "providers", "--format", "json"});
    if (!*complete) m_catalogDeadline.start(10000);
}

namespace {
QString codexAuthPath() {
    const auto custom = qEnvironmentVariable("CODEX_HOME").trimmed();
    const auto base = custom.isEmpty() ? (QDir::homePath() + "/.codex") : custom;
    return QDir(base).filePath("auth.json");
}

QString claudeCredentialsPath() {
    const auto custom = qEnvironmentVariable("CLAUDE_CONFIG_DIR").trimmed();
    const auto base = custom.isEmpty() ? (QDir::homePath() + "/.claude") : custom;
    return QDir(base).filePath(".credentials.json");
}

QString geminiCredentialsPath() {
    return QDir(QDir::homePath() + "/.gemini").filePath("oauth_creds.json");
}

QJsonObject readJsonObject(const QString &path) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return {};
    const auto doc = QJsonDocument::fromJson(file.read(256 * 1024));
    return doc.isObject() ? doc.object() : QJsonObject{};
}

bool writePrivateJson(const QString &path, const QJsonObject &object) {
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly)) return false;
    file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    const auto bytes = QJsonDocument(object).toJson(QJsonDocument::Indented);
    if (file.write(bytes) != bytes.size() || !file.commit()) return false;
    QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    return true;
}

QString randomBase64Url(int byteCount) {
    const int wordCount = (byteCount + 3) / 4;
    QByteArray bytes(wordCount * 4, Qt::Uninitialized);
    QRandomGenerator::system()->fillRange(reinterpret_cast<quint32 *>(bytes.data()), wordCount);
    bytes.truncate(byteCount);
    return QString::fromLatin1(bytes.toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
}
} // namespace

void DesktopController::mergeLocalSessions(QVariantMap &saved) const {
    auto markSession = [&saved](const QString &id) {
        auto entry = saved.value(id).toMap();
        entry["hasSession"] = true;
        saved[id] = entry;
    };
    {
        const auto codex = readJsonObject(codexAuthPath());
        const auto tokens = codex.value("tokens").toObject();
        const bool hasToken = !tokens.value("access_token").toString().trimmed().isEmpty() ||
            !tokens.value("accessToken").toString().trimmed().isEmpty() ||
            !codex.value("OPENAI_API_KEY").toString().trimmed().isEmpty();
        if (hasToken) markSession("codex");
    }
    {
        const auto claude = readJsonObject(claudeCredentialsPath());
        const auto oauth = claude.value("claudeAiOauth").toObject();
        if (!oauth.value("accessToken").toString().trimmed().isEmpty()) markSession("claude");
    }
    {
        const auto gemini = readJsonObject(geminiCredentialsPath());
        if (!gemini.value("access_token").toString().trimmed().isEmpty() ||
            !gemini.value("refresh_token").toString().trimmed().isEmpty()) {
            markSession("gemini");
        }
    }
}

void DesktopController::loadSavedCredentials() {
    m_credsDeadline.stop();
    m_credsDeadline.disconnect();
    m_credsDeadline.setSingleShot(true);
    m_creds.disconnect(this);
    stop(m_creds);
    QVariantMap initial;
    mergeLocalSessions(initial);
    if (m_savedCredentials.isEmpty() && !initial.isEmpty()) {
        m_savedCredentials = initial;
        emit accountStatusChanged();
    }
    auto output = std::make_shared<QByteArray>();
    auto complete = std::make_shared<bool>(false);
    connect(&m_credsDeadline, &QTimer::timeout, &m_creds, [this] { stop(m_creds); });
    connect(&m_creds, &QProcess::readyReadStandardOutput, this, [this, output] {
        output->append(m_creds.readAllStandardOutput());
        if (output->size() > 1024 * 1024) stop(m_creds);
    });
    connect(&m_creds, &QProcess::readyReadStandardError, this, [this] { m_creds.readAllStandardError(); });
    connect(&m_creds, &QProcess::errorOccurred, this, [this, complete](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart || *complete) return;
        *complete = true;
        m_credsDeadline.stop();
        QVariantMap saved;
        mergeLocalSessions(saved);
        m_savedCredentials = saved;
        emit accountStatusChanged();
    });
    connect(&m_creds, &QProcess::finished, this, [this, output, complete](int code, QProcess::ExitStatus status) {
        if (*complete) return;
        *complete = true;
        m_credsDeadline.stop();
        output->append(m_creds.readAllStandardOutput());
        QVariantMap saved;
        if (code == 0 && status == QProcess::NormalExit && output->size() <= 1024 * 1024) {
            const auto document = QJsonDocument::fromJson(*output);
            if (document.isObject()) {
                for (const auto &entry : document.object().value("providers").toArray()) {
                    const auto row = entry.toObject();
                    const auto id = row.value("id").toString();
                    if (!QRegularExpression("^[a-z0-9-]{1,80}$").match(id).hasMatch()) continue;
                    const bool hasApiKey = !row.value("apiKey").toString().trimmed().isEmpty();
                    const bool hasTokenAccounts = !row.value("tokenAccounts").toObject().value("accounts").toArray().isEmpty();
                    if (hasApiKey || hasTokenAccounts) {
                        saved[id] = QVariantMap{
                            {"hasApiKey", hasApiKey},
                            {"hasTokenAccounts", hasTokenAccounts}
                        };
                    }
                }
            }
        }
        mergeLocalSessions(saved);
        m_savedCredentials = saved;
        emit accountStatusChanged();
    });
#ifndef Q_OS_WIN
    m_creds.setChildProcessModifier([] { ::setsid(); });
#endif
    // Redacted dump: never passes --show-secrets; only detects whether credentials exist.
    m_creds.start(cliExecutable(), {"config", "dump", "--format", "json"});
    if (!*complete) m_credsDeadline.start(10000);
}

#ifdef Q_OS_WIN
// Per-user login startup: the current user's Run key, so no admin rights are needed.
static const char *kRunKey = "HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run";

bool DesktopController::launchAtLogin() const {
    return QSettings(kRunKey, QSettings::NativeFormat).contains("AIBar");
}

bool DesktopController::setLaunchAtLogin(bool enabled) {
    QSettings run(kRunKey, QSettings::NativeFormat);
    run.remove("CodexBar");
    if (enabled)
        run.setValue("AIBar", "\"" + QDir::toNativeSeparators(QCoreApplication::applicationFilePath()) + "\" --background");
    else
        run.remove("AIBar");
    run.sync();
    if (run.status() != QSettings::NoError) {
        m_configError = tr("Cannot update login startup."); emit settingsChanged(); return false;
    }
    m_configError.clear(); emit settingsChanged(); return true;
}
#else
bool DesktopController::launchAtLogin() const {
    QFile file(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) +
        "/autostart/com.steipete.CodexBar.desktop");
    if (!file.open(QIODevice::ReadOnly)) return false;
    return !QString::fromUtf8(file.readAll()).contains(QRegularExpression("(^|\n)Hidden\\s*=\\s*true(\n|$)"));
}

bool DesktopController::setLaunchAtLogin(bool enabled) {
    const auto path = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) +
        "/autostart/com.steipete.CodexBar.desktop";
    QDir().mkpath(QFileInfo(path).absolutePath());
    QString executable = QCoreApplication::applicationFilePath();
    if (executable.contains('\n') || executable.contains('\r')) return false;
    executable.replace("%", "%%");
    for (const auto &character : {QString("\\"), QString("\""), QString("`"), QString("$")})
        executable.replace(character, "\\" + character);
    const auto content = QString("[Desktop Entry]\nType=Application\nName=CodexBar\nExec=\"%1\" --background\nIcon=codexbar\nTerminal=false\nHidden=%2\n")
        .arg(executable, enabled ? "false" : "true").toUtf8();
    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly) || file.write(content) != content.size() || !file.commit()) {
        m_configError = tr("Cannot update login startup."); emit settingsChanged(); return false;
    }
    m_configError.clear(); emit settingsChanged(); return true;
}
#endif

bool DesktopController::setAccountStatus(const QString &provider, const QString &action, const QString &result) {
    m_accountStatus[provider] = QVariantMap{{"action", action}, {"result", result}};
    emit accountStatusChanged();
    return result == "started";
}

void DesktopController::copyText(const QString &text) {
    if (!text.isEmpty()) QGuiApplication::clipboard()->setText(text);
}

void DesktopController::openExternalUrl(const QString &url) {
    const QUrl parsed(url.trimmed());
    if (!parsed.isValid() || parsed.scheme() != QStringLiteral("https") ||
        parsed.host().isEmpty() || !parsed.userInfo().isEmpty()) return;
    // Only open URLs explicitly issued by an active in-app OAuth session.
    bool allowed = false;
    for (auto it = m_accountStatus.cbegin(); it != m_accountStatus.cend(); ++it) {
        if (it.value().toMap().value("verificationUri").toString() == url.trimmed()) {
            allowed = true;
            break;
        }
    }
    if (allowed) QDesktopServices::openUrl(parsed);
}

static QString antigravityCliExecutablePath() {
    const QString onPath = QStandardPaths::findExecutable("agy");
    if (!onPath.isEmpty()) return QDir::toNativeSeparators(onPath);
#ifdef Q_OS_WIN
    const QString localAppData = qEnvironmentVariable("LOCALAPPDATA");
    const QString home = QDir::homePath();
    const QStringList candidates{
        localAppData + "/agy/bin/agy.exe",
        localAppData + "/Antigravity/bin/agy.exe",
        localAppData + "/Programs/agy/agy.exe",
        home + "/.local/bin/agy.exe",
        home + "/.agy/bin/agy.exe",
    };
    for (const auto &path : candidates) {
        if (!path.isEmpty() && QFile::exists(path)) return QDir::toNativeSeparators(path);
    }
#else
    const QString home = QDir::homePath();
    const QStringList candidates{
        home + "/.local/bin/agy",
        QStringLiteral("/opt/homebrew/bin/agy"),
        QStringLiteral("/usr/local/bin/agy"),
    };
    for (const auto &path : candidates) {
        if (QFile::exists(path)) return path;
    }
#endif
    return {};
}

bool DesktopController::hasLocalCli(const QString &provider) const {
    if (!QRegularExpression("^[a-z0-9-]{1,40}$").match(provider).hasMatch()) return false;
    if (provider == "antigravity") return !antigravityCliExecutablePath().isEmpty();
#ifdef Q_OS_WIN
    return !QStandardPaths::findExecutable(provider).isEmpty() ||
        !QStandardPaths::findExecutable(provider + ".cmd").isEmpty();
#else
    return !QStandardPaths::findExecutable(provider).isEmpty();
#endif
}

// Results are reported per provider so the settings card that started the action can show them in place.
bool DesktopController::accountAction(const QString &provider, const QString &action) {
    if (provider == "copilot" && action == "login") return startCopilotOAuth();
    if (action == "login" && (provider == "codex" || provider == "claude" || provider == "openrouter")) {
        return startPkceOAuth(provider);
    }
    if (provider == "codex" && action == "logout") {
        return clearJsonCredentials("codex", codexAuthPath(), {"tokens", "last_refresh", "OPENAI_API_KEY"});
    }
    if (provider == "claude" && action == "logout") {
        return clearJsonCredentials("claude", claudeCredentialsPath(), {"claudeAiOauth"});
    }
    if (provider == "gemini" && action == "logout") return clearGeminiCredentials();
    if (provider == "openrouter" && action == "logout") return clearOpenRouterKey();
    if (action == "install" && (provider == "antigravity" || provider == "gemini")) {
        return installProviderTool(provider);
    }

    if (!(action == "login" && (provider == "gemini" || provider == "antigravity"))) return false;
#ifdef Q_OS_WIN
    // npm installs provider CLIs as .cmd shims, which only cmd.exe can run.
    QString cli = provider == "antigravity"
        ? antigravityCliExecutablePath()
        : QStandardPaths::findExecutable(provider);
    if (cli.isEmpty() && provider != "antigravity") cli = QStandardPaths::findExecutable(provider + ".cmd");
    if (cli.isEmpty()) return setAccountStatus(provider, action, "missingCli");
    const QStringList command{"/k", QDir::toNativeSeparators(cli)};
    // Windows Terminal opens a visible tab; a GUI app's plain cmd.exe child would get no console window.
    const auto terminal = QStandardPaths::findExecutable("wt");
    const bool started = terminal.isEmpty()
        ? QProcess::startDetached("cmd.exe", QStringList{"/c", "start", "AIBar sign-in", "cmd.exe"} + command)
        : QProcess::startDetached(terminal, QStringList{"new-tab", "cmd.exe"} + command);
    return setAccountStatus(provider, action, started ? "started" : "launchFailed");
#else
    const auto terminal = QStandardPaths::findExecutable("xdg-terminal-exec");
    const auto cli = provider == "antigravity"
        ? antigravityCliExecutablePath()
        : QStandardPaths::findExecutable(provider);
    if (cli.isEmpty()) return setAccountStatus(provider, action, "missingCli");
    if (terminal.isEmpty()) return setAccountStatus(provider, action, "missingTerminal");
    const QStringList arguments{"--hold", "--", cli};
    return setAccountStatus(provider, action, QProcess::startDetached(terminal, arguments) ? "started" : "launchFailed");
#endif
}

void DesktopController::cancelAccountAction(const QString &provider) {
    if (provider == "copilot") {
        m_copilotAuth.disconnect(this);
        stop(m_copilotAuth);
        setAccountStatus("copilot", "login", "cancelled");
    } else if (provider == "codex" || provider == "claude" || provider == "openrouter") {
        stopPkceOAuth(provider);
        setAccountStatus(provider, "login", "cancelled");
    }
}

bool DesktopController::startCopilotOAuth() {
    m_copilotAuth.disconnect(this);
    stop(m_copilotAuth);
    setAccountStatus("copilot", "login", "pending");

    auto buffer = std::make_shared<QByteArray>();
    auto settled = std::make_shared<bool>(false);
    auto *deadline = new QTimer(&m_copilotAuth);
    deadline->setSingleShot(true);
    connect(deadline, &QTimer::timeout, &m_copilotAuth, [this, settled] {
        if (*settled) return;
        *settled = true;
        stop(m_copilotAuth);
        setAccountStatus("copilot", "login", "oauthFailed");
    });

    auto handleLine = [this, settled, deadline](const QByteArray &line) {
        const auto trimmed = line.trimmed();
        if (trimmed.isEmpty()) return;
        const auto doc = QJsonDocument::fromJson(trimmed);
        if (!doc.isObject()) return;
        const auto obj = doc.object();
        const auto status = obj.value("status").toString();
        if (status == "authorization_pending") {
            const auto uri = obj.value("verificationURI").toString().trimmed();
            const auto code = obj.value("userCode").toString().trimmed();
            if (code.isEmpty()) return;
            QVariantMap state{{"action", "login"}, {"result", "deviceCode"}, {"userCode", code}};
            const QUrl parsedUri(uri);
            if (parsedUri.isValid() && parsedUri.scheme() == QStringLiteral("https") &&
                !parsedUri.host().isEmpty() && parsedUri.userInfo().isEmpty()) {
                state["verificationUri"] = uri;
                QDesktopServices::openUrl(parsedUri);
            }
            m_accountStatus["copilot"] = state;
            emit accountStatusChanged();
        } else if (status == "authorized") {
            *settled = true;
            deadline->stop();
            setAccountStatus("copilot", "login", "authorized");
            loadSavedCredentials();
            refresh();
        } else if (status == "failed") {
            *settled = true;
            deadline->stop();
            setAccountStatus("copilot", "login", "oauthFailed");
        }
    };

    connect(&m_copilotAuth, &QProcess::readyReadStandardOutput, this, [this, buffer, handleLine] {
        buffer->append(m_copilotAuth.readAllStandardOutput());
        int newline = buffer->indexOf('\n');
        while (newline >= 0) {
            const auto line = buffer->left(newline);
            buffer->remove(0, newline + 1);
            handleLine(line);
            newline = buffer->indexOf('\n');
        }
    });
    connect(&m_copilotAuth, &QProcess::readyReadStandardError, this, [this] { m_copilotAuth.readAllStandardError(); });
    connect(&m_copilotAuth, &QProcess::finished, this, [this, buffer, settled, deadline, handleLine](int code, QProcess::ExitStatus status) {
        deadline->stop();
        deadline->deleteLater();
        if (!buffer->isEmpty()) {
            handleLine(*buffer);
            buffer->clear();
        }
        if (!*settled) {
            *settled = true;
            const bool ok = code == 0 && status == QProcess::NormalExit;
            setAccountStatus("copilot", "login", ok ? "authorized" : "oauthFailed");
            if (ok) {
                loadSavedCredentials();
                refresh();
            }
        }
    });
    connect(&m_copilotAuth, &QProcess::errorOccurred, this, [this, settled, deadline](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart || *settled) return;
        *settled = true;
        deadline->stop();
        deadline->deleteLater();
        setAccountStatus("copilot", "login", "oauthFailed");
    });
#ifndef Q_OS_WIN
    m_copilotAuth.setChildProcessModifier([] { ::setsid(); });
#endif
    m_copilotAuth.start(cliExecutable(), {"config", "login", "--provider", "copilot", "--json"});
    deadline->start(900000);
    return true;
}

void DesktopController::stopPkceOAuth(const QString &provider) {
    auto it = m_pkceSessions.find(provider);
    if (it == m_pkceSessions.end()) return;
    PkceSession session = it.value();
    m_pkceSessions.erase(it);
    if (session.timeout) { session.timeout->stop(); session.timeout->deleteLater(); }
    if (session.server) { session.server->close(); session.server->deleteLater(); }
    if (session.reply) { session.reply->disconnect(this); session.reply->abort(); session.reply->deleteLater(); }
}

bool DesktopController::startPkceOAuth(const QString &provider) {
    stopPkceOAuth(provider);

    const quint16 requestedPort = (provider == "codex") ? 1455 : 0;
    const QString callbackPath = (provider == "codex") ? QStringLiteral("/auth/callback") : QStringLiteral("/callback");
    const bool requireState = (provider == "codex" || provider == "claude");

    auto *server = new QTcpServer(this);
    if (!server->listen(QHostAddress::LocalHost, requestedPort)) {
        server->deleteLater();
        return setAccountStatus(provider, "login", "oauthFailed");
    }

    // RFC 7636 PKCE: 32 random bytes -> base64url verifier -> SHA-256 base64url challenge.
    const QString verifier = randomBase64Url(32);
    const QString stateToken = randomBase64Url(32);
    const QString challenge = QString::fromLatin1(
        QCryptographicHash::hash(verifier.toUtf8(), QCryptographicHash::Sha256)
            .toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
    const QString redirectUri = QStringLiteral("http://localhost:%1%2").arg(server->serverPort()).arg(callbackPath);

    QUrl authUrl;
    QUrlQuery query;
    if (provider == "codex") {
        authUrl = QUrl(QStringLiteral("https://auth.openai.com/oauth/authorize"));
        query.addQueryItem("response_type", "code");
        query.addQueryItem("client_id", "app_EMoamEEZ73f0CkXaXp7hrann");
        query.addQueryItem("redirect_uri", redirectUri);
        query.addQueryItem("scope", "openid profile email offline_access");
        query.addQueryItem("code_challenge", challenge);
        query.addQueryItem("code_challenge_method", "S256");
        query.addQueryItem("state", stateToken);
        query.addQueryItem("id_token_add_organizations", "true");
        query.addQueryItem("codex_cli_simplified_flow", "true");
    } else if (provider == "claude") {
        authUrl = QUrl(QStringLiteral("https://claude.ai/oauth/authorize"));
        query.addQueryItem("code", "true");
        query.addQueryItem("client_id", "9d1c250a-e61b-44d9-88ed-5944d1962f5e");
        query.addQueryItem("response_type", "code");
        query.addQueryItem("redirect_uri", redirectUri);
        query.addQueryItem("scope", "org:create_api_key user:profile user:inference user:sessions:claude_code");
        query.addQueryItem("code_challenge", challenge);
        query.addQueryItem("code_challenge_method", "S256");
        query.addQueryItem("state", stateToken);
    } else {
        authUrl = QUrl(QStringLiteral("https://openrouter.ai/auth"));
        query.addQueryItem("callback_url", redirectUri);
        query.addQueryItem("code_challenge", challenge);
        query.addQueryItem("code_challenge_method", "S256");
    }
    authUrl.setQuery(query);

    auto *timeout = new QTimer(this);
    timeout->setSingleShot(true);
    connect(timeout, &QTimer::timeout, this, [this, provider] {
        stopPkceOAuth(provider);
        setAccountStatus(provider, "login", "oauthFailed");
    });
    timeout->start(300000);

    m_pkceSessions[provider] = PkceSession{verifier, stateToken, redirectUri, server, nullptr, timeout};

    connect(server, &QTcpServer::newConnection, this, [this, server, provider, callbackPath, requireState] {
        while (auto *socket = server->nextPendingConnection()) {
            auto req = std::make_shared<QByteArray>();
            connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
            QTimer::singleShot(3000, socket, [socket] { socket->disconnectFromHost(); });
            connect(socket, &QTcpSocket::readyRead, this, [this, socket, req, provider, callbackPath, requireState] {
                req->append(socket->readAll());
                if (req->size() > 8192) { socket->disconnectFromHost(); return; }
                const int endOfLine = req->indexOf("\r\n");
                if (endOfLine < 0) return;
                const auto parts = QString::fromLatin1(req->left(endOfLine)).split(' ');
                const bool isGet = parts.size() >= 2 && parts[0] == QStringLiteral("GET");
                const QUrl target = isGet ? QUrl(parts[1]) : QUrl();
                const QUrlQuery params(target);
                const QString code = params.queryItemValue("code", QUrl::FullyDecoded).section('#', 0, 0).trimmed();
                const QString receivedState = params.queryItemValue("state", QUrl::FullyDecoded).trimmed();
                const auto it = m_pkceSessions.constFind(provider);
                const bool hasActive = it != m_pkceSessions.cend() && !it->verifier.isEmpty();
                const bool stateMatches = !requireState || (hasActive && !receivedState.isEmpty() && receivedState == it->state);
                const bool validCallback = isGet && target.path() == callbackPath && !code.isEmpty() && hasActive && stateMatches;
                const QByteArray body = validCallback
                    ? QByteArray("<!doctype html><html><body style=\"font-family:system-ui,sans-serif;padding:32px\">"
                                 "<h2>Signed in</h2><p>You can close this tab and return to ") + kAppBrand + ".</p></body></html>"
                    : QByteArray("<!doctype html><html><body style=\"font-family:system-ui,sans-serif;padding:32px\">"
                                 "<h2>Sign-in incomplete</h2><p>Return to ") + kAppBrand + " and try again.</p></body></html>";
                const QByteArray response =
                    QByteArray(validCallback ? "HTTP/1.1 200 OK\r\n" : "HTTP/1.1 400 Bad Request\r\n") +
                    "Content-Type: text/html; charset=utf-8\r\n"
                    "Cache-Control: no-store\r\n"
                    "Referrer-Policy: no-referrer\r\n"
                    "Connection: close\r\n"
                    "Content-Length: " + QByteArray::number(body.size()) + "\r\n\r\n" + body;
                socket->write(response);
                socket->disconnectFromHost();
                if (validCallback) {
                    if (auto sessionIt = m_pkceSessions.find(provider); sessionIt != m_pkceSessions.end() && sessionIt->server) {
                        sessionIt->server->close();
                        sessionIt->server->deleteLater();
                        sessionIt->server = nullptr;
                    }
                    exchangePkceCode(provider, code, receivedState);
                }
            });
        }
    });

    QVariantMap status{{"action", "login"}, {"result", "oauthPending"}, {"verificationUri", authUrl.toString()}};
    m_accountStatus[provider] = status;
    emit accountStatusChanged();
    QDesktopServices::openUrl(authUrl);
    return true;
}

void DesktopController::exchangePkceCode(const QString &provider, const QString &code, const QString &state) {
    auto it = m_pkceSessions.find(provider);
    if (it == m_pkceSessions.end() || it->verifier.isEmpty()) {
        setAccountStatus(provider, "login", "oauthFailed");
        return;
    }
    const QString verifier = it->verifier;
    const QString redirectUri = it->redirectUri;
    // One-shot guard: consume verifier immediately so replay requests cannot reuse it.
    it->verifier.clear();

    QNetworkRequest request;
    request.setTransferTimeout(15000);
    QByteArray payload;
    if (provider == "codex") {
        request.setUrl(QUrl(QStringLiteral("https://auth.openai.com/oauth/token")));
        request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));
        QUrlQuery form;
        form.addQueryItem("grant_type", "authorization_code");
        form.addQueryItem("client_id", "app_EMoamEEZ73f0CkXaXp7hrann");
        form.addQueryItem("code", code);
        form.addQueryItem("redirect_uri", redirectUri);
        form.addQueryItem("code_verifier", verifier);
        payload = form.toString(QUrl::FullyEncoded).toUtf8();
    } else if (provider == "claude") {
        request.setUrl(QUrl(QStringLiteral("https://platform.claude.com/v1/oauth/token")));
        request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
        const QJsonObject body{
            {"grant_type", "authorization_code"},
            {"client_id", "9d1c250a-e61b-44d9-88ed-5944d1962f5e"},
            {"code", code},
            {"state", state},
            {"redirect_uri", redirectUri},
            {"code_verifier", verifier}
        };
        payload = QJsonDocument(body).toJson(QJsonDocument::Compact);
    } else {
        request.setUrl(QUrl(QStringLiteral("https://openrouter.ai/api/v1/auth/keys")));
        request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
        const QJsonObject body{
            {"code", code},
            {"code_verifier", verifier},
            {"code_challenge_method", "S256"}
        };
        payload = QJsonDocument(body).toJson(QJsonDocument::Compact);
    }

    auto *reply = m_network.post(request, payload);
    it->reply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, provider] {
        const auto data = reply->read(65536);
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool ok = reply->error() == QNetworkReply::NoError && httpStatus >= 200 && httpStatus < 300;
        reply->deleteLater();
        stopPkceOAuth(provider);
        if (!ok) {
            setAccountStatus(provider, "login", "oauthFailed");
            return;
        }
        const auto obj = QJsonDocument::fromJson(data).object();
        if (provider == "openrouter") {
            const QString apiKey = obj.value("key").toString().trimmed();
            if (apiKey.isEmpty()) {
                setAccountStatus(provider, "login", "oauthFailed");
                return;
            }
            persistOpenRouterKey(apiKey);
            return;
        }
        const bool saved = (provider == "codex") ? saveCodexCredentials(obj) : saveClaudeCredentials(obj);
        setAccountStatus(provider, "login", saved ? "authorized" : "oauthFailed");
        if (saved) {
            loadSavedCredentials();
            refresh();
        }
    });
}

bool DesktopController::saveCodexCredentials(const QJsonObject &tokens) {
    const QString accessToken = tokens.value("access_token").toString().trimmed();
    const QString refreshToken = tokens.value("refresh_token").toString().trimmed();
    if (accessToken.isEmpty() || refreshToken.isEmpty()) return false;
    const QString path = codexAuthPath();
    QJsonObject root = readJsonObject(path);
    QJsonObject tokenObj{
        {"access_token", accessToken},
        {"refresh_token", refreshToken}
    };
    const QString idToken = tokens.value("id_token").toString().trimmed();
    if (!idToken.isEmpty()) tokenObj["id_token"] = idToken;
    root["tokens"] = tokenObj;
    root["last_refresh"] = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
    return writePrivateJson(path, root);
}

bool DesktopController::saveClaudeCredentials(const QJsonObject &tokens) {
    const QString accessToken = tokens.value("access_token").toString().trimmed();
    if (accessToken.isEmpty()) return false;
    const QString path = claudeCredentialsPath();
    QJsonObject root = readJsonObject(path);
    QJsonObject oauth{{"accessToken", accessToken}};
    const QString refreshToken = tokens.value("refresh_token").toString().trimmed();
    if (!refreshToken.isEmpty()) oauth["refreshToken"] = refreshToken;
    const qint64 expiresIn = tokens.value("expires_in").toVariant().toLongLong();
    if (expiresIn > 0) oauth["expiresAt"] = QDateTime::currentMSecsSinceEpoch() + expiresIn * 1000;
    const QString scopeStr = tokens.value("scope").toString().trimmed();
    if (!scopeStr.isEmpty()) {
        QJsonArray scopes;
        for (const auto &part : scopeStr.split(' ', Qt::SkipEmptyParts)) scopes.append(part);
        oauth["scopes"] = scopes;
    }
    root["claudeAiOauth"] = oauth;
    return writePrivateJson(path, root);
}

bool DesktopController::clearJsonCredentials(const QString &provider, const QString &path, const QStringList &keys) {
    if (!QFile::exists(path)) {
        m_savedCredentials.remove(provider);
        setAccountStatus(provider, "logout", "signedOut");
        loadSavedCredentials();
        refresh();
        return true;
    }
    QJsonObject root = readJsonObject(path);
    for (const auto &key : keys) root.remove(key);
    const bool ok = root.isEmpty() ? QFile::remove(path) : writePrivateJson(path, root);
    if (ok) m_savedCredentials.remove(provider);
    setAccountStatus(provider, "logout", ok ? "signedOut" : "signOutFailed");
    if (ok) {
        loadSavedCredentials();
        refresh();
    }
    return ok;
}

bool DesktopController::clearGeminiCredentials() {
    const QString path = geminiCredentialsPath();
    const bool ok = !QFile::exists(path) || QFile::remove(path);
    if (ok) m_savedCredentials.remove("gemini");
    setAccountStatus("gemini", "logout", ok ? "signedOut" : "signOutFailed");
    if (ok) {
        loadSavedCredentials();
        refresh();
    }
    return ok;
}

bool DesktopController::installProviderTool(const QString &provider) {
    const QUrl fallbackUrl(provider == "antigravity"
        ? QStringLiteral("https://antigravity.google")
        : QStringLiteral("https://github.com/google-gemini/gemini-cli"));
#ifdef Q_OS_WIN
    const auto launchInTerminal = [](const QString &cmdLine) -> bool {
        const auto terminal = QStandardPaths::findExecutable("wt");
        return terminal.isEmpty()
            ? QProcess::startDetached("cmd.exe", QStringList{"/c", "start", "AIBar install", "cmd.exe", "/k", cmdLine})
            : QProcess::startDetached(terminal, QStringList{"new-tab", "cmd.exe", "/k", cmdLine});
    };
    if (provider == "antigravity") {
        // Install the lightweight official agy CLI via PowerShell and launch it so Google OAuth starts right away.
        // Avoid semicolons because Windows Terminal (wt.exe) treats ';' as a subcommand separator.
        const bool started = launchInTerminal(
            QStringLiteral("powershell.exe -NoProfile -Command \"irm https://antigravity.google/cli/install.ps1 | iex\" && "
                "(if exist \"%LOCALAPPDATA%\\agy\\bin\\agy.exe\" (\"%LOCALAPPDATA%\\agy\\bin\\agy.exe\") "
                "else if exist \"%LOCALAPPDATA%\\Antigravity\\bin\\agy.exe\" (\"%LOCALAPPDATA%\\Antigravity\\bin\\agy.exe\") "
                "else if exist \"%LOCALAPPDATA%\\Programs\\agy\\agy.exe\" (\"%LOCALAPPDATA%\\Programs\\agy\\agy.exe\") "
                "else if exist \"%USERPROFILE%\\.local\\bin\\agy.exe\" (\"%USERPROFILE%\\.local\\bin\\agy.exe\") "
                "else (agy))"));
        return setAccountStatus(provider, "install", started ? "started" : "launchFailed");
    } else if (provider == "gemini") {
        auto npm = QStandardPaths::findExecutable("npm");
        if (npm.isEmpty()) npm = QStandardPaths::findExecutable("npm.cmd");
        if (!npm.isEmpty()) {
            const bool started = launchInTerminal(QStringLiteral("npm install -g @google/gemini-cli && gemini"));
            return setAccountStatus(provider, "install", started ? "started" : "launchFailed");
        }
        const auto winget = QStandardPaths::findExecutable("winget");
        if (!winget.isEmpty()) {
            const bool started = launchInTerminal(
                QStringLiteral("winget install -e --id OpenJS.NodeJS.LTS && \"%ProgramFiles%\\nodejs\\npm.cmd\" install -g @google/gemini-cli && \"%APPDATA%\\npm\\gemini.cmd\""));
            return setAccountStatus(provider, "install", started ? "started" : "launchFailed");
        }
    }
#endif
    QDesktopServices::openUrl(fallbackUrl);
    return setAccountStatus(provider, "install", "installPageOpened");
}

void DesktopController::runOpenRouterCli(const QString &action, const QString &okResult, const QString &failResult,
    const QStringList &args, const QByteArray &stdinPayload)
{
    auto *proc = new QProcess(this);
    auto *deadline = new QTimer(proc);
    deadline->setSingleShot(true);
    connect(deadline, &QTimer::timeout, proc, [proc] { stop(*proc); });
    connect(proc, &QProcess::finished, this, [this, proc, deadline, action, okResult, failResult](int code, QProcess::ExitStatus status) {
        deadline->stop();
        const bool ok = code == 0 && status == QProcess::NormalExit;
        setAccountStatus("openrouter", action, ok ? okResult : failResult);
        if (ok) {
            loadSavedCredentials();
            refresh();
        }
        proc->deleteLater();
    });
    connect(proc, &QProcess::errorOccurred, this, [this, proc, deadline, action, failResult](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart) return;
        deadline->stop();
        setAccountStatus("openrouter", action, failResult);
        proc->deleteLater();
    });
    if (!stdinPayload.isEmpty()) {
        connect(proc, &QProcess::started, proc, [proc, stdinPayload] {
            proc->write(stdinPayload);
            proc->closeWriteChannel();
        });
    }
#ifndef Q_OS_WIN
    proc->setChildProcessModifier([] { ::setsid(); });
#endif
    proc->start(cliExecutable(), args);
    deadline->start(10000);
}

void DesktopController::persistOpenRouterKey(const QString &apiKey) {
    runOpenRouterCli("login", "authorized", "oauthFailed",
        {"config", "set-api-key", "--provider", "openrouter", "--stdin", "--no-enable", "--format", "json"},
        apiKey.toUtf8());
}

bool DesktopController::clearOpenRouterKey() {
    runOpenRouterCli("logout", "signedOut", "signOutFailed",
        {"config", "clear-credential", "--provider", "openrouter", "--api-key", "--format", "json"});
    return true;
}

namespace {
QList<int> parseVersionParts(QString raw) {
    raw = raw.trimmed();
    if (raw.startsWith(QStringLiteral("windows-v"), Qt::CaseInsensitive)) raw = raw.mid(9);
    else if (raw.startsWith(QLatin1Char('v'), Qt::CaseInsensitive)) raw = raw.mid(1);
    QList<int> parts;
    for (const auto &seg : raw.split(QLatin1Char('.'), Qt::SkipEmptyParts)) {
        bool ok = false;
        const int n = seg.toInt(&ok);
        if (!ok || n < 0) return {};
        parts.append(n);
    }
    return parts;
}

bool isNewerVersion(const QString &candidate, const QString &current) {
    const auto a = parseVersionParts(candidate);
    const auto b = parseVersionParts(current);
    if (a.isEmpty() || b.isEmpty()) return false;
    const int len = std::max(a.size(), b.size());
    for (int i = 0; i < len; ++i) {
        const int av = i < a.size() ? a[i] : 0;
        const int bv = i < b.size() ? b[i] : 0;
        if (av != bv) return av > bv;
    }
    return false;
}
} // namespace

void DesktopController::checkForUpdates(bool manual) {
#ifndef Q_OS_WIN
    Q_UNUSED(manual);
    return;
#else
    if (m_updateReply) return;
    const QString current = QCoreApplication::applicationVersion();
    const bool isPortable = !QFile::exists(QCoreApplication::applicationDirPath() + QStringLiteral("/unins000.exe"));
    if (manual) {
        m_updateInfo["state"] = QStringLiteral("checking");
        m_updateInfo["currentVersion"] = current;
        m_updateInfo["isPortable"] = isPortable;
        emit updateInfoChanged();
    }
    QNetworkRequest request(QUrl(QStringLiteral("https://api.github.com/repos/gitjay3/AIBar/releases/latest")));
    request.setTransferTimeout(10000);
    request.setRawHeader("Accept", "application/vnd.github+json");
    request.setRawHeader("User-Agent", QStringLiteral("AIBar/%1").arg(current).toUtf8());
    auto *reply = m_network.get(request);
    m_updateReply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, manual, current, isPortable] {
        m_updateReply = nullptr;
        const auto data = reply->read(256 * 1024);
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool ok = reply->error() == QNetworkReply::NoError && httpStatus >= 200 && httpStatus < 300;
        reply->deleteLater();
        if (!ok) {
            if (manual) {
                m_updateInfo["state"] = QStringLiteral("error");
                emit updateInfoChanged();
            }
            return;
        }
        const auto obj = QJsonDocument::fromJson(data).object();
        const QString tag = obj.value("tag_name").toString().trimmed();
        QString latest = tag;
        if (latest.startsWith(QStringLiteral("windows-v"), Qt::CaseInsensitive)) latest = latest.mid(9);
        else if (latest.startsWith(QLatin1Char('v'), Qt::CaseInsensitive)) latest = latest.mid(1);
        const QString releaseUrl = obj.value("html_url").toString().trimmed();
        const QString expectedPrefix = QStringLiteral("https://github.com/gitjay3/AIBar/releases/");
        QString downloadUrl;
        const QString wantedSuffix = isPortable ? QStringLiteral("-windows-x64.zip") : QStringLiteral("-windows-x64-setup.exe");
        for (const auto &assetVal : obj.value("assets").toArray()) {
            const auto asset = assetVal.toObject();
            const QString name = asset.value("name").toString();
            const QString url = asset.value("browser_download_url").toString().trimmed();
            if (name.endsWith(wantedSuffix, Qt::CaseInsensitive) && url.startsWith(expectedPrefix)) {
                downloadUrl = url;
                break;
            }
        }
        if (downloadUrl.isEmpty() && releaseUrl.startsWith(expectedPrefix)) downloadUrl = releaseUrl;
        const bool newer = isNewerVersion(latest, current) && !downloadUrl.isEmpty();
        m_updateInfo = {
            {"state", newer ? QStringLiteral("available") : (manual ? QStringLiteral("upToDate") : QStringLiteral("idle"))},
            {"currentVersion", current},
            {"latestVersion", latest},
            {"downloadUrl", downloadUrl},
            {"releaseUrl", releaseUrl.startsWith(expectedPrefix) ? releaseUrl : QString()},
            {"isPortable", isPortable}
        };
        emit updateInfoChanged();
    });
#endif
}

void DesktopController::openUpdateDownload() {
#ifdef Q_OS_WIN
    const QString url = m_updateInfo.value("downloadUrl").toString().trimmed();
    const QString fallback = m_updateInfo.value("releaseUrl").toString().trimmed();
    const QString target = !url.isEmpty() ? url : fallback;
    if (!target.startsWith(QStringLiteral("https://github.com/gitjay3/AIBar/releases/"))) return;
    QDesktopServices::openUrl(QUrl(target));
#endif
}
