cmake_minimum_required(VERSION 3.22.1)
project(skift_sound_lab LANGUAGES CXX)
option(SOUND_LAB_TESTS "Build standalone DSP verification" ${PROJECT_IS_TOP_LEVEL})

add_library(sound_lab STATIC engine.cpp filter_design.cpp graphic_eq.cpp
    response.cpp tone.cpp limiter.cpp effects.cpp pcm.cpp)
target_compile_features(sound_lab PUBLIC cxx_std_17)
target_include_directories(sound_lab PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
set_target_properties(sound_lab PROPERTIES POSITION_INDEPENDENT_CODE ON)
if(MSVC)
    target_compile_options(sound_lab PRIVATE /O2 /fp:precise /W4)
else()
    target_compile_options(sound_lab PRIVATE -O3 -fno-fast-math -fno-math-errno
        -Wall -Wextra -Wpedantic -fvisibility=hidden)
endif()
if(SOUND_LAB_TESTS)
    enable_testing()
    add_subdirectory(tests)
endif()
