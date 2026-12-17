# Unlimited-SVG CLI: build llama.cpp's llama-mtmd-cli as a self-contained,
# statically linked executable from the pinned llama.cpp submodule.
#
# The submodule is added with LLAMA_STANDALONE=OFF semantics, so the tool
# targets (including llama-mtmd-cli) are not registered by the submodule
# itself. This wrapper enables exactly the components mtmd needs and defines
# the llama-mtmd-cli target with the same sources and link libraries that
# llama.cpp's tools/mtmd/CMakeLists.txt uses when LLAMA_BUILD_TOOLS=ON.
cmake_minimum_required(VERSION 3.16)
set(CMAKE_OSX_DEPLOYMENT_TARGET "13.0" CACHE STRING "Minimum supported macOS")
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
project(unlimited-svg-cli LANGUAGES C CXX)

set(BUILD_SHARED_LIBS OFF CACHE BOOL "Link ggml/llama/mtmd statically" FORCE)
set(LLAMA_BUILD_COMMON ON CACHE BOOL "" FORCE)
set(LLAMA_BUILD_MTMD ON CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TOOLS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_SERVER OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_APP OFF CACHE BOOL "" FORCE)
set(LLAMA_BUILD_UI OFF CACHE BOOL "" FORCE)
set(GGML_METAL_EMBED_LIBRARY ON CACHE BOOL "" FORCE)
# No HTTPS download client in the bundled CLI: model files are always local.
set(LLAMA_OPENSSL OFF CACHE BOOL "" FORCE)

add_subdirectory(llama.cpp)

find_package(Threads REQUIRED)

add_executable(llama-mtmd-cli llama.cpp/tools/mtmd/mtmd-cli.cpp)
set_target_properties(llama-mtmd-cli PROPERTIES OUTPUT_NAME llama-mtmd-cli)
target_link_libraries(llama-mtmd-cli PRIVATE llama-common mtmd Threads::Threads)
target_compile_features(llama-mtmd-cli PRIVATE cxx_std_17)

# Place the executable where the template build runner copies it from.
set_target_properties(llama-mtmd-cli PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}")

enable_testing()
add_test(NAME llama-mtmd-cli-version COMMAND llama-mtmd-cli --version)
