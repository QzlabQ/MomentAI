#include "napi/native_api.h"
#include <string>
#include <vector>
#include <algorithm>

// 简单 JSON 字符串转义
static std::string jsonEscape(const std::string& s) {
    std::string result;
    for (size_t i = 0; i < s.size(); i++) {
        char c = s[i];
        switch (c) {
            case '"': result += "\\\""; break;
            case '\\': result += "\\\\"; break;
            case '\n': result += "\\n"; break;
            case '\r': result += "\\r"; break;
            case '\t': result += "\\t"; break;
            default:
                if ((unsigned char)c < 0x20) {
                    char buf[8];
                    snprintf(buf, sizeof(buf), "\\u%04x", c);
                    result += buf;
                } else {
                    result += c;
                }
                break;
        }
    }
    return result;
}

// 简单的 JSON 解析器，用于解析笔记数组
// 输入格式: [{"id":"...","title":"...","content":"..."},...]
struct NoteItem {
    std::string id;
    std::string title;
    std::string content;
};

// 跳过空白字符
static size_t skipWhitespace(const std::string& json, size_t pos) {
    while (pos < json.size()) {
        char c = json[pos];
        if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
            pos++;
        } else {
            break;
        }
    }
    return pos;
}

// 解析 JSON 字符串（含转义处理）
static std::string parseJsonString(const std::string& json, size_t& pos) {
    std::string result;
    pos++; // 跳过开头的 "
    while (pos < json.size() && json[pos] != '"') {
        if (json[pos] == '\\' && pos + 1 < json.size()) {
            pos++;
            char c = json[pos];
            switch (c) {
                case '"': result += '"'; break;
                case '\\': result += '\\'; break;
                case '/': result += '/'; break;
                case 'n': result += '\n'; break;
                case 'r': result += '\r'; break;
                case 't': result += '\t'; break;
                case 'u': {
                    // Unicode 转义，简单处理
                    if (pos + 4 < json.size()) {
                        std::string hex = json.substr(pos + 1, 4);
                        unsigned int code = 0;
                        for (int i = 0; i < 4; i++) {
                            code <<= 4;
                            char h = hex[i];
                            if (h >= '0' && h <= '9') code |= h - '0';
                            else if (h >= 'a' && h <= 'f') code |= h - 'a' + 10;
                            else if (h >= 'A' && h <= 'F') code |= h - 'A' + 10;
                        }
                        if (code < 0x80) {
                            result += (char)code;
                        } else if (code < 0x800) {
                            result += (char)(0xC0 | (code >> 6));
                            result += (char)(0x80 | (code & 0x3F));
                        } else {
                            result += (char)(0xE0 | (code >> 12));
                            result += (char)(0x80 | ((code >> 6) & 0x3F));
                            result += (char)(0x80 | (code & 0x3F));
                        }
                        pos += 4;
                    }
                    break;
                }
                default: result += c; break;
            }
        } else {
            result += json[pos];
        }
        pos++;
    }
    pos++; // 跳过结尾的 "
    return result;
}

// 解析笔记 JSON 数组
static std::vector<NoteItem> parseNotesJson(const std::string& json) {
    std::vector<NoteItem> notes;
    size_t pos = skipWhitespace(json, 0);

    if (pos >= json.size() || json[pos] != '[') return notes;
    pos++;

    while (pos < json.size()) {
        pos = skipWhitespace(json, pos);
        if (pos >= json.size() || json[pos] == ']') break;
        if (json[pos] == ',') { pos++; continue; }
        if (json[pos] != '{') break;
        pos++;

        NoteItem note;
        bool hasId = false, hasTitle = false, hasContent = false;

        while (pos < json.size()) {
            pos = skipWhitespace(json, pos);
            if (pos >= json.size() || json[pos] == '}') { pos++; break; }
            if (json[pos] == ',') { pos++; continue; }

            // 解析 key
            pos = skipWhitespace(json, pos);
            if (pos >= json.size() || json[pos] != '"') break;
            std::string key = parseJsonString(json, pos);

            pos = skipWhitespace(json, pos);
            if (pos >= json.size() || json[pos] != ':') break;
            pos++;

            pos = skipWhitespace(json, pos);
            if (pos >= json.size()) break;

            // 解析 value
            if (json[pos] == '"') {
                std::string value = parseJsonString(json, pos);
                if (key == "id") { note.id = value; hasId = true; }
                else if (key == "title") { note.title = value; hasTitle = true; }
                else if (key == "content") { note.content = value; hasContent = true; }
            } else {
                // 跳过非字符串值
                while (pos < json.size() && json[pos] != ',' && json[pos] != '}') {
                    pos++;
                }
            }
        }

        if (hasId) {
            notes.push_back(note);
        }
    }

    return notes;
}

// 转为小写（支持 UTF-8，仅处理 ASCII 部分）
static std::string toLowerAscii(const std::string& s) {
    std::string result = s;
    for (size_t i = 0; i < result.size(); i++) {
        if (result[i] >= 'A' && result[i] <= 'Z') {
            result[i] = result[i] + ('a' - 'A');
        }
    }
    return result;
}

