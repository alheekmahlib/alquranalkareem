# Shared by the Windows and Linux builds (included right before the generated
# plugins in windows/CMakeLists.txt and linux/CMakeLists.txt).
#
# flutter_onnxruntime >= 1.9 fetches ONNX Runtime release archives from
# github.com/microsoft/onnxruntime, which disappeared from GitHub in November
# 2026 and 404s every release asset (upstream: masicai/flutter_onnxruntime#80).
# The plugin's CMake `file(DOWNLOAD)` has no STATUS check, so the failure only
# surfaces later as a confusing "ONNX Runtime extraction directory doesn't
# exist" error.
#
# Workaround: pre-place ONNX Runtime into the exact directory the plugin
# expects, fetched from the still-available Microsoft.ML.OnnxRuntime NuGet
# package instead, so the plugin skips its own broken download. The plugin's
# expected directory name includes the version, hence the ONNXRUNTIME_VERSION
# override below (the plugin's own 1.28.3 default is gone from NuGet too).
# Remove this file once a flutter_onnxruntime release fixes the download
# source.
set(ONNXRUNTIME_VERSION "1.32.0")

if(CMAKE_SYSTEM_NAME STREQUAL "Windows")
  set(_ORT_PLATFORM "win")
  if(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(_ORT_ARCH "x64")
  else()
    set(_ORT_ARCH "x86")
  endif()
elseif(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  set(_ORT_PLATFORM "linux")
  if(CMAKE_SYSTEM_PROCESSOR MATCHES "x86_64")
    set(_ORT_ARCH "x64")
  elseif(CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64")
    set(_ORT_ARCH "aarch64")
  else()
    message(FATAL_ERROR "Unsupported architecture: ${CMAKE_SYSTEM_PROCESSOR}")
  endif()
else()
  return() # macOS/iOS go through SPM/CocoaPods, not this CMake path.
endif()

set(_ORT_EXTRACT_DIR
    "${CMAKE_BINARY_DIR}/plugins/flutter_onnxruntime/onnxruntime/onnxruntime-${_ORT_PLATFORM}-${_ORT_ARCH}-${ONNXRUNTIME_VERSION}")

if(NOT EXISTS "${_ORT_EXTRACT_DIR}/include/onnxruntime_cxx_api.h")
  set(_ORT_NUPKG_URL "https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/${ONNXRUNTIME_VERSION}/microsoft.ml.onnxruntime.${ONNXRUNTIME_VERSION}.nupkg")
  set(_ORT_STAGE_DIR "${CMAKE_BINARY_DIR}/onnxruntime_nuget")
  set(_ORT_ZIP_FILE "${_ORT_STAGE_DIR}/microsoft.ml.onnxruntime.${ONNXRUNTIME_VERSION}.zip")

  message(STATUS "Fetching ONNX Runtime ${ONNXRUNTIME_VERSION} from NuGet...")
  file(MAKE_DIRECTORY "${_ORT_STAGE_DIR}")
  file(DOWNLOAD "${_ORT_NUPKG_URL}" "${_ORT_ZIP_FILE}" STATUS _ORT_DL_STATUS
       SHOW_PROGRESS)
  list(GET _ORT_DL_STATUS 0 _ORT_DL_CODE)
  if(NOT _ORT_DL_CODE EQUAL 0)
    list(GET _ORT_DL_STATUS 1 _ORT_DL_ERR)
    file(REMOVE "${_ORT_ZIP_FILE}")
    message(FATAL_ERROR "Failed to download ONNX Runtime from NuGet (${_ORT_NUPKG_URL}): ${_ORT_DL_ERR}")
  endif()

  file(MAKE_DIRECTORY "${_ORT_STAGE_DIR}/extracted")
  execute_process(
    COMMAND ${CMAKE_COMMAND} -E tar xf "${_ORT_ZIP_FILE}"
    WORKING_DIRECTORY "${_ORT_STAGE_DIR}/extracted"
    RESULT_VARIABLE _ORT_TAR_RES)
  if(NOT _ORT_TAR_RES EQUAL 0)
    message(FATAL_ERROR "Failed to extract the ONNX Runtime NuGet package: ${_ORT_ZIP_FILE}")
  endif()

  # Re-layout the NuGet structure (build/native/include,
  # runtimes/<rid>/native) into the flat include/lib layout the plugin expects.
  file(MAKE_DIRECTORY "${_ORT_EXTRACT_DIR}/include")
  file(MAKE_DIRECTORY "${_ORT_EXTRACT_DIR}/lib")
  file(GLOB _ORT_HEADERS "${_ORT_STAGE_DIR}/extracted/build/native/include/*")
  file(GLOB _ORT_LIBS
       "${_ORT_STAGE_DIR}/extracted/runtimes/${_ORT_PLATFORM}-${_ORT_ARCH}/native/*")
  file(COPY ${_ORT_HEADERS} DESTINATION "${_ORT_EXTRACT_DIR}/include")
  file(COPY ${_ORT_LIBS} DESTINATION "${_ORT_EXTRACT_DIR}/lib")

  file(REMOVE_RECURSE "${_ORT_STAGE_DIR}")
endif()
