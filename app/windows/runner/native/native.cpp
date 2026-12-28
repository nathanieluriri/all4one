#include "native.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.SpeechSynthesis.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Storage.h>

#include <fstream>
#include <functional>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using Result = flutter::MethodResult<EncodableValue>;
using Channel = flutter::MethodChannel<EncodableValue>;
namespace wf = winrt::Windows::Foundation;
namespace wm = winrt::Windows::Media;
namespace wss = winrt::Windows::Storage;
namespace tts = winrt::Windows::Media::SpeechSynthesis;

constexpr UINT kWork = WM_APP + 41;

std::string Text(const EncodableMap& m, const char* key) {
  auto it = m.find(EncodableValue(key));
  if (it == m.end()) return "";
  const auto* s = std::get_if<std::string>(&it->second);
  return s ? *s : "";
}

int64_t Number(const EncodableMap& m, const char* key) {
  auto it = m.find(EncodableValue(key));
  if (it == m.end()) return 0;
  if (const auto* a = std::get_if<int32_t>(&it->second)) return *a;
  if (const auto* b = std::get_if<int64_t>(&it->second)) return *b;
  return 0;
}

bool Flag(const EncodableMap& m, const char* key) {
  auto it = m.find(EncodableValue(key));
  if (it == m.end()) return false;
  const auto* b = std::get_if<bool>(&it->second);
  return b && *b;
}

wf::TimeSpan Ms(int64_t ms) {
  return std::chrono::duration_cast<wf::TimeSpan>(std::chrono::milliseconds(ms));
}

EncodableList Voices() {
  EncodableList out;
  const auto best = tts::SpeechSynthesizer::DefaultVoice();
  auto add = [&](const tts::VoiceInformation& v) {
    out.push_back(EncodableValue(EncodableMap{
        {EncodableValue("id"), EncodableValue(winrt::to_string(v.Id()))},
        {EncodableValue("name"), EncodableValue(winrt::to_string(v.DisplayName()))},
        {EncodableValue("lang"), EncodableValue(winrt::to_string(v.Language()))},
    }));
  };
  if (best) add(best);
  for (const auto& v : tts::SpeechSynthesizer::AllVoices()) {
    if (!best || v.Id() != best.Id()) add(v);
  }
  return out;
}

void Say(const std::string& text, const std::string& voice, const std::string& path) {
  tts::SpeechSynthesizer speaker;
  for (const auto& v : tts::SpeechSynthesizer::AllVoices()) {
    if (winrt::to_string(v.Id()) == voice) speaker.Voice(v);
  }
  const auto stream = speaker.SynthesizeTextToStreamAsync(winrt::to_hstring(text)).get();
  const auto size = static_cast<uint32_t>(stream.Size());
  wss::Streams::DataReader reader(stream.GetInputStreamAt(0));
  reader.LoadAsync(size).get();
  std::vector<uint8_t> bytes(size);
  reader.ReadBytes(bytes);
  const std::wstring to(winrt::to_hstring(path)), part = to + L".part";
  {
    std::ofstream file(part, std::ios::binary);
    file.write(reinterpret_cast<const char*>(bytes.data()), size);
    if (!file) throw winrt::hresult_error(E_FAIL);
  }
  if (!::MoveFileExW(part.c_str(), to.c_str(), MOVEFILE_REPLACE_EXISTING)) winrt::throw_last_error();
}

}  // namespace

struct Native::State : std::enable_shared_from_this<Native::State> {
  HWND window = nullptr;
  std::unique_ptr<Channel> speech, media;
  std::mutex lock;
  std::vector<std::function<void()>> jobs;
  wm::SystemMediaTransportControls controls{nullptr};
  std::string art;

  void Post(std::function<void()> job) {
    {
      std::lock_guard<std::mutex> hold(lock);
      jobs.push_back(std::move(job));
    }
    ::PostMessage(window, kWork, 0, 0);
  }

  void Key(const char* name, int64_t ms = 0) {
    Post([this, name, ms] {
      if (media) media->InvokeMethod(name, std::make_unique<EncodableValue>(ms));
    });
  }

  void Open() {
    if (controls) return;
    auto interop = winrt::get_activation_factory<wm::SystemMediaTransportControls, ISystemMediaTransportControlsInterop>();
    winrt::check_hresult(interop->GetForWindow(window, winrt::guid_of<wm::SystemMediaTransportControls>(), winrt::put_abi(controls)));
    controls.IsPlayEnabled(true);
    controls.IsPauseEnabled(true);
    controls.IsNextEnabled(true);
    controls.IsPreviousEnabled(true);
    controls.IsFastForwardEnabled(true);
    controls.IsRewindEnabled(true);
    controls.IsStopEnabled(true);
    controls.ButtonPressed([this](const auto&, const wm::SystemMediaTransportControlsButtonPressedEventArgs& e) {
      using Button = wm::SystemMediaTransportControlsButton;
      switch (e.Button()) {
        case Button::Play: Key("play"); break;
        case Button::Pause: Key("pause"); break;
        case Button::Stop: Key("stop"); break;
        case Button::Next: Key("next"); break;
        case Button::Previous: Key("previous"); break;
        case Button::FastForward: Key("forward"); break;
        case Button::Rewind: Key("back"); break;
        default: break;
      }
    });
    controls.PlaybackPositionChangeRequested([this](const auto&, const wm::PlaybackPositionChangeRequestedEventArgs& e) {
      Key("seek", std::chrono::duration_cast<std::chrono::milliseconds>(e.RequestedPlaybackPosition()).count());
    });
  }

