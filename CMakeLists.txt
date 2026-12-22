cmake_minimum_required(VERSION 3.16)
project(oosockets VERSION 0.1.0 LANGUAGES C CXX)

# Builds the native library of oosockets.cls against an installed ooRexx:
#   cmake -S . -B build -DOOREXX_HOME=/path/to/oorexx
# OOREXX_HOME holds include/oorexxapi.h and lib/ (the portable builds of
# ooRexx, and the .deb, which installs under /usr/local).

set(OOREXX_HOME "/usr/local" CACHE PATH "Where ooRexx is installed (has include/ and lib/)")

set(CMAKE_CXX_STANDARD 11)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_path(OOREXX_INCLUDE_DIR oorexxapi.h
          PATHS "${OOREXX_HOME}/include" NO_DEFAULT_PATH)
find_library(OOREXX_REXX_LIB NAMES rexx
             PATHS "${OOREXX_HOME}/lib" NO_DEFAULT_PATH)
find_library(OOREXX_REXXAPI_LIB NAMES rexxapi
             PATHS "${OOREXX_HOME}/lib" NO_DEFAULT_PATH)
# OpenBSD: no librexx.so, but librexx.so.4 (and librexx.so.3, a link to the
# librexx.so that is not there); find_library wants librexx.so.4.0.
foreach(lib rexx rexxapi)
  string(TOUPPER "OOREXX_${lib}_LIB" var)
  if(NOT ${var})
    file(GLOB found "${OOREXX_HOME}/lib/lib${lib}.so*")
    foreach(f ${found})
      if(EXISTS "${f}")
        set(${var} "${f}" CACHE FILEPATH "ooRexx's ${lib}" FORCE)
      endif()
    endforeach()
  endif()
endforeach()
if(NOT OOREXX_INCLUDE_DIR OR NOT OOREXX_REXX_LIB OR NOT OOREXX_REXXAPI_LIB)
  message(FATAL_ERROR "ooRexx not found under OOREXX_HOME=${OOREXX_HOME} "
                      "(include/oorexxapi.h, lib/rexx, lib/rexxapi)")
endif()

add_library(oosockets SHARED src/oosockets.cpp)
target_compile_definitions(oosockets PRIVATE OOSOCKETS_VERSION="${PROJECT_VERSION}")
# The tests' switches (OOSOCKETS_TEST_*, oosockets.cpp's testMs): only in
# this repository's builds, the test bench; ooRexx's tree builds without them
# (-DOOSOCKETS_TEST_SWITCHES=OFF builds as it does).
option(OOSOCKETS_TEST_SWITCHES "Read the tests' OOSOCKETS_TEST_* switches" ON)
if(OOSOCKETS_TEST_SWITCHES)
  target_compile_definitions(oosockets PRIVATE OOSOCKETS_TEST_SWITCHES)
endif()
target_include_directories(oosockets SYSTEM PRIVATE "${OOREXX_INCLUDE_DIR}")
target_link_libraries(oosockets PRIVATE "${OOREXX_REXX_LIB}" "${OOREXX_REXXAPI_LIB}")

# OpenSSL is neither linked nor needed to build: the library has its own
# declarations of what it calls (src/ossl_decl.h, checked against OpenSSL's
# headers by scripts/check-ossl-decl.sh), and loads OpenSSL the first time
# it is needed (src/ossl.h), from OOSOCKETS_OPENSSL's directory if it is
# set, else the system's (Linux), the OpenSSL of Homebrew or MacPorts
# (macOS: the package manager keeps it current; Rony, 29/10/2026: ooSockets
# ships none), or the DLLs next to oosockets.dll (Windows, where only DTLS
# and OOSOCKETS_TLS=openssl use it: the rest is Schannel's). Without it the
# plain sockets work and TLS says what to do. Any OpenSSL from 3.0 on is
# taken, the newest found (Rony, 6/12/2026).
target_link_libraries(oosockets PRIVATE ${CMAKE_DL_LIBS})

# A lookup that may ask the network is made in a thread of its own, so that
# it can be limited and halted (P21, "Lookups" in oosockets.cpp).
set(THREADS_PREFER_PTHREAD_FLAG ON)
find_package(Threads REQUIRED)
target_link_libraries(oosockets PRIVATE Threads::Threads)

