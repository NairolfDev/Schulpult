#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>

#include "win32_window.h"

// A window that hosts a Flutter view, with the Schulpult tray icon.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // |hidden| (autostart): the window stays in the tray until opened.
  FlutterWindow(const flutter::DartProject& project, bool hidden);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // Adds the tray icon, or updates its tooltip.
  void SyncTrayIcon();
  void RemoveTrayIcon(HWND window);
  void ShowTrayMenu(int x, int y);
  void ShowFromTray();

  // The project to run.
  flutter::DartProject project_;
  bool hidden_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // schulpult/tray: texts from Dart, menu actions back.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> tray_channel_;
  HICON tray_icon_ = nullptr;
  bool tray_added_ = false;
  std::wstring tray_tip_, open_label_, sync_label_, autostart_label_,
      quit_label_;
  // "Beenden" or the end of the Windows session: the X no longer hides.
  bool quitting_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
