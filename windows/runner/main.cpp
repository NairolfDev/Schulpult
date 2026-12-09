#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <cwchar>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // One Schulpult per user session. A second start brings the first one to
  // the front; started by autostart (--hidden) it only ends. Debug builds
  // use their own name, so `flutter run` works next to the installed app.
#ifdef NDEBUG
  const wchar_t* mutex_name = L"Local\\NairolfDev.Schulpult";
#else
  const wchar_t* mutex_name = L"Local\\NairolfDev.Schulpult.Debug";
#endif
  ::CreateMutexW(nullptr, FALSE, mutex_name);
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    if (!wcsstr(command_line, L"--hidden")) {
      HWND first = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Schulpult");
      if (first) {
        ::ShowWindow(first, ::IsIconic(first) ? SW_RESTORE : SW_SHOW);
        ::SetForegroundWindow(first);
      }
    }
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, wcsstr(command_line, L"--hidden") != nullptr);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Schulpult", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
