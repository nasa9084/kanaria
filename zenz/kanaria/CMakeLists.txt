# The C interface with llama.cpp inside (zenz/build.sh gives LLAMA_DIR, the llama.cpp source)
cmake_minimum_required(VERSION 3.20)
project(KanariaZenz C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_C_VISIBILITY_PRESET hidden)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)
# A global without a value (ggml_table_f32_f16) becomes a common symbol on Apple, which the linker cannot hide
add_compile_options($<$<COMPILE_LANGUAGE:C>:-fno-common>)

# Only the CPU (with Accelerate on Apple). No Metal: the keyboard does not use the GPU, and Metal's Objective-C classes
# would clash with those in azooKey's llama.cpp (class names cannot be hidden)
set(BUILD_SHARED_LIBS OFF)
set(GGML_METAL OFF)
set(GGML_OPENMP OFF)
option(GGML_NATIVE "" OFF)
add_subdirectory("${LLAMA_DIR}" llama EXCLUDE_FROM_ALL)

add_library(kanaria_zenz STATIC kanaria_zenz.cc)
target_include_directories(kanaria_zenz PUBLIC headers)
target_link_libraries(kanaria_zenz PRIVATE llama)

# Run on the build machine with the real model
add_executable(kanaria_zenz_smoke kanaria_zenz_smoke.cc)
target_link_libraries(kanaria_zenz_smoke PRIVATE kanaria_zenz)
