#ifndef RUNNER_NATIVE_H_
#define RUNNER_NATIVE_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

#include <memory>

// Windows' own voices, and the media keys and the player on the lock screen.
class Native {
 public:
  Native(HWND window, flutter::BinaryMessenger* messenger);
  ~Native();

  // Runs what other threads left for the window's thread.
  bool Handle(UINT message);

 private:
  struct State;
  std::shared_ptr<State> state_;
};

#endif  // RUNNER_NATIVE_H_
