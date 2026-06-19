/**
 * libmathcalc.so 对外暴露的 API 声明。
 * 由 src/main/cpp/mathcalc.cpp 通过 NAPI 实现。
 */

/**
 * 计算平方根。负数返回 NaN（对齐 JS Math.sqrt 行为）。
 * @param value 输入数值
 * @returns 平方根
 */
export const sqrt: (value: number) => number;

/**
 * 计算余弦值，入参单位为弧度。
 * @param value 输入数值（弧度）
 * @returns 余弦值
 */
export const cos: (value: number) => number;
