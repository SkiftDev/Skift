# ANDROID_SERIAL may be set in the environment when multiple devices are present.
string(RANDOM LENGTH 24 ALPHABET "0123456789abcdef" suffix)
set(remote "/data/local/tmp/skift_sound_lab_${suffix}")
execute_process(COMMAND "${ADB}" push "${BINARY}" "${remote}" COMMAND_ERROR_IS_FATAL ANY)
execute_process(COMMAND "${ADB}" shell "chmod 700 ${remote} && ${remote}"
    OUTPUT_VARIABLE output ECHO_OUTPUT_VARIABLE RESULT_VARIABLE result)
execute_process(COMMAND "${ADB}" shell rm -f "${remote}" COMMAND_ERROR_IS_FATAL ANY)
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/results.txt" "${output}")
if(NOT result EQUAL 0 OR NOT output MATCHES "PASS all suites")
    message(FATAL_ERROR "Sound Lab verification failed with status ${result}")
endif()