# No rpath to the build machine's ooRexx (CMake's default build rpath; on
# Linux it also ended in an empty entry, the current directory). Linux: none
# (the library needs nothing of ooRexx's at load time). macOS: as ooRexx's
# own extensions (librxsock: the directories next to the rexx that runs),
# and the library's own directory, for a host that is not rexx when the
# library is in ooRexx's lib/.
if(APPLE)
  set_target_properties(oosockets PROPERTIES
    BUILD_WITH_INSTALL_RPATH TRUE
    INSTALL_RPATH "@executable_path/../lib;@executable_path/../Libraries;@loader_path")
elseif(NOT WIN32)
  set_target_properties(oosockets PROPERTIES SKIP_BUILD_RPATH TRUE)
endif()

if(APPLE)
  # macOS decides trust (SecTrustEvaluateWithError)
  target_link_libraries(oosockets PRIVATE "-framework Security" "-framework CoreFoundation")
endif()

if(WIN32)
  # Schannel does the TLS (secur32), Windows decides trust and reads the
  # certificate files (crypt32, ncrypt, bcrypt)
  target_link_libraries(oosockets PRIVATE ws2_32 iphlpapi crypt32 secur32 ncrypt bcrypt)
  target_compile_definitions(oosockets PRIVATE _CRT_SECURE_NO_WARNINGS NOMINMAX)
endif()

if(MSVC)
  target_compile_options(oosockets PRIVATE /W4)
else()
  target_compile_options(oosockets PRIVATE -Wall -Wextra)
endif()

# The program that runs proxy scripts, with its JavaScript engine (src/pac.cpp),
# next to the library: Windows and macOS run them themselves. The engine is not
# in this repository yet: scripts/get-quickjs.sh brings it; without it a script
# counts as no proxy.
if(NOT WIN32 AND NOT APPLE AND EXISTS "${CMAKE_SOURCE_DIR}/quickjs/quickjs.c")
  add_executable(oosockets-pac src/pac.cpp quickjs/quickjs.c quickjs/libregexp.c
                 quickjs/libunicode.c quickjs/dtoa.c)
  target_include_directories(oosockets-pac SYSTEM PRIVATE quickjs)
  target_compile_definitions(oosockets-pac PRIVATE _GNU_SOURCE __EXTENSIONS__)
  if(OOSOCKETS_TEST_SWITCHES)
    target_compile_definitions(oosockets-pac PRIVATE OOSOCKETS_TEST_SWITCHES)
  endif()
  set_target_properties(oosockets-pac PROPERTIES C_STANDARD 11
    RUNTIME_OUTPUT_DIRECTORY "$<TARGET_FILE_DIR:oosockets>")
  set_source_files_properties(quickjs/quickjs.c quickjs/libregexp.c quickjs/libunicode.c
    quickjs/dtoa.c PROPERTIES COMPILE_OPTIONS "-w")
  if(CMAKE_SYSTEM_NAME STREQUAL "SunOS")
    # names that the system's headers have too
    target_compile_options(oosockets-pac PRIVATE "$<$<COMPILE_LANGUAGE:C>:SHELL:-include ${CMAKE_SOURCE_DIR}/src/pac_solaris.h>")
    target_link_libraries(oosockets-pac PRIVATE socket nsl)
  endif()
  target_link_libraries(oosockets-pac PRIVATE m Threads::Threads)
  install(TARGETS oosockets-pac RUNTIME DESTINATION lib)
endif()

# oosockets.cls next to the library, so that one directory is all a program
# needs (on REXX_PATH, and on the library path).
add_custom_target(oosockets_cls ALL
  COMMAND ${CMAKE_COMMAND} -E copy_if_different
          "${CMAKE_SOURCE_DIR}/src/oosockets.cls" "$<TARGET_FILE_DIR:oosockets>/oosockets.cls"
  DEPENDS oosockets "${CMAKE_SOURCE_DIR}/src/oosockets.cls"
  COMMENT "oosockets.cls next to the library")

install(TARGETS oosockets LIBRARY DESTINATION lib RUNTIME DESTINATION bin)
install(FILES src/oosockets.cls DESTINATION bin)
