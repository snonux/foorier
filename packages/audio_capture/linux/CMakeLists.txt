cmake_minimum_required(VERSION 3.13)

project(audio_capture LANGUAGES CXX)

# Used when generating builds using this plugin; must not be changed.
set(PLUGIN_NAME "audio_capture_plugin")

find_package(PkgConfig REQUIRED)
pkg_check_modules(PIPEWIRE REQUIRED IMPORTED_TARGET libpipewire-0.3)

add_library(${PLUGIN_NAME} SHARED
  "audio_capture_plugin.cc"
  "pipewire_capture.cc"
)

apply_standard_settings(${PLUGIN_NAME})

# Only what FLUTTER_PLUGIN_EXPORT marks is visible to other plugins.
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE
  flutter PkgConfig::GTK PkgConfig::PIPEWIRE)

# PipeWire comes from the system: its client library must match the daemon.
set(audio_capture_bundled_libraries "" PARENT_SCOPE)
