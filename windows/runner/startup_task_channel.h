#ifndef RUNNER_STARTUP_TASK_CHANNEL_H_
#define RUNNER_STARTUP_TASK_CHANNEL_H_

#include <flutter/binary_messenger.h>

void RegisterStartupTaskChannel(flutter::BinaryMessenger* messenger);

#endif  // RUNNER_STARTUP_TASK_CHANNEL_H_
