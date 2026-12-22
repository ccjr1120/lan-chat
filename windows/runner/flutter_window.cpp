#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shlobj.h>
#include <windows.h>

#include <chrono>
#include <cstring>
#include <ctime>
#include <fstream>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableValue;

std::wstring Utf16(const std::string& text) {
  if (text.empty()) return std::wstring();
  int size = MultiByteToWideChar(CP_UTF8, 0, text.data(),
                                 static_cast<int>(text.size()), nullptr, 0);
  std::wstring result(size, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                      result.data(), size);
  return result;
}

std::string Utf8(const std::wstring& text) {
  if (text.empty()) return std::string();
  int size = WideCharToMultiByte(CP_UTF8, 0, text.data(),
                                 static_cast<int>(text.size()), nullptr, 0,
                                 nullptr, nullptr);
  std::string result(size, '\0');
  WideCharToMultiByte(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                      result.data(), size, nullptr, nullptr);
  return result;
}

// Puts the files on the clipboard as CF_HDROP so File Explorer can paste them.
bool CopyFilesToClipboard(HWND window, const std::vector<std::wstring>& paths) {
  size_t chars = 1;
  for (const auto& path : paths) chars += path.size() + 1;
  HGLOBAL files = GlobalAlloc(GHND, sizeof(DROPFILES) + chars * sizeof(wchar_t));
  if (!files) return false;
  auto* drop = static_cast<DROPFILES*>(GlobalLock(files));
  drop->pFiles = sizeof(DROPFILES);
  drop->fWide = TRUE;
  auto* cursor = reinterpret_cast<wchar_t*>(reinterpret_cast<BYTE*>(drop) +
                                            sizeof(DROPFILES));
  for (const auto& path : paths) {
    std::memcpy(cursor, path.c_str(), (path.size() + 1) * sizeof(wchar_t));
    cursor += path.size() + 1;
  }
  *cursor = L'\0';
  GlobalUnlock(files);

  HGLOBAL effect = GlobalAlloc(GHND, sizeof(DWORD));
  if (effect) {
    *static_cast<DWORD*>(GlobalLock(effect)) = DROPEFFECT_COPY;
    GlobalUnlock(effect);
  }
  if (!OpenClipboard(window)) {
    GlobalFree(files);
    if (effect) GlobalFree(effect);
    return false;
  }
  EmptyClipboard();
  bool ok = SetClipboardData(CF_HDROP, files) != nullptr;
  if (!ok) GlobalFree(files);
  if (effect &&
      !SetClipboardData(RegisterClipboardFormatW(CFSTR_PREFERREDDROPEFFECT),
                        effect)) {
    GlobalFree(effect);
  }
  CloseClipboard();
  return ok;
}

bool RevealInExplorer(const std::wstring& path) {
  PIDLIST_ABSOLUTE item = nullptr;
  if (FAILED(SHParseDisplayName(path.c_str(), nullptr, &item, 0, nullptr))) {
    return false;
  }
  HRESULT result = SHOpenFolderAndSelectItems(item, 0, nullptr, 0);
  CoTaskMemFree(item);
  return SUCCEEDED(result);
}

// Writes pasted image bytes to %TEMP%\LAN Chat\Image <time><extension>.
std::optional<std::wstring> WriteTempImage(const std::vector<BYTE>& bytes,
                                           const wchar_t* extension) {
  wchar_t temp[MAX_PATH];
  DWORD length = GetTempPathW(MAX_PATH, temp);
  if (length == 0 || length > MAX_PATH) return std::nullopt;
  std::wstring folder = std::wstring(temp) + L"LAN Chat";
  CreateDirectoryW(folder.c_str(), nullptr);
  SYSTEMTIME now;
  GetLocalTime(&now);
  wchar_t name[64];
  swprintf_s(name, L"\\Image %04d-%02d-%02d %02d.%02d.%02d.%03d%s", now.wYear,
             now.wMonth, now.wDay, now.wHour, now.wMinute, now.wSecond,
             now.wMilliseconds, extension);
  std::wstring path = folder + name;
  std::ofstream output(path, std::ios::binary);
  if (!output) return std::nullopt;
  output.write(reinterpret_cast<const char*>(bytes.data()),
               static_cast<std::streamsize>(bytes.size()));
  if (!output) return std::nullopt;
  return path;
}

