#include "WindowsToast.h"

#define NOMINMAX
#include <windows.h>
#include <shobjidl_core.h>

#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Notifications.h>

#include <deque>
#include <mutex>

namespace WindowsToast {

namespace {

bool setString(HKEY key, const wchar_t *name, const std::wstring &value) {
    return RegSetValueExW(key, name, 0, REG_SZ, reinterpret_cast<const BYTE *>(value.c_str()),
               DWORD((value.size() + 1) * sizeof(wchar_t))) == ERROR_SUCCESS;
}

// A toast's Activated handler only fires while its ToastNotification object is alive; keep the most
// recent ones (older toasts have long left the screen and Action Center keeps no handler anyway).
std::mutex g_liveMutex;
std::deque<winrt::Windows::UI::Notifications::ToastNotification> g_live;

} // namespace

bool registerApp(const std::wstring &appId, const std::wstring &displayName, const std::wstring &iconPath) {
    const bool idSet = SUCCEEDED(SetCurrentProcessExplicitAppUserModelID(appId.c_str()));
    HKEY key = nullptr;
    const std::wstring path = L"Software\\Classes\\AppUserModelId\\" + appId;
    if (RegCreateKeyExW(HKEY_CURRENT_USER, path.c_str(), 0, nullptr, 0, KEY_SET_VALUE, nullptr, &key, nullptr) !=
        ERROR_SUCCESS)
        return false;
    bool ok = setString(key, L"DisplayName", displayName);
    if (!iconPath.empty()) ok = setString(key, L"IconUri", iconPath) && ok;
    RegCloseKey(key);
    return idSet && ok;
}

bool show(const std::wstring &appId, const std::wstring &title, const std::wstring &body,
    std::function<void()> onActivated) {
    using namespace winrt::Windows::UI::Notifications;
    try {
        // ToastText02: a bold first line and a wrapped second line. Text nodes need no XML escaping.
        auto xml = ToastNotificationManager::GetTemplateContent(ToastTemplateType::ToastText02);
        auto lines = xml.GetElementsByTagName(L"text");
        lines.Item(0).AppendChild(xml.CreateTextNode(winrt::hstring(title)));
        lines.Item(1).AppendChild(xml.CreateTextNode(winrt::hstring(body)));
        ToastNotification toast(xml);
        if (onActivated) {
            toast.Activated([onActivated](const ToastNotification &, const winrt::Windows::Foundation::IInspectable &) {
                onActivated();
            });
        }
        ToastNotificationManager::CreateToastNotifier(winrt::hstring(appId)).Show(toast);
        std::lock_guard<std::mutex> lock(g_liveMutex);
        g_live.push_back(toast);
        while (g_live.size() > 8) g_live.pop_front();
        return true;
    } catch (...) {
        return false;
    }
}

} // namespace WindowsToast