  // Files open on a thread of their own, as Windows won't wait for them on this one.
  void Art(const std::string& path) {
    if (path == art) return;
    art = path;
    if (path.empty()) return;
    std::thread([this, self = shared_from_this(), path] {
      try {
        winrt::init_apartment();
        std::wstring file(winrt::to_hstring(path));
        for (auto& c : file) if (c == L'/') c = L'\\';
        auto found = wss::StorageFile::GetFileFromPathAsync(file).get();
        auto picture = wss::Streams::RandomAccessStreamReference::CreateFromFile(found);
        Post([this, path, picture] {
          if (path != art || !controls) return;
          controls.DisplayUpdater().Thumbnail(picture);
          controls.DisplayUpdater().Update();
        });
      } catch (const winrt::hresult_error&) {
      }
    }).detach();
  }

  void Update(const EncodableMap& m) {
    Open();
    controls.IsEnabled(true);
    controls.PlaybackStatus(Flag(m, "playing") ? wm::MediaPlaybackStatus::Playing : wm::MediaPlaybackStatus::Paused);
    auto shown = controls.DisplayUpdater();
    shown.Type(wm::MediaPlaybackType::Music);
    shown.MusicProperties().Title(winrt::to_hstring(Text(m, "title")));
    shown.MusicProperties().Artist(winrt::to_hstring(Text(m, "artist")));
    shown.MusicProperties().AlbumTitle(winrt::to_hstring(Text(m, "album")));
    shown.Update();
    Art(Text(m, "art"));
    wm::SystemMediaTransportControlsTimelineProperties line;
    line.StartTime(Ms(0));
    line.MinSeekTime(Ms(0));
    line.Position(Ms(Number(m, "position")));
    line.EndTime(Ms(Number(m, "length")));
    line.MaxSeekTime(Ms(Number(m, "length")));
    controls.UpdateTimelineProperties(line);
  }
};

Native::Native(HWND window, flutter::BinaryMessenger* messenger) : state_(std::make_shared<State>()) {
  state_->window = window;
  const auto* codec = &flutter::StandardMethodCodec::GetInstance();
  state_->speech = std::make_unique<Channel>(messenger, "all4one/speech", codec);
  state_->media = std::make_unique<Channel>(messenger, "all4one/media", codec);

  std::weak_ptr<State> weak = state_;
  state_->speech->SetMethodCallHandler([weak](const flutter::MethodCall<EncodableValue>& call, std::unique_ptr<Result> result) {
    std::shared_ptr<Result> answer = std::move(result);
    const auto* given = std::get_if<EncodableMap>(call.arguments());
    const EncodableMap args = given ? *given : EncodableMap();
    const std::string method = call.method_name();
    if (method != "voices" && method != "say") {
      answer->NotImplemented();
      return;
    }
    // Waiting for a voice is only allowed off the window's thread.
    std::thread([weak, answer, args, method] {
      winrt::init_apartment();
      std::function<void()> reply;
      try {
        if (method == "voices") {
          const EncodableValue list(Voices());
          reply = [answer, list] { answer->Success(list); };
        } else {
          Say(Text(args, "text"), Text(args, "voice"), Text(args, "path"));
          reply = [answer] { answer->Success(); };
        }
      } catch (const winrt::hresult_error& e) {
        const std::string why = winrt::to_string(e.message());
        reply = [answer, why] { answer->Error("speech", why); };
      }
      winrt::uninit_apartment();
      if (auto state = weak.lock()) state->Post(std::move(reply));
    }).detach();
  });

  state_->media->SetMethodCallHandler([weak](const flutter::MethodCall<EncodableValue>& call, std::unique_ptr<Result> result) {
    auto state = weak.lock();
    if (!state) return;
    try {
      const auto* args = std::get_if<EncodableMap>(call.arguments());
      if (call.method_name() == "update" && args) {
        state->Update(*args);
      } else if (call.method_name() == "clear") {
        if (state->controls) state->controls.IsEnabled(false);
      }
      result->Success();
    } catch (const winrt::hresult_error& e) {
      result->Error("media", winrt::to_string(e.message()));
    }
  });
}

Native::~Native() {
  if (state_->controls) state_->controls.IsEnabled(false);
  state_->speech->SetMethodCallHandler(nullptr);
  state_->media->SetMethodCallHandler(nullptr);
}

bool Native::Handle(UINT message) {
  if (message != kWork) return false;
  std::vector<std::function<void()>> now;
  {
    std::lock_guard<std::mutex> hold(state_->lock);
    now.swap(state_->jobs);
  }
  for (auto& job : now) job();
  return true;
}
