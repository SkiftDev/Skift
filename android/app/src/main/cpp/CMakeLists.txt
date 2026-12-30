cmake_minimum_required(VERSION 3.22.1)

project("skift_bitperfect" LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_subdirectory(sound_lab)

find_library(log-lib log)

if(LARRBI_DISCORD)
    find_package(discord_partner_sdk REQUIRED CONFIG)
    add_library(skift_discord SHARED discord_presence.cpp)
    target_link_libraries(skift_discord PRIVATE discord_partner_sdk::discord_partner_sdk)
    target_link_options(skift_discord PRIVATE "-Wl,-z,max-page-size=16384")
endif()

# Bit-perfect AAudio exclusive output via Google Oboe (pinned 1.11.0) with
# format/rate conversion compiled out.
include(FetchContent)
get_filename_component(_skift_cxx_root "${CMAKE_CURRENT_SOURCE_DIR}/../../../.cxx" ABSOLUTE)
if(NOT FETCHCONTENT_SOURCE_DIR_OBOE)
    file(GLOB _cached_oboe_cmakes "${_skift_cxx_root}/*/*/*/_deps/oboe-src/CMakeLists.txt")
    if(_cached_oboe_cmakes)
        list(GET _cached_oboe_cmakes 0 _cached_oboe_cmake)
        get_filename_component(_cached_oboe_dir "${_cached_oboe_cmake}" DIRECTORY)
        set(FETCHCONTENT_SOURCE_DIR_OBOE "${_cached_oboe_dir}" CACHE PATH "" FORCE)
    endif()
endif()
set(OBOE_DISABLE_CONVERSION ON CACHE BOOL "" FORCE)
FetchContent_Declare(oboe
    URL https://github.com/google/oboe/archive/refs/tags/1.11.0.tar.gz
    URL_HASH SHA256=0ccf2110640a2b4489f1c93a404f2978656b434d8c5dc9cb6258f9cc95c79b15)
FetchContent_MakeAvailable(oboe)

add_library(skift_exclusive SHARED bitperfect/exclusive_output.cpp)
target_compile_options(skift_exclusive PRIVATE -O2 -Wall -Wextra -fvisibility=hidden)
target_link_libraries(skift_exclusive PRIVATE oboe ${log-lib})
target_link_options(skift_exclusive PRIVATE
    "-Wl,-z,max-page-size=16384"
    "-Wl,--gc-sections"
    "-Wl,--version-script,${CMAKE_CURRENT_SOURCE_DIR}/bitperfect/exports.map")
set_property(TARGET skift_exclusive APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/bitperfect/exports.map")

# Direct USB Audio Class (UAC 1.0 & UAC 2.0) output via pinned libusb 1.0.27
#.
if(NOT FETCHCONTENT_SOURCE_DIR_LIBUSB)
    file(GLOB _cached_libusb_cores "${_skift_cxx_root}/*/*/*/_deps/libusb-src/libusb/core.c")
    if(_cached_libusb_cores)
        list(GET _cached_libusb_cores 0 _cached_libusb_core)
        get_filename_component(_cached_libusb_sub "${_cached_libusb_core}" DIRECTORY)
        get_filename_component(_cached_libusb_dir "${_cached_libusb_sub}" DIRECTORY)
        set(FETCHCONTENT_SOURCE_DIR_LIBUSB "${_cached_libusb_dir}" CACHE PATH "" FORCE)
    endif()
endif()
FetchContent_Declare(libusb
    URL https://github.com/libusb/libusb/releases/download/v1.0.27/libusb-1.0.27.tar.bz2
    URL_HASH SHA256=ffaa41d741a8a3bee244ac8e54a72ea05bf2879663c098c82fc5757853441575)
FetchContent_MakeAvailable(libusb)

add_library(skift_libusb STATIC
    ${libusb_SOURCE_DIR}/libusb/core.c
    ${libusb_SOURCE_DIR}/libusb/descriptor.c
    ${libusb_SOURCE_DIR}/libusb/hotplug.c
    ${libusb_SOURCE_DIR}/libusb/io.c
    ${libusb_SOURCE_DIR}/libusb/sync.c
    ${libusb_SOURCE_DIR}/libusb/strerror.c
    ${libusb_SOURCE_DIR}/libusb/os/linux_usbfs.c
    ${libusb_SOURCE_DIR}/libusb/os/events_posix.c
    ${libusb_SOURCE_DIR}/libusb/os/threads_posix.c
    ${libusb_SOURCE_DIR}/libusb/os/linux_netlink.c)
target_include_directories(skift_libusb
    PRIVATE ${libusb_SOURCE_DIR}/android ${libusb_SOURCE_DIR}/libusb/os
    PUBLIC ${libusb_SOURCE_DIR}/libusb)
target_compile_options(skift_libusb PRIVATE -O2 -fvisibility=hidden -pthread -w)
set_target_properties(skift_libusb PROPERTIES POSITION_INDEPENDENT_CODE ON)

add_library(skift_usb SHARED bitperfect/usb_transport.cpp)
target_compile_options(skift_usb PRIVATE -O2 -Wall -Wextra -fvisibility=hidden)
target_link_libraries(skift_usb PRIVATE skift_libusb ${log-lib})
target_link_options(skift_usb PRIVATE
    "-Wl,-z,max-page-size=16384"
    "-Wl,--gc-sections"
    "-Wl,--version-script,${CMAKE_CURRENT_SOURCE_DIR}/bitperfect/exports.map")
set_property(TARGET skift_usb APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/bitperfect/exports.map")

# Real-Time Native C++17 Spatial Audio & Audiophile DSP Engine
# (3D HRIR/BRIR 7.1.4/7.1/10.1/360RA renderer, Image-Source Shoebox Room +
#  8-line Jot FDN, Partitioned FFT FIR Convolver for Dirac .wav IRs,
#  Oppenheim-Schafer Cepstral Minimum-Phase Apodizing FIR + MQA sync detector,
#  3-Band LR4 Phase-Aligned BBE Sonic Maximizer, 64-bit Orfanidis THX PEQ).
add_library(skift_spatial_dsp SHARED
    spatial/spatial_dsp_core.cpp
    sound_lab/sound_lab_jni.cpp
    spatial/spatial_dsp_jni.cpp)
target_include_directories(skift_spatial_dsp PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/spatial)
target_compile_options(skift_spatial_dsp PRIVATE
    -O3 -fno-math-errno -Wall -Wextra -fvisibility=hidden)
target_link_libraries(skift_spatial_dsp PRIVATE sound_lab ${log-lib})
target_link_options(skift_spatial_dsp PRIVATE
    "-Wl,-z,max-page-size=16384"
    "-Wl,--gc-sections"
    "-Wl,--version-script,${CMAKE_CURRENT_SOURCE_DIR}/spatial/spatial_dsp_exports.map")
set_property(TARGET skift_spatial_dsp APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/spatial/spatial_dsp_exports.map")
