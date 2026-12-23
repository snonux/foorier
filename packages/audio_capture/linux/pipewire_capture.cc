#include "pipewire_capture.h"

#include <cstdlib>
#include <cstring>

namespace {

constexpr uint32_t kRate = 48000;
constexpr uint32_t kChannels = 2;

std::string Lookup(const spa_dict* props, const char* key) {
  const char* value = props == nullptr ? nullptr : spa_dict_lookup(props, key);
  return value == nullptr ? "" : value;
}

uint32_t LookupId(const spa_dict* props, const char* key) {
  const std::string value = Lookup(props, key);
  return value.empty() ? SPA_ID_INVALID
                       : static_cast<uint32_t>(strtoul(value.c_str(), nullptr, 10));
}

}  // namespace

PipeWireCapture::PipeWireCapture(Callbacks callbacks)
    : callbacks_(std::move(callbacks)) {
  static const bool initialised = [] {
    pw_init(nullptr, nullptr);
    return true;
  }();
  (void)initialised;
}

PipeWireCapture::~PipeWireCapture() {
  if (loop_ == nullptr) return;
  // Joins PipeWire's thread first, so no callback can run from here on.
  pw_thread_loop_stop(loop_);
  if (stream_ != nullptr) pw_stream_destroy(stream_);
  if (registry_ != nullptr) {
    pw_proxy_destroy(reinterpret_cast<pw_proxy*>(registry_));
  }
  if (core_ != nullptr) pw_core_disconnect(core_);
  if (context_ != nullptr) pw_context_destroy(context_);
  pw_thread_loop_destroy(loop_);
}

std::string PipeWireCapture::Start(bool microphone, const std::string& target) {
  loop_ = pw_thread_loop_new("foorier-capture", nullptr);
  if (loop_ == nullptr) return "Could not create a PipeWire loop";
  if (pw_thread_loop_start(loop_) != 0) return "Could not start PipeWire's thread";
  pw_thread_loop_lock(loop_);
  const std::string error = Connect(microphone, target);
  pw_thread_loop_unlock(loop_);
  return error;
}

std::string PipeWireCapture::Connect(bool microphone, const std::string& target) {
  context_ = pw_context_new(pw_thread_loop_get_loop(loop_), nullptr, 0);
  if (context_ == nullptr) return "Could not create a PipeWire context";
  core_ = pw_context_connect(context_, nullptr, 0);
  if (core_ == nullptr) return "PipeWire is not running";
  core_events_.version = PW_VERSION_CORE_EVENTS;
  core_events_.error = OnCoreError;
  pw_core_add_listener(core_, &core_hook_, &core_events_, this);
  WatchRegistry();
  return OpenStream(microphone, target);
}

std::string PipeWireCapture::OpenStream(bool microphone, const std::string& target) {
  pw_properties* props = pw_properties_new(
      PW_KEY_MEDIA_TYPE, "Audio", PW_KEY_MEDIA_CATEGORY, "Capture",
      PW_KEY_MEDIA_ROLE, "Music", PW_KEY_APP_NAME, "Foorier",
      PW_KEY_NODE_NAME, "foorier", PW_KEY_NODE_LATENCY, "512/48000", nullptr);
  if (!microphone) {
    // The monitor of an output rather than a microphone.
    pw_properties_set(props, PW_KEY_STREAM_CAPTURE_SINK, "true");
    // Listening alone must not keep the sound card awake: with nothing
    // playing, the output may suspend and simply stops sending.
    pw_properties_set(props, PW_KEY_NODE_PASSIVE, "true");
  }
  if (!target.empty()) pw_properties_set(props, PW_KEY_TARGET_OBJECT, target.c_str());

  stream_ = pw_stream_new(core_, "Foorier", props);
  if (stream_ == nullptr) return "Could not create a PipeWire stream";
  stream_events_.version = PW_VERSION_STREAM_EVENTS;
  stream_events_.process = OnProcess;
  stream_events_.state_changed = OnStateChanged;
  pw_stream_add_listener(stream_, &stream_hook_, &stream_events_, this);

  uint8_t buffer[1024];
  spa_pod_builder builder;
  spa_pod_builder_init(&builder, buffer, sizeof(buffer));
  spa_audio_info_raw info = {};
  info.format = SPA_AUDIO_FORMAT_F32;
  info.rate = kRate;
  info.channels = kChannels;
  info.position[0] = SPA_AUDIO_CHANNEL_FL;
  info.position[1] = SPA_AUDIO_CHANNEL_FR;
  const spa_pod* params[1] = {
      spa_format_audio_raw_build(&builder, SPA_PARAM_EnumFormat, &info)};
  // Not real-time: Process allocates and calls into the app.
  const auto flags = static_cast<pw_stream_flags>(PW_STREAM_FLAG_AUTOCONNECT |
                                                  PW_STREAM_FLAG_MAP_BUFFERS);
  if (pw_stream_connect(stream_, PW_DIRECTION_INPUT, PW_ID_ANY, flags, params, 1) < 0) {
    return "Could not connect the PipeWire stream";
  }
  return "";
}

