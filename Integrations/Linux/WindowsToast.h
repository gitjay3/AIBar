#pragma once

#include <functional>
#include <string>

// Windows toast notifications for the unpackaged desktop app, so alerts no longer depend on a visible
// tray icon (QSystemTrayIcon::showMessage is a balloon on the notification-area icon).
// Kept free of Qt headers: Qt's signals/slots/emit macros collide with C++/WinRT.
namespace WindowsToast {

// Gives this process an explicit AppUserModelID and registers it per user under
// HKCU\Software\Classes\AppUserModelId (display name and icon), which Windows requires before an
// unpackaged app may raise toasts. Call before any window is shown.
bool registerApp(const std::wstring &appId, const std::wstring &displayName, const std::wstring &iconPath);

// Shows a two-line toast. onActivated runs on a Windows thread-pool thread when the toast is clicked
// while the app is running; marshal to the GUI thread before touching Qt objects.
// Returns false if WinRT rejected the toast, so the caller can fall back to the tray balloon.
bool show(const std::wstring &appId, const std::wstring &title, const std::wstring &body,
    std::function<void()> onActivated);

} // namespace WindowsToast
