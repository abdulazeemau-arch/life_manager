#include "utils.h"

#include <flutter_windows.h>
#include <io.h>
#include <stdio.h>
#include <windows.h>

#include <iostream>

void CreateAndAttachConsole() {
  if (::AllocConsole()) {
    FILE* unused;
    if (freopen_s(&unused, "CONOUT$", "w", stdout)) _dup2(_fileno(stdout), 1);
    if (freopen_s(&unused, "CONOUT$", "w", stderr)) _dup2(_fileno(stdout), 2);
    std::ios::sync_with_stdio();
    FlutterDesktopResyncOutputStreams();
  }
}

std::vector<std::string> GetCommandLineArguments() {
  int argc;
  wchar_t** argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  if (!argv) return {};
  std::vector<std::string> arguments;
  for (int i = 1; i < argc; ++i) arguments.push_back(Utf8FromUtf16(argv[i]));
  ::LocalFree(argv);
  return arguments;
}

std::string Utf8FromUtf16(const wchar_t* value) {
  if (!value) return {};
  const int input_length = static_cast<int>(wcsnlen(value, 32767));
  const int target_length = ::WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS,
                                                   value, input_length, nullptr, 0,
                                                   nullptr, nullptr);
  if (target_length <= 0) return {};
  std::string result(target_length, '\0');
  if (::WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, value, input_length,
                            result.data(), target_length, nullptr, nullptr) == 0) {
    return {};
  }
  return result;
}