// Files copied in File Explorer, or a screenshot saved as a temporary image.
EncodableList ReadClipboardFiles(HWND window) {
  EncodableList result;
  if (!OpenClipboard(window)) return result;
  if (HANDLE handle = GetClipboardData(CF_HDROP)) {
    if (auto drop = static_cast<HDROP>(GlobalLock(handle))) {
      UINT count = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
      for (UINT i = 0; i < count; i++) {
        UINT size = DragQueryFileW(drop, i, nullptr, 0);
        std::wstring path(size + 1, L'\0');
        DragQueryFileW(drop, i, path.data(), size + 1);
        path.resize(size);
        DWORD attributes = GetFileAttributesW(path.c_str());
        if (attributes != INVALID_FILE_ATTRIBUTES &&
            !(attributes & FILE_ATTRIBUTE_DIRECTORY)) {
          result.push_back(EncodableValue(Utf8(path)));
        }
      }
      GlobalUnlock(handle);
    }
    CloseClipboard();
    return result;
  }

  std::vector<BYTE> bytes;
  const wchar_t* extension = L".png";
  UINT png = RegisterClipboardFormatW(L"PNG");
  if (HANDLE handle = GetClipboardData(png)) {
    if (auto data = static_cast<const BYTE*>(GlobalLock(handle))) {
      bytes.assign(data, data + GlobalSize(handle));
      GlobalUnlock(handle);
    }
  } else if (HANDLE handle = GetClipboardData(CF_DIB)) {
    // CF_DIB is a BMP file without its file header; prepend one.
    if (auto data = static_cast<const BYTE*>(GlobalLock(handle))) {
      SIZE_T size = GlobalSize(handle);
      if (size >= sizeof(BITMAPINFOHEADER)) {
        auto* info = reinterpret_cast<const BITMAPINFOHEADER*>(data);
        DWORD colors = info->biClrUsed;
        if (colors == 0 && info->biBitCount <= 8) colors = 1u << info->biBitCount;
        DWORD masks = (info->biSize == sizeof(BITMAPINFOHEADER) &&
                       info->biCompression == BI_BITFIELDS)
                          ? 3 * sizeof(DWORD)
                          : 0;
        BITMAPFILEHEADER header = {};
        header.bfType = 0x4D42;
        header.bfSize = static_cast<DWORD>(sizeof(header) + size);
        header.bfOffBits = static_cast<DWORD>(
            sizeof(header) + info->biSize + masks + colors * sizeof(RGBQUAD));
        auto* head = reinterpret_cast<const BYTE*>(&header);
        bytes.assign(head, head + sizeof(header));
        bytes.insert(bytes.end(), data, data + size);
        extension = L".bmp";
      }
      GlobalUnlock(handle);
    }
  }
  CloseClipboard();
  if (!bytes.empty()) {
    if (auto path = WriteTempImage(bytes, extension)) {
      result.push_back(EncodableValue(Utf8(*path)));
    }
  }
  return result;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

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
  RegisterFilesChannel();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::RegisterFilesChannel() {
  files_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "lanchat/files",
          &flutter::StandardMethodCodec::GetInstance());
  files_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const std::string& method = call.method_name();
        const auto* path = std::get_if<std::string>(call.arguments());
        if (method == "copyFiles") {
          const auto* list = std::get_if<EncodableList>(call.arguments());
          std::vector<std::wstring> paths;
          if (list) {
            for (const auto& item : *list) {
              if (const auto* text = std::get_if<std::string>(&item)) {
                paths.push_back(Utf16(*text));
              }
            }
          }
          if (paths.empty()) {
            result->Error("invalid_arguments", "Expected file paths");
          } else if (CopyFilesToClipboard(GetHandle(), paths)) {
            result->Success();
          } else {
            result->Error("copy_failed", "Unable to write to the clipboard");
          }
        } else if (method == "reveal") {
          if (!path) {
            result->Error("invalid_arguments", "Expected a path");
          } else if (RevealInExplorer(Utf16(*path))) {
            result->Success();
          } else {
            result->Error("reveal_failed", "Unable to open File Explorer");
          }
        } else if (method == "openFolder") {
          if (!path) {
            result->Error("invalid_arguments", "Expected a path");
            return;
          }
          auto opened = reinterpret_cast<INT_PTR>(
              ShellExecuteW(nullptr, L"open", Utf16(*path).c_str(), nullptr,
                            nullptr, SW_SHOWNORMAL));
          if (opened > 32) {
            result->Success();
          } else {
            result->Error("open_failed", "Unable to open File Explorer");
          }
        } else if (method == "clipboardFiles") {
          result->Success(EncodableValue(ReadClipboardFiles(GetHandle())));
        } else {
          result->NotImplemented();
        }
      });
}

void FlutterWindow::OnDestroy() {
  files_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
