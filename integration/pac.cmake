# The program that runs proxy scripts for liboosockets.so (pac.cpp), next to it,
# with its JavaScript engine, QuickJS-ng (quickjs/, unchanged).  Windows and
# macOS run the scripts themselves.
if (NOT WIN32 AND NOT APPLE AND EXISTS ${CMAKE_SOURCE_DIR}/${build_extensions_sockets_dir}/quickjs/quickjs.c)
   set (oosockets_pac_engine
            ${build_extensions_sockets_dir}/quickjs/quickjs.c
            ${build_extensions_sockets_dir}/quickjs/libregexp.c
            ${build_extensions_sockets_dir}/quickjs/libunicode.c
            ${build_extensions_sockets_dir}/quickjs/dtoa.c)
   add_executable(oosockets-pac ${build_extensions_sockets_dir}/pac.cpp ${oosockets_pac_engine})
   target_include_directories(oosockets-pac SYSTEM PRIVATE ${build_extensions_sockets_dir}/quickjs)
   target_compile_definitions(oosockets-pac PRIVATE _GNU_SOURCE __EXTENSIONS__)
   # next to the library in the build tree too, where the library looks for it
   set_target_properties(oosockets-pac PROPERTIES C_STANDARD 11
                         RUNTIME_OUTPUT_DIRECTORY ${CMAKE_LIBRARY_OUTPUT_DIRECTORY})
   foreach (config_type ${CMAKE_CONFIGURATION_TYPES})
      string(TOUPPER ${config_type} config_type)
      set_target_properties(oosockets-pac PROPERTIES
                            RUNTIME_OUTPUT_DIRECTORY_${config_type} ${CMAKE_LIBRARY_OUTPUT_DIRECTORY})
   endforeach ()
   set_source_files_properties(${oosockets_pac_engine} PROPERTIES COMPILE_OPTIONS "-w")
   if (CMAKE_SYSTEM_NAME STREQUAL "SunOS")
      # names of the engine's that the system's headers have too
      target_compile_options(oosockets-pac PRIVATE "$<$<COMPILE_LANGUAGE:C>:SHELL:-include ${CMAKE_SOURCE_DIR}/${build_extensions_sockets_dir}/pac_solaris.h>")
      target_link_libraries(oosockets-pac PRIVATE socket nsl)
   endif ()
   target_link_libraries(oosockets-pac PRIVATE m ${CMAKE_THREAD_LIBS_INIT})
   install(TARGETS oosockets-pac RUNTIME COMPONENT Core DESTINATION ${INSTALL_LIB_DIR})
endif ()
