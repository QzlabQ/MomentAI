# CMake 最低版本
cmake_minimum_required(VERSION 3.4.1)

# 项目信息
project(MomentNative)

# 当前 cpp 目录
set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})

# 头文件搜索目录
include_directories(
    ${NATIVERENDER_ROOT_PATH}
    ${NATIVERENDER_ROOT_PATH}/include
)

# 查找 hilog 日志库
find_library(
    hilog-lib
    hilog_ndk.z
)

# 声明动态库 libmathcalc.so，源文件为 mathcalc.cpp
add_library(mathcalc SHARED mathcalc.cpp)

# 链接 NAPI、hilog 与 C++ 标准库
target_link_libraries(mathcalc PUBLIC ${hilog-lib} libace_napi.z.so libc++.a)

# 声明动态库 libmarkdown.so，源文件为 markdown.cpp
add_library(markdown SHARED markdown.cpp)

# 链接 NAPI、hilog 与 C++ 标准库
target_link_libraries(markdown PUBLIC ${hilog-lib} libace_napi.z.so libc++.a)

# 声明动态库 libsecurestore.so，源文件为 securestore.cpp（API Key 安全存储）
add_library(securestore SHARED securestore.cpp)

# 链接 NAPI、hilog 与 C++ 标准库
target_link_libraries(securestore PUBLIC ${hilog-lib} libace_napi.z.so libc++.a)

# 声明动态库 libsearch.so，源文件为 search.cpp（笔记搜索）
add_library(search SHARED search.cpp)

# 链接 NAPI、hilog 与 C++ 标准库
target_link_libraries(search PUBLIC ${hilog-lib} libace_napi.z.so libc++.a)