// 子串搜索（大小写不敏感）
static bool containsIgnoreCase(const std::string& haystack, const std::string& needle) {
    if (needle.empty()) return true;
    std::string hayLower = toLowerAscii(haystack);
    std::string needleLower = toLowerAscii(needle);
    return hayLower.find(needleLower) != std::string::npos;
}

// 搜索笔记，返回匹配的笔记 ID 数组 JSON
static napi_value SearchNotes(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value args[2];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    // 参数 1: 笔记 JSON 数组字符串
    size_t strLen = 0;
    napi_get_value_string_utf8(env, args[0], nullptr, 0, &strLen);
    std::string notesJson(strLen, '\0');
    napi_get_value_string_utf8(env, args[0], &notesJson[0], strLen + 1, &strLen);

    // 参数 2: 搜索关键词
    napi_get_value_string_utf8(env, args[1], nullptr, 0, &strLen);
    std::string keyword(strLen, '\0');
    napi_get_value_string_utf8(env, args[1], &keyword[0], strLen + 1, &strLen);

    // 解析笔记
    std::vector<NoteItem> notes = parseNotesJson(notesJson);

    // 搜索匹配
    std::vector<std::string> matchedIds;
    for (size_t i = 0; i < notes.size(); i++) {
        bool titleMatch = containsIgnoreCase(notes[i].title, keyword);
        bool contentMatch = containsIgnoreCase(notes[i].content, keyword);
        if (titleMatch || contentMatch) {
            matchedIds.push_back(notes[i].id);
        }
    }

    // 构建 JSON 结果: ["id1","id2",...]
    std::string resultJson = "[";
    for (size_t i = 0; i < matchedIds.size(); i++) {
        if (i > 0) resultJson += ",";
        resultJson += "\"" + jsonEscape(matchedIds[i]) + "\"";
    }
    resultJson += "]";

    napi_value result;
    napi_create_string_utf8(env, resultJson.c_str(), resultJson.length(), &result);
    return result;
}

// 搜索笔记并返回完整匹配结果（含标题和内容片段）
// 返回格式: [{"id":"...","title":"...","snippet":"..."}]
static napi_value SearchNotesWithSnippet(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value args[2];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    // 参数 1: 笔记 JSON 数组字符串
    size_t strLen = 0;
    napi_get_value_string_utf8(env, args[0], nullptr, 0, &strLen);
    std::string notesJson(strLen, '\0');
    napi_get_value_string_utf8(env, args[0], &notesJson[0], strLen + 1, &strLen);

    // 参数 2: 搜索关键词
    napi_get_value_string_utf8(env, args[1], nullptr, 0, &strLen);
    std::string keyword(strLen, '\0');
    napi_get_value_string_utf8(env, args[1], &keyword[0], strLen + 1, &strLen);

    // 解析笔记
    std::vector<NoteItem> notes = parseNotesJson(notesJson);

    // 搜索匹配
    std::string resultJson = "[";
    bool first = true;
    for (size_t i = 0; i < notes.size(); i++) {
        bool titleMatch = containsIgnoreCase(notes[i].title, keyword);
        bool contentMatch = containsIgnoreCase(notes[i].content, keyword);

        if (titleMatch || contentMatch) {
            if (!first) resultJson += ",";
            first = false;

            // 生成内容片段（关键词前后各 50 字符）
            std::string snippet;
            if (contentMatch) {
                std::string contentLower = toLowerAscii(notes[i].content);
                std::string keywordLower = toLowerAscii(keyword);
                size_t found = contentLower.find(keywordLower);
                if (found != std::string::npos) {
                    size_t start = (found >= 50) ? found - 50 : 0;
                    size_t end = found + keyword.size() + 50;
                    if (end > notes[i].content.size()) end = notes[i].content.size();
                    snippet = notes[i].content.substr(start, end - start);
                    // 替换换行为空格
                    for (size_t j = 0; j < snippet.size(); j++) {
                        if (snippet[j] == '\n' || snippet[j] == '\r') snippet[j] = ' ';
                    }
                }
            } else if (titleMatch) {
                snippet = notes[i].title;
            }

            resultJson += "{\"id\":\"" + jsonEscape(notes[i].id) + "\"";
            resultJson += ",\"title\":\"" + jsonEscape(notes[i].title) + "\"";
            resultJson += ",\"snippet\":\"" + jsonEscape(snippet) + "\"}";
        }
    }
    resultJson += "]";

    napi_value result;
    napi_create_string_utf8(env, resultJson.c_str(), resultJson.length(), &result);
    return result;
}

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        { "searchNotes", nullptr, SearchNotes, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "searchNotesWithSnippet", nullptr, SearchNotesWithSnippet, nullptr, nullptr, nullptr, napi_default, nullptr },
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module searchModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "search",
    .nm_priv = ((void *)0),
    .reserved = { 0 },
};

extern "C" __attribute__((constructor)) void RegisterSearchModule(void) {
    napi_module_register(&searchModule);
}
