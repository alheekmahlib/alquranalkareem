#
# Generated file, do not edit.
#

list(APPEND FLUTTER_PLUGIN_LIST
  awesome_notifications
  awesome_notifications_schedules
  camera_desktop
  connectivity_plus
  file_selector_windows
  flutter_onnxruntime
  flutter_timezone
  media_kit_libs_windows_video
  multi_store_review
  record_windows
  url_launcher_windows
  share_plus
  media_kit_video
)

list(APPEND FLUTTER_FFI_PLUGIN_LIST
  sherpa_onnx_windows
)

set(PLUGIN_BUNDLED_LIBRARIES)

foreach(plugin ${FLUTTER_PLUGIN_LIST})
  add_subdirectory(flutter/ephemeral/.plugin_symlinks/${plugin}/windows plugins/${plugin})
  target_link_libraries(${BINARY_NAME} PRIVATE ${plugin}_plugin)
  list(APPEND PLUGIN_BUNDLED_LIBRARIES $<TARGET_FILE:${plugin}_plugin>)
  list(APPEND PLUGIN_BUNDLED_LIBRARIES ${${plugin}_bundled_libraries})
endforeach(plugin)

foreach(ffi_plugin ${FLUTTER_FFI_PLUGIN_LIST})
  add_subdirectory(flutter/ephemeral/.plugin_symlinks/${ffi_plugin}/windows plugins/${ffi_plugin})
  list(APPEND PLUGIN_BUNDLED_LIBRARIES ${${ffi_plugin}_bundled_libraries})
endforeach(ffi_plugin)
