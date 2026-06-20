/**
 * libmarkdown.so 对外暴露的 API 声明。
 * 由 src/main/cpp/markdown.cpp 通过 NAPI 实现。
 */

/**
 * 解析 Markdown 文本，返回 JSON 字符串。
 *
 * JSON 格式为块级元素数组，每个块包含 type 字段和类型相关字段：
 * - heading:  { t:"heading", l:1, i:[inline...] }
 * - paragraph:{ t:"paragraph", i:[inline...] }
 * - code:     { t:"code", c:"code content" }
 * - math:     { t:"math", c:"latex content" }
 * - ul:       { t:"ul", items:[[inline...], ...] }
 * - ol:       { t:"ol", items:[[inline...], ...] }
 * - quote:    { t:"quote", blocks:[block...] }
 * - table:    { t:"table", headers:[[inline...], ...], rows:[[[inline...], ...], ...] }
 * - hr:       { t:"hr" }
 *
 * inline 元素格式：
 * - text:     { t:"text", c:"content" }
 * - bold:     { t:"bold", c:"content" }
 * - italic:   { t:"italic", c:"content" }
 * - strike:   { t:"strike", c:"content" }
 * - code:     { t:"code", c:"content" }
 * - link:     { t:"link", c:"text", u:"url" }
 * - math:     { t:"math", c:"latex content" }
 *
 * @param text Markdown 格式的文本
 * @returns JSON 字符串
 */
export const parseMarkdown: (text: string) => string;
