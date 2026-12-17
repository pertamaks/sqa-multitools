#include "startup_task_channel.h"

#include <windows.h>
#include <appmodel.h>

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <winrt/Windows.ApplicationModel.h>
#include <winrt/Windows.Foundation.h>

#include <memory>
#include <string>

namespace {

using winrt::Windows::ApplicationModel::StartupTask;
using winrt::Windows::ApplicationModel::StartupTaskState;

bool IsRunningAsMsix() {
  UINT32 length = 0;
  LONG rc = GetCurrentPackageFamilyName(&length, nullptr);
  return rc == ERROR_INSUFFICIENT_BUFFER || rc == ERROR_SUCCESS;
}

std::string StateToString(StartupTaskState state) {
  switch (state) {
    case StartupTaskState::Disabled:
      return "disabled";
    case StartupTaskState::DisabledByUser:
      return "disabledByUser";
    case StartupTaskState::Enabled:
      return "enabled";
    case StartupTaskState::DisabledByPolicy:
      return "disabledByPolicy";
    case StartupTaskState::EnabledByPolicy:
      return "enabledByPolicy";
    default:
      return "disabled";
  }
}

winrt::hstring Utf8ToHstring(const std::string& str) {
  if (str.empty()) return winrt::hstring{};
  int size = MultiByteToWideChar(CP_UTF8, 0, str.c_str(),
                                 static_cast<int>(str.size()), nullptr, 0);
  std::wstring wstr(size, 0);
  MultiByteToWideChar(CP_UTF8, 0, str.c_str(), static_cast<int>(str.size()),
                      &wstr[0], size);
  return winrt::hstring{wstr};
}

std::string ExtractTaskId(const flutter::MethodCall<flutter::EncodableValue>& call) {
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
  if (!args) return "sqa_multitools_startup";
  auto it = args->find(flutter::EncodableValue("taskId"));
  if (it != args->end()) {
    if (const auto* val = std::get_if<std::string>(&it->second)) {
      return *val;
    }
  }
  return "sqa_multitools_startup";
}

}  // namespace

void RegisterStartupTaskChannel(flutter::BinaryMessenger* messenger) {
  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "com.sqa.multitools/startup_task",
          &flutter::StandardMethodCodec::GetInstance());

  channel->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
             result) {
        const std::string& method = call.method_name();

        if (method == "isMsix") {
          result->Success(flutter::EncodableValue(IsRunningAsMsix()));
          return;
        }

        if (!IsRunningAsMsix()) {
          result->Error("NOT_MSIX",
                        "StartupTask API is only available in MSIX builds.");
          return;
        }

        try {
          winrt::hstring taskId = Utf8ToHstring(ExtractTaskId(call));
          auto task = StartupTask::GetAsync(taskId).get();

          if (method == "getState") {
            result->Success(
                flutter::EncodableValue(StateToString(task.State())));
          } else if (method == "requestEnable") {
            auto newState = task.RequestEnableAsync().get();
            result->Success(flutter::EncodableValue(StateToString(newState)));
          } else if (method == "disable") {
            task.Disable();
            result->Success(flutter::EncodableValue("disabled"));
          } else {
            result->NotImplemented();
          }
        } catch (const winrt::hresult_error& ex) {
          result->Error("WINRT_ERROR", winrt::to_string(ex.message()));
        } catch (const std::exception& ex) {
          result->Error("NATIVE_ERROR", ex.what());
        }
      });

  // Keep channel alive for the lifetime of the messenger.
  channel.release();
}
