#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <windowsx.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {

constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kTrayId = 1;
enum TrayCommand : UINT { kOpen = 1, kSync, kAutostart, kQuit };

// Autostart: the user's Run key starts Schulpult hidden in the tray. The
// uninstaller removes the value (packaging/windows/schulpult.iss).
constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kRunValue[] = L"Schulpult";

bool IsAutostart() {
  return ::RegGetValueW(HKEY_CURRENT_USER, kRunKey, kRunValue, RRF_RT_REG_SZ,
                        nullptr, nullptr, nullptr) == ERROR_SUCCESS;
}

bool SetAutostart(bool on) {
  if (!on) {
    LSTATUS status =
        ::RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, kRunValue);
    return status == ERROR_SUCCESS || status == ERROR_FILE_NOT_FOUND;
  }
  wchar_t exe[MAX_PATH];
  DWORD length = ::GetModuleFileNameW(nullptr, exe, MAX_PATH);
  if (length == 0 || length == MAX_PATH) return false;
  std::wstring command = L"\"" + std::wstring(exe, length) + L"\" --hidden";
  return ::RegSetKeyValueW(
             HKEY_CURRENT_USER, kRunKey, kRunValue, REG_SZ, command.c_str(),
             static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t))) ==
         ERROR_SUCCESS;
}

// Explorer restarted: the icon has to be added again.
UINT TaskbarCreated() {
  static const UINT message = ::RegisterWindowMessageW(L"TaskbarCreated");
  return message;
}

std::wstring Utf16FromUtf8(const std::string& text) {
  if (text.empty()) return std::wstring();
  int length = ::MultiByteToWideChar(CP_UTF8, 0, text.data(),
                                     static_cast<int>(text.size()), nullptr, 0);
  std::wstring result(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                        result.data(), length);
  return result;
}

std::wstring Text(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return std::wstring();
  const auto* text = std::get_if<std::string>(&it->second);
  return text ? Utf16FromUtf8(*text) : std::wstring();
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             bool hidden)
    : project_(project), hidden_(hidden) {}

FlutterWindow::~FlutterWindow() {
  // windowManager.destroy() (the in-app update) only ends the message loop:
  // the window still exists here, OnDestroy comes too late to know it.
  RemoveTrayIcon(GetHandle());
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // The icon appears once Dart sends its texts (lib/core/services/tray.dart).
  tray_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "schulpult/tray",
          &flutter::StandardMethodCodec::GetInstance());
  tray_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "getAutostart") {
          result->Success(flutter::EncodableValue(IsAutostart()));
          return;
        }
        if (call.method_name() == "setAutostart") {
          const auto* on = std::get_if<bool>(call.arguments());
          if (on && SetAutostart(*on)) {
            result->Success();
          } else {
            result->Error("registry", "Autostart could not be changed");
          }
          return;
        }
        const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (call.method_name() != "update" || !args) {
          result->NotImplemented();
          return;
        }
        tray_tip_ = Text(*args, "tooltip");
        open_label_ = Text(*args, "open");
        sync_label_ = Text(*args, "sync");
        autostart_label_ = Text(*args, "autostart");
        quit_label_ = Text(*args, "quit");
        SyncTrayIcon();
        // False: no notification area yet (just signed in); Dart retries.
        result->Success(flutter::EncodableValue(tray_added_));
      });

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    if (!hidden_) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (tray_icon_) {
    ::DestroyIcon(tray_icon_);
    tray_icon_ = nullptr;
  }
  tray_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::SyncTrayIcon() {
  if (!tray_icon_) {
    tray_icon_ = static_cast<HICON>(::LoadImageW(
        ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
        ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON), 0));
  }
  NOTIFYICONDATAW data = {sizeof(data)};
  data.hWnd = GetHandle();
  data.uID = kTrayId;
  data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = tray_icon_;
  wcsncpy_s(data.szTip, tray_tip_.c_str(), _TRUNCATE);
  if (tray_added_) {
    ::Shell_NotifyIconW(NIM_MODIFY, &data);
    return;
  }
  // NIM_ADD fails for an icon Explorer still has (TaskbarCreated without a
  // restart, e.g. on a DPI change): then it is ours, keep it.
  if (!::Shell_NotifyIconW(NIM_ADD, &data) &&
      !::Shell_NotifyIconW(NIM_MODIFY, &data)) {
    return;
  }
  data.uVersion = NOTIFYICON_VERSION_4;
  ::Shell_NotifyIconW(NIM_SETVERSION, &data);
  tray_added_ = true;
}

