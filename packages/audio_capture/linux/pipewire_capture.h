#ifndef AUDIO_CAPTURE_PIPEWIRE_CAPTURE_H_
#define AUDIO_CAPTURE_PIPEWIRE_CAPTURE_H_

#include <pipewire/pipewire.h>
#include <spa/param/audio/format-utils.h>

#include <functional>
#include <map>
#include <string>
#include <vector>

// Records from PipeWire on PipeWire's own thread: the monitor of the default
// output, or the default microphone. The session manager moves the stream along
// when the default device changes.
class PipeWireCapture {
 public:
  // All three are called on PipeWire's thread.
  struct Callbacks {
    std::function<void(std::vector<float>)> audio;
    std::function<void(std::string device, bool is_output)> connected;
    std::function<void(std::string reason)> ended;
  };

  explicit PipeWireCapture(Callbacks callbacks);
  ~PipeWireCapture();
  PipeWireCapture(const PipeWireCapture&) = delete;
  PipeWireCapture& operator=(const PipeWireCapture&) = delete;

  // Returns an empty string, or what went wrong. An empty target follows the
  // default device.
  std::string Start(bool microphone, const std::string& target);

 private:
  struct Node {
    std::string name;
    bool is_sink;
  };

  std::string Connect(bool microphone, const std::string& target);
  std::string OpenStream(bool microphone, const std::string& target);
  void WatchRegistry();
  void Process();
  void AnnounceSource();

  static void OnProcess(void* data);
  static void OnStateChanged(void* data, pw_stream_state old_state,
                             pw_stream_state state, const char* error);
  static void OnGlobal(void* data, uint32_t id, uint32_t permissions,
                       const char* type, uint32_t version,
                       const spa_dict* props);
  static void OnGlobalRemove(void* data, uint32_t id);
  static void OnCoreError(void* data, uint32_t id, int seq, int res,
                          const char* message);

  Callbacks callbacks_;
  pw_thread_loop* loop_ = nullptr;
  pw_context* context_ = nullptr;
  pw_core* core_ = nullptr;
  pw_stream* stream_ = nullptr;
  pw_registry* registry_ = nullptr;
  spa_hook stream_hook_ = {};
  spa_hook registry_hook_ = {};
  spa_hook core_hook_ = {};
  pw_stream_events stream_events_ = {};
  pw_registry_events registry_events_ = {};
  pw_core_events core_events_ = {};

  // What the graph holds, to tell which device our stream is linked to.
  std::map<uint32_t, Node> nodes_;
  // Link id to its output and input node.
  std::map<uint32_t, std::pair<uint32_t, uint32_t>> links_;
  uint32_t announced_ = SPA_ID_INVALID;
};

#endif  // AUDIO_CAPTURE_PIPEWIRE_CAPTURE_H_
