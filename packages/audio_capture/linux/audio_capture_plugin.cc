#include "include/audio_capture/audio_capture_plugin.h"

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

#include <cstring>
#include <memory>

#include "pipewire_capture.h"

#define AUDIO_CAPTURE_PLUGIN(obj)                                     \
  (G_TYPE_CHECK_INSTANCE_CAST((obj), audio_capture_plugin_get_type(), \
                              AudioCapturePlugin))

struct _AudioCapturePlugin {
  GObject parent_instance;
  FlEventChannel* events;
  gboolean listening;
  PipeWireCapture* capture;
  // Counts captures, so sound still queued from a stopped one is dropped.
  guint generation;
};

G_DEFINE_TYPE(AudioCapturePlugin, audio_capture_plugin, g_object_get_type())

namespace {

// An event on its way from PipeWire's thread to the main thread, the only one
// that may talk to Flutter.
struct Pending {
  AudioCapturePlugin* plugin;
  guint generation;
  FlValue* value;
};

gboolean deliver(gpointer data) {
  std::unique_ptr<Pending> pending(static_cast<Pending*>(data));
  AudioCapturePlugin* self = pending->plugin;
  if (self->listening && pending->generation == self->generation) {
    fl_event_channel_send(self->events, pending->value, nullptr, nullptr);
  }
  fl_value_unref(pending->value);
  g_object_unref(self);
  return G_SOURCE_REMOVE;
}

void post(AudioCapturePlugin* self, guint generation, FlValue* value) {
  auto* pending = new Pending{AUDIO_CAPTURE_PLUGIN(g_object_ref(self)), generation, value};
  // Above idle priority, or a busy screen would delay the sound.
  g_idle_add_full(G_PRIORITY_DEFAULT, deliver, pending, nullptr);
}

void stop_capture(AudioCapturePlugin* self) {
  self->generation++;
  delete self->capture;
  self->capture = nullptr;
}

FlMethodResponse* start_capture(AudioCapturePlugin* self, FlValue* args) {
  stop_capture(self);
  FlValue* source = fl_value_lookup_string(args, "source");
  FlValue* target = fl_value_lookup_string(args, "target");
  const bool microphone =
      source != nullptr && strcmp(fl_value_get_string(source), "microphone") == 0;
  const std::string target_name =
      target != nullptr && fl_value_get_type(target) == FL_VALUE_TYPE_STRING
          ? fl_value_get_string(target)
          : "";

  const guint generation = self->generation;
  PipeWireCapture::Callbacks callbacks;
  callbacks.audio = [self, generation](std::vector<float> samples) {
    post(self, generation, fl_value_new_float32_list(samples.data(), samples.size()));
  };
  callbacks.connected = [self, generation](std::string device, bool is_output) {
    FlValue* map = fl_value_new_map();
    fl_value_set_string_take(map, "device", fl_value_new_string(device.c_str()));
    fl_value_set_string_take(map, "output", fl_value_new_bool(is_output));
    post(self, generation, map);
  };
  callbacks.ended = [self, generation](std::string reason) {
    FlValue* map = fl_value_new_map();
    fl_value_set_string_take(map, "ended", fl_value_new_string(reason.c_str()));
    post(self, generation, map);
  };
  self->capture = new PipeWireCapture(std::move(callbacks));
  const std::string error = self->capture->Start(microphone, target_name);
  if (error.empty()) return FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  stop_capture(self);
  return FL_METHOD_RESPONSE(fl_method_error_response_new("failed", error.c_str(), nullptr));
}

void method_call_cb(FlMethodChannel*, FlMethodCall* call, gpointer user_data) {
  AudioCapturePlugin* self = AUDIO_CAPTURE_PLUGIN(user_data);
  const gchar* method = fl_method_call_get_name(call);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(method, "start") == 0) {
    response = start_capture(self, fl_method_call_get_args(call));
  } else if (strcmp(method, "stop") == 0 || strcmp(method, "release") == 0) {
    // There is no consent to give back here, so both are the same.
    stop_capture(self);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  fl_method_call_respond(call, response, nullptr);
}

FlMethodErrorResponse* listen_cb(FlEventChannel*, FlValue*, gpointer user_data) {
  AUDIO_CAPTURE_PLUGIN(user_data)->listening = TRUE;
  return nullptr;
}

FlMethodErrorResponse* cancel_cb(FlEventChannel*, FlValue*, gpointer user_data) {
  AUDIO_CAPTURE_PLUGIN(user_data)->listening = FALSE;
  return nullptr;
}

}  // namespace

static void audio_capture_plugin_dispose(GObject* object) {
  AudioCapturePlugin* self = AUDIO_CAPTURE_PLUGIN(object);
  stop_capture(self);
  g_clear_object(&self->events);
  G_OBJECT_CLASS(audio_capture_plugin_parent_class)->dispose(object);
}

static void audio_capture_plugin_class_init(AudioCapturePluginClass* klass) {
  G_OBJECT_CLASS(klass)->dispose = audio_capture_plugin_dispose;
}

static void audio_capture_plugin_init(AudioCapturePlugin* self) {}

void audio_capture_plugin_register_with_registrar(FlPluginRegistrar* registrar) {
  AudioCapturePlugin* plugin =
      AUDIO_CAPTURE_PLUGIN(g_object_new(audio_capture_plugin_get_type(), nullptr));
  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) methods = fl_method_channel_new(
      messenger, "org.snonux.audio_capture", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(methods, method_call_cb,
                                            g_object_ref(plugin), g_object_unref);
  plugin->events = fl_event_channel_new(
      messenger, "org.snonux.audio_capture/events", FL_METHOD_CODEC(codec));
  fl_event_channel_set_stream_handlers(plugin->events, listen_cb, cancel_cb,
                                       plugin, nullptr);
  g_object_unref(plugin);
}