void PipeWireCapture::WatchRegistry() {
  registry_ = pw_core_get_registry(core_, PW_VERSION_REGISTRY, 0);
  if (registry_ == nullptr) return;  // Only the device name is lost.
  registry_events_.version = PW_VERSION_REGISTRY_EVENTS;
  registry_events_.global = OnGlobal;
  registry_events_.global_remove = OnGlobalRemove;
  pw_registry_add_listener(registry_, &registry_hook_, &registry_events_, this);
}

void PipeWireCapture::Process() {
  pw_buffer* buffer = pw_stream_dequeue_buffer(stream_);
  if (buffer == nullptr) return;
  const spa_data& data = buffer->buffer->datas[0];
  if (data.data != nullptr && data.chunk != nullptr) {
    const uint32_t offset = SPA_MIN(data.chunk->offset, data.maxsize);
    const uint32_t size = SPA_MIN(data.chunk->size, data.maxsize - offset);
    // Whole stereo frames only.
    const size_t samples = size / sizeof(float) / kChannels * kChannels;
    const float* first = reinterpret_cast<const float*>(
        static_cast<const uint8_t*>(data.data) + offset);
    if (samples > 0) callbacks_.audio(std::vector<float>(first, first + samples));
  }
  pw_stream_queue_buffer(stream_, buffer);
}

// Reports the device our stream is linked to, whenever it changes.
void PipeWireCapture::AnnounceSource() {
  if (stream_ == nullptr) return;
  const uint32_t own = pw_stream_get_node_id(stream_);
  if (own == SPA_ID_INVALID) return;
  for (const auto& link : links_) {
    if (link.second.second != own) continue;
    const auto node = nodes_.find(link.second.first);
    if (node == nodes_.end() || node->first == announced_) continue;
    announced_ = node->first;
    callbacks_.connected(node->second.name, node->second.is_sink);
    return;
  }
}

void PipeWireCapture::OnProcess(void* data) {
  static_cast<PipeWireCapture*>(data)->Process();
}

void PipeWireCapture::OnStateChanged(void* data, pw_stream_state,
                                     pw_stream_state state, const char* error) {
  auto* self = static_cast<PipeWireCapture*>(data);
  if (state == PW_STREAM_STATE_ERROR) {
    self->callbacks_.ended(error == nullptr ? "The PipeWire stream failed" : error);
  } else {
    // The node id is only known once the stream is connected.
    self->AnnounceSource();
  }
}

void PipeWireCapture::OnGlobal(void* data, uint32_t id, uint32_t,
                               const char* type, uint32_t,
                               const spa_dict* props) {
  auto* self = static_cast<PipeWireCapture*>(data);
  if (strcmp(type, PW_TYPE_INTERFACE_Node) == 0) {
    std::string name = Lookup(props, PW_KEY_NODE_DESCRIPTION);
    if (name.empty()) name = Lookup(props, PW_KEY_NODE_NAME);
    self->nodes_[id] = {name, Lookup(props, PW_KEY_MEDIA_CLASS) == "Audio/Sink"};
  } else if (strcmp(type, PW_TYPE_INTERFACE_Link) == 0) {
    self->links_[id] = {LookupId(props, PW_KEY_LINK_OUTPUT_NODE),
                        LookupId(props, PW_KEY_LINK_INPUT_NODE)};
    self->AnnounceSource();
  }
}

void PipeWireCapture::OnGlobalRemove(void* data, uint32_t id) {
  auto* self = static_cast<PipeWireCapture*>(data);
  self->nodes_.erase(id);
  self->links_.erase(id);
}

void PipeWireCapture::OnCoreError(void* data, uint32_t id, int, int res,
                                  const char* message) {
  // Only a lost connection ends the capture; other errors concern one object.
  if (id == PW_ID_CORE && res == -EPIPE) {
    static_cast<PipeWireCapture*>(data)->callbacks_.ended(message);
  }
}
