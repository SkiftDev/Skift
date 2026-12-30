find_package(Threads REQUIRED)
add_executable(sound_lab_tests test_main.cpp response_test.cpp stability_test.cpp
    modulation_test.cpp allocation_audit.cpp control_test.cpp playback_test.cpp)
target_link_libraries(sound_lab_tests PRIVATE sound_lab Threads::Threads)
if(NOT MSVC)
    target_compile_options(sound_lab_tests PRIVATE -O3 -fno-fast-math -Wall -Wextra -Wpedantic)
endif()
if(ANDROID OR CMAKE_SYSTEM_NAME STREQUAL "Linux")
    target_compile_definitions(sound_lab_tests PRIVATE WRAP_MALLOC)
    target_link_options(sound_lab_tests PRIVATE
        -Wl,--wrap=malloc -Wl,--wrap=calloc -Wl,--wrap=realloc -Wl,--wrap=posix_memalign)
endif()
add_test(NAME sound_lab_verification COMMAND sound_lab_tests)

if(ANDROID)
    find_program(SOUND_LAB_ADB adb HINTS "$ENV{ANDROID_HOME}/platform-tools" REQUIRED)
    add_custom_target(check_device
        COMMAND ${CMAKE_COMMAND} -DADB=${SOUND_LAB_ADB} -DBINARY=$<TARGET_FILE:sound_lab_tests>
                -P ${CMAKE_CURRENT_SOURCE_DIR}/run_android.cmake
        DEPENDS sound_lab_tests USES_TERMINAL VERBATIM)
endif()