// Explorer knows the icon by its window: remove it while that still exists
// (Win32Window clears the handle before OnDestroy), or it stays as a ghost.
void FlutterWindow::RemoveTrayIcon(HWND window) {
  if (!tray_added_ || !window) return;
  NOTIFYICONDATAW data = {sizeof(data)};
  data.hWnd = window;
  data.uID = kTrayId;
  ::Shell_NotifyIconW(NIM_DELETE, &data);
  tray_added_ = false;
}

void FlutterWindow::ShowTrayMenu(int x, int y) {
  HMENU menu = ::CreatePopupMenu();
  ::AppendMenuW(menu, MF_STRING, kOpen, open_label_.c_str());
  ::AppendMenuW(menu, MF_STRING, kSync, sync_label_.c_str());
  // Only for a setup install: Dart sends no label for the ZIP.
  if (!autostart_label_.empty()) {
    ::AppendMenuW(menu, MF_STRING | (IsAutostart() ? MF_CHECKED : 0),
                  kAutostart, autostart_label_.c_str());
  }
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kQuit, quit_label_.c_str());
  ::SetMenuDefaultItem(menu, kOpen, FALSE);
  HWND window = GetHandle();
  // Without this the menu stays open when clicking elsewhere.
  ::SetForegroundWindow(window);
  UINT align = ::GetSystemMetrics(SM_MENUDROPALIGNMENT) ? TPM_RIGHTALIGN
                                                        : TPM_LEFTALIGN;
  UINT command = ::TrackPopupMenuEx(
      menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | align, x, y, window, nullptr);
  ::PostMessageW(window, WM_NULL, 0, 0);
  ::DestroyMenu(menu);
  switch (command) {
    case kOpen:
      ShowFromTray();
      break;
    case kSync:
      tray_channel_->InvokeMethod("sync", nullptr);
      break;
    case kAutostart: {
      bool on = !IsAutostart();
      if (SetAutostart(on)) {
        tray_channel_->InvokeMethod(
            "autostart", std::make_unique<flutter::EncodableValue>(on));
      }
      break;
    }
    case kQuit:
      quitting_ = true;
      ::DestroyWindow(window);
      break;
  }
}

void FlutterWindow::ShowFromTray() {
  HWND window = GetHandle();
  ::ShowWindow(window, ::IsIconic(window) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window);
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == kTrayMessage) {
    switch (LOWORD(lparam)) {
      case NIN_SELECT:
      case NIN_KEYSELECT:
        ShowFromTray();
        break;
      case WM_CONTEXTMENU:
        ShowTrayMenu(GET_X_LPARAM(wparam), GET_Y_LPARAM(wparam));
        break;
    }
    return 0;
  }
  if (message == TaskbarCreated()) {
    // Explorer (re)started, also after an autostart that came too early.
    tray_added_ = false;
    if (!tray_tip_.empty()) SyncTrayIcon();
    return 0;
  }
  switch (message) {
    case WM_CLOSE:
      // The X (and Alt+F4) hide the window into the tray, before Flutter or
      // a plugin can act on it. Without an icon there is no way back: close.
      if (!quitting_ && tray_added_) {
        ::ShowWindow(hwnd, SW_HIDE);
        tray_channel_->InvokeMethod("closedToTray", nullptr);
        return 0;
      }
      break;
    case WM_WINDOWPOSCHANGED:
      // Shown in any way (tray, a second start, Dart): Dart catches up on
      // what waited (maximizing, the update check). WM_SHOWWINDOW misses
      // SW_SHOWNORMAL.
      if ((reinterpret_cast<const WINDOWPOS*>(lparam)->flags &
           SWP_SHOWWINDOW) &&
          tray_channel_) {
        tray_channel_->InvokeMethod("shown", nullptr);
      }
      break;
    case WM_DESTROY:
      RemoveTrayIcon(hwnd);
      break;
    case WM_QUERYENDSESSION:
      // Signing out, shutting down, or an installer closing Schulpult.
      return TRUE;
    case WM_ENDSESSION:
      if (wparam) {
        quitting_ = true;
        ::DestroyWindow(hwnd);
        return 0;
      }
      break;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
