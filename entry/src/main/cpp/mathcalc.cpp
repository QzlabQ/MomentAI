/*
 * Copyright (c) 2026 Moment
 *
 * Native C++ 数学计算模块：通过 NAPI 向 ArkTS 暴露 sqrt / cos 计算能力。
 * 参考官方文档：https://developer.huawei.com/consumer/en/codelabsPortal/carddetails/tutorials_NEXT-NativeTemplateDemo
 */

#include <cmath>
#include <hilog/log.h>

#include "napi/native_api.h"

#undef LOG_TAG
#define LOG_TAG "MathCalcNapi"

/**
 * 计算平方根：sqrt(value)
 * 入参：number
 * 返回：number；负数返回 NaN（与 JS Math.sqrt 行为一致）
 */
static napi_value MathSqrt(napi_env env, napi_callback_info info)
{
    if (env == nullptr || info == nullptr) {
        OH_LOG_ERROR(LOG_APP, "MathSqrt: env or info is null");
        return nullptr;
    }

    size_t argc = 1;
    napi_value args[1] = {nullptr};
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "MathSqrt: napi_get_cb_info failed");
        return nullptr;
    }

    double value = 0.0;
    if (napi_get_value_double(env, args[0], &value) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "MathSqrt: napi_get_value_double failed");
        return nullptr;
    }

    // 负数返回 NaN，对齐 JS Math.sqrt 行为
    double result = (value < 0.0) ? std::nan("") : std::sqrt(value);

    napi_value napiResult = nullptr;
    if (napi_create_double(env, result, &napiResult) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "MathSqrt: napi_create_double failed");
        return nullptr;
    }
    return napiResult;
}

/**
 * 计算余弦值：cos(value)，单位弧度
 * 入参：number
 * 返回：number
 */
static napi_value MathCos(napi_env env, napi_callback_info info)
{
    if (env == nullptr || info == nullptr) {
        OH_LOG_ERROR(LOG_APP, "MathCos: env or info is null");
        return nullptr;
    }

    size_t argc = 1;
    napi_value args[1] = {nullptr};
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "MathCos: napi_get_cb_info failed");
        return nullptr;
    }

    double value = 0.0;
    if (napi_get_value_double(env, args[0], &value) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "MathCos: napi_get_value_double failed");
        return nullptr;
    }

    double result = std::cos(value);

    napi_value napiResult = nullptr;
    if (napi_create_double(env, result, &napiResult) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "MathCos: napi_create_double failed");
        return nullptr;
    }
    return napiResult;
}

/**
 * 模块初始化：将 C++ 函数注册为 ArkTS 可调用的方法。
 */
static napi_value Init(napi_env env, napi_value exports)
{
    if (env == nullptr || exports == nullptr) {
        OH_LOG_ERROR(LOG_APP, "Init: env or exports is null");
        return exports;
    }

    napi_property_descriptor desc[] = {
        {"sqrt", nullptr, MathSqrt, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"cos", nullptr, MathCos, nullptr, nullptr, nullptr, napi_default, nullptr},
    };

    if (napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "Init: napi_define_properties failed");
        return nullptr;
    }
    return exports;
}

/**
 * 模块描述：nm_modname 必须与 .so 名称（libmathcalc.so）去掉前缀和后缀一致。
 * 该函数由系统在加载 .so 时自动调用。
 */
static napi_module mathCalcModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "mathcalc",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterMathCalcModule(void)
{
    napi_module_register(&mathCalcModule);
}
