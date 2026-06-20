/*
 * Copyright (c) 2026 Moment
 *
 * Native C++ Markdown 解析引擎。
 * 通过 NAPI 向 ArkTS 暴露 parseMarkdown(text) 方法，返回 JSON 字符串。
 *
 * 支持的 Markdown 语法（不含图片）：
 *   - 标题：# ~ ######
 *   - 粗体：**text** 或 __text__
 *   - 斜体：*text* 或 _text_
 *   - 删除线：~~text~~
 *   - 行内代码：`code`
 *   - 链接：[text](url)
 *   - 代码块：```code```
 *   - 无序列表：- item 或 * item
 *   - 有序列表：1. item
 *   - 引用：> quote
 *   - 分割线：--- 或 ***
 *
 * JSON 输出格式：
 * [
 *   {"t":"heading","l":1,"i":[{"t":"text","c":"Hello"}]},
 *   {"t":"paragraph","i":[{"t":"text","c":"plain "},{"t":"bold","c":"bold"}]},
 *   {"t":"code","c":"code content"},
 *   {"t":"ul","items":[[{"t":"text","c":"item1"}],[{"t":"text","c":"item2"}]]},
 *   {"t":"ol","items":[[{"t":"text","c":"first"}]]},
 *   {"t":"quote","blocks":[{"t":"paragraph","i":[...]}]},
 *   {"t":"hr"}
 * ]
 */

#include <string>
#include <vector>
#include <sstream>
#include <hilog/log.h>

#include "napi/native_api.h"

#undef LOG_TAG
#define LOG_TAG "MarkdownNapi"

// ==================== JSON 辅助 ====================

/** 转义 JSON 字符串中的特殊字符 */
static std::string jsonEscape(const std::string& s)
{
    std::string result;
    result.reserve(s.size() + 8);
    for (size_t i = 0; i < s.size(); i++) {
        unsigned char c = static_cast<unsigned char>(s[i]);
        switch (c) {
            case '"':  result += "\\\""; break;
            case '\\': result += "\\\\"; break;
            case '\n': result += "\\n"; break;
            case '\r': result += "\\r"; break;
            case '\t': result += "\\t"; break;
            case '\b': result += "\\b"; break;
            case '\f': result += "\\f"; break;
            default:
                if (c < 0x20) {
                    // 控制字符用 \uXXXX 表示
                    char buf[8];
                    snprintf(buf, sizeof(buf), "\\u%04x", c);
                    result += buf;
                } else {
                    result += static_cast<char>(c);
                }
                break;
        }
    }
    return result;
}

// ==================== 数据结构 ====================

/** 行内元素类型 */
struct InlineNode {
    std::string type;     // "text", "bold", "italic", "strike", "code", "link", "math"
    std::string content;  // 文本内容
    std::string url;      // 链接 URL（仅 link 类型使用）
};

/** 块级元素类型 */
struct Block {
    std::string type;     // "heading", "paragraph", "code", "math", "ul", "ol", "quote", "hr"
    int level = 0;        // 标题层级 1-6
    std::string content;  // 代码块的原始内容
    std::vector<InlineNode> inlines;              // 标题/段落的行内元素
    std::vector<std::vector<InlineNode>> items;   // 列表项的行内元素数组
    std::vector<Block> children;                  // 引用块的子块
    std::vector<std::vector<InlineNode>> tableHeaders;
    std::vector<std::vector<std::vector<InlineNode>>> tableRows;
};

// ==================== 行内解析 ====================

/**
 * 查找匹配的闭合定界符。
 * @param text 源文本
 * @param start 开始搜索位置
 * @param delim 定界符字符串（如 "**", "*", "~~" 等）
 * @return 闭合定界符的起始位置，未找到返回 std::string::npos
 */
static size_t findCloseDelim(const std::string& text, size_t start, const std::string& delim)
{
    size_t pos = start;
    while (pos < text.size()) {
        pos = text.find(delim, pos);
        if (pos == std::string::npos) {
            return std::string::npos;
        }
        size_t slashCount = 0;
        size_t p = pos;
        while (p > 0 && text[p - 1] == '\\') {
            slashCount++;
            p--;
        }
        if (slashCount % 2 == 0) {
            return pos;
        }
        pos += delim.size();
    }
    return std::string::npos;
}

static size_t findUnescapedChar(const std::string& text, char target, size_t start)
{
    for (size_t i = start; i < text.size(); i++) {
        if (text[i] != target) {
            continue;
        }
        size_t slashCount = 0;
        size_t p = i;
        while (p > 0 && text[p - 1] == '\\') {
            slashCount++;
            p--;
        }
        if (slashCount % 2 == 0) {
            return i;
        }
    }
    return std::string::npos;
}

static bool isEscapableMarkdownChar(char ch)
{
    return std::string("\\`*_{}[]()#+-.!|~$").find(ch) != std::string::npos;
}

/**
 * 解析行内 Markdown 格式。
 * 采用扫描法：逐字符检查是否命中定界符，命中后查找闭合定界符。
 */
static std::vector<InlineNode> parseInlines(const std::string& text)
{
    std::vector<InlineNode> result;
    std::string currentText;
    size_t i = 0;
    size_t len = text.size();

    auto flushText = [&]() {
        if (!currentText.empty()) {
            result.push_back({"text", currentText, ""});
            currentText.clear();
        }
    };

    while (i < len) {
        // 1. 行内代码 `code`
        if (text[i] == '`') {
            size_t end = findUnescapedChar(text, '`', i + 1);
            if (end != std::string::npos) {
                flushText();
                result.push_back({"code", text.substr(i + 1, end - i - 1), ""});
                i = end + 1;
                continue;
            }
        }

        // 2. 粗体 **text** 或 __text__
        if (i + 1 < len && text[i] == '\\' && text[i + 1] == '(') {
            size_t end = text.find("\\)", i + 2);
            if (end != std::string::npos && end > i + 2) {
                flushText();
                result.push_back({"math", text.substr(i + 2, end - i - 2), ""});
                i = end + 2;
                continue;
            }
        }

        if (text[i] == '$' && !(i + 1 < len && text[i + 1] == '$')) {
            size_t end = findUnescapedChar(text, '$', i + 1);
            if (end != std::string::npos && end > i + 1 && !(end + 1 < len && text[end + 1] == '$')) {
                flushText();
                result.push_back({"math", text.substr(i + 1, end - i - 1), ""});
                i = end + 1;
                continue;
            }
        }

        if (i + 1 < len && (text[i] == '*' || text[i] == '_') && text[i + 1] == text[i]) {
            char ch = text[i];
            std::string delim(2, ch);
            size_t end = findCloseDelim(text, i + 2, delim);
            if (end != std::string::npos && end > i + 2) {
                flushText();
                std::string inner = text.substr(i + 2, end - i - 2);
                // 递归解析内部内容（支持粗体内嵌套斜体等）
                auto innerNodes = parseInlines(inner);
                // 将内部文本节点标记为粗体
                for (auto& node : innerNodes) {
                    if (node.type == "text") {
                        result.push_back({"bold", node.content, ""});
                    } else {
                        // 保留嵌套格式，但内容标记为粗体
                        result.push_back({"bold", node.content, ""});
                    }
                }
                i = end + 2;
                continue;
            }
        }

        // 3. 斜体 *text* 或 _text_
        if (i < len && (text[i] == '*' || text[i] == '_')) {
            char ch = text[i];
            std::string delim(1, ch);
            size_t end = findCloseDelim(text, i + 1, delim);
            if (end != std::string::npos && end > i + 1) {
                // 确保不是 ** 的情况（已在上面处理）
                flushText();
                std::string inner = text.substr(i + 1, end - i - 1);
                auto innerNodes = parseInlines(inner);
                for (auto& node : innerNodes) {
                    if (node.type == "text") {
                        result.push_back({"italic", node.content, ""});
                    } else {
                        result.push_back({"italic", node.content, ""});
                    }
                }
                i = end + 1;
                continue;
            }
        }

        // 4. 删除线 ~~text~~
        if (i + 1 < len && text[i] == '~' && text[i + 1] == '~') {
            size_t end = findCloseDelim(text, i + 2, "~~");
            if (end != std::string::npos && end > i + 2) {
                flushText();
                std::string inner = text.substr(i + 2, end - i - 2);
                auto innerNodes = parseInlines(inner);
                for (auto& node : innerNodes) {
                    result.push_back({"strike", node.content, ""});
                }
                i = end + 2;
                continue;
            }
        }

        // 5. 链接 [text](url)
        if (text[i] == '[') {
            size_t textEnd = findUnescapedChar(text, ']', i + 1);
            if (textEnd != std::string::npos && textEnd + 1 < len && text[textEnd + 1] == '(') {
                size_t urlEnd = findUnescapedChar(text, ')', textEnd + 2);
                if (urlEnd != std::string::npos) {
                    flushText();
                    std::string linkText = text.substr(i + 1, textEnd - i - 1);
                    std::string linkUrl = text.substr(textEnd + 2, urlEnd - textEnd - 2);
                    result.push_back({"link", linkText, linkUrl});
                    i = urlEnd + 1;
                    continue;
                }
            }
        }

        // 默认：追加到当前文本
        if (text[i] == '\\' && i + 1 < len && isEscapableMarkdownChar(text[i + 1])) {
            currentText += text[i + 1];
            i += 2;
            continue;
        }

        currentText += text[i];
        i++;
    }

    flushText();
    return result;
}

// ==================== 块级解析 ====================

/** 将文本按行分割 */
static std::vector<std::string> splitLines(const std::string& text)
{
    std::vector<std::string> lines;
    std::string current;
    for (size_t i = 0; i < text.size(); i++) {
        if (text[i] == '\n') {
            lines.push_back(current);
            current.clear();
        } else if (text[i] != '\r') {
            current += text[i];
        }
    }
    lines.push_back(current);
    return lines;
}

/** 去除行首空格 */
static std::string ltrim(const std::string& s)
{
    size_t start = 0;
    while (start < s.size() && (s[start] == ' ' || s[start] == '\t')) {
        start++;
    }
    return s.substr(start);
}

/** 去除首尾空格 */
static std::string trim(const std::string& s)
{
    size_t start = 0;
    while (start < s.size() && (s[start] == ' ' || s[start] == '\t')) {
        start++;
    }
    size_t end = s.size();
    while (end > start && (s[end - 1] == ' ' || s[end - 1] == '\t')) {
        end--;
    }
    return s.substr(start, end - start);
}

/** 判断是否为水平分割线（--- 或 ***，至少3个相同字符） */
static bool isHorizontalRule(const std::string& line)
{
    std::string t = trim(line);
    if (t.size() < 3) return false;
    char ch = t[0];
    if (ch != '-' && ch != '*') return false;
    for (size_t i = 0; i < t.size(); i++) {
        if (t[i] != ch) return false;
    }
    return true;
}

/** 判断是否为代码块围栏 ``` */
static bool isCodeFence(const std::string& line, std::string& lang)
{
    std::string t = ltrim(line);
    if (t.size() >= 3 && t[0] == '`' && t[1] == '`' && t[2] == '`') {
        lang = trim(t.substr(3));
        return true;
    }
    return false;
}

/** 判断是否为标题行，返回标题层级（1-6），0 表示不是标题 */
static int getHeadingLevel(const std::string& line)
{
    std::string t = ltrim(line);
    int level = 0;
    while (level < 6 && level < static_cast<int>(t.size()) && t[level] == '#') {
        level++;
    }
    if (level > 0 && level < static_cast<int>(t.size()) && t[level] == ' ') {
        return level;
    }
    return 0;
}

/** 判断是否为无序列表项 */
static bool isUnorderedListItem(const std::string& line, std::string& content)
{
    std::string t = ltrim(line);
    if (t.size() >= 2 && (t[0] == '-' || t[0] == '*') && t[1] == ' ') {
        content = t.substr(2);
        return true;
    }
    return false;
}

/** 判断是否为有序列表项 */
static bool isOrderedListItem(const std::string& line, std::string& content)
{
    std::string t = ltrim(line);
    size_t i = 0;
    while (i < t.size() && t[i] >= '0' && t[i] <= '9') {
        i++;
    }
    if (i > 0 && i + 1 < t.size() && t[i] == '.' && t[i + 1] == ' ') {
        content = t.substr(i + 2);
        return true;
    }
    return false;
}

/** 判断是否为引用行 */
static bool isBlockquoteLine(const std::string& line, std::string& content)
{
    std::string t = ltrim(line);
    if (t.size() >= 2 && t[0] == '>' && t[1] == ' ') {
        content = t.substr(2);
        return true;
    }
    if (t.size() >= 1 && t[0] == '>') {
        content = t.size() > 1 ? t.substr(1) : "";
        return true;
    }
    return false;
}

static bool isDisplayMathDollarFence(const std::string& line)
{
    return trim(line) == "$$";
}

static bool isDisplayMathBracketStart(const std::string& line)
{
    return trim(line) == "\\[";
}

static bool isDisplayMathBracketEnd(const std::string& line)
{
    return trim(line) == "\\]";
}

static bool hasUnescapedPipe(const std::string& line)
{
    bool escaped = false;
    for (char ch : line) {
        if (escaped) {
            escaped = false;
            continue;
        }
        if (ch == '\\') {
            escaped = true;
            continue;
        }
        if (ch == '|') {
            return true;
        }
    }
    return false;
}

static std::vector<std::string> splitTableCells(const std::string& line)
{
    std::string t = trim(line);
    if (!t.empty() && t.front() == '|') {
        t.erase(0, 1);
    }
    if (!t.empty() && t.back() == '|') {
        t.pop_back();
    }

    std::vector<std::string> cells;
    std::string current;
    bool escaped = false;
    for (char ch : t) {
        if (escaped) {
            if (ch == '|' || ch == '\\') {
                current += ch;
            } else {
                current += '\\';
                current += ch;
            }
            escaped = false;
            continue;
        }
        if (ch == '\\') {
            escaped = true;
            continue;
        }
        if (ch == '|') {
            cells.push_back(trim(current));
            current.clear();
        } else {
            current += ch;
        }
    }
    if (escaped) {
        current += '\\';
    }
    cells.push_back(trim(current));
    return cells;
}

static bool isTableSeparatorLine(const std::string& line, size_t expectedColumns)
{
    if (!hasUnescapedPipe(line)) {
        return false;
    }

    std::vector<std::string> cells = splitTableCells(line);
    if (cells.size() < 2 || (expectedColumns > 0 && cells.size() != expectedColumns)) {
        return false;
    }

    for (const std::string& cell : cells) {
        std::string t = trim(cell);
        if (t.empty()) {
            return false;
        }

        size_t start = 0;
        size_t end = t.size();
        if (t[start] == ':') {
            start++;
        }
        if (end > start && t[end - 1] == ':') {
            end--;
        }
        if (end <= start) {
            return false;
        }
        for (size_t i = start; i < end; i++) {
            if (t[i] != '-') {
                return false;
            }
        }
    }
    return true;
}

static bool isTableHeaderLine(const std::string& line)
{
    return hasUnescapedPipe(line) && splitTableCells(line).size() >= 2;
}

/**
 * 解析 Markdown 文本为块级元素数组。
 */
static std::vector<Block> parseBlocks(const std::string& markdown)
{
    std::vector<Block> blocks;
    std::vector<std::string> lines = splitLines(markdown);
    size_t i = 0;
    size_t lineCount = lines.size();

    while (i < lineCount) {
        std::string line = lines[i];

        // 空行：跳过
        if (trim(line).empty()) {
            i++;
            continue;
        }

        // 代码块
        std::string lang;
        if (isCodeFence(line, lang)) {
            std::string codeContent;
            i++;
            while (i < lineCount && !isCodeFence(lines[i], lang)) {
                if (!codeContent.empty()) {
                    codeContent += "\n";
                }
                codeContent += lines[i];
                i++;
            }
            if (i < lineCount) {
                i++; // 跳过闭合的 ```
            }
            Block b;
            b.type = "code";
            b.content = codeContent;
            blocks.push_back(b);
            continue;
        }

        // 水平分割线
        std::string trimmedLine = trim(line);
        if (trimmedLine.size() > 4 && trimmedLine.rfind("$$", 0) == 0 &&
            trimmedLine.substr(trimmedLine.size() - 2) == "$$") {
            Block b;
            b.type = "math";
            b.content = trim(trimmedLine.substr(2, trimmedLine.size() - 4));
            blocks.push_back(b);
            i++;
            continue;
        }

        if (isDisplayMathDollarFence(line)) {
            std::string mathContent;
            i++;
            while (i < lineCount && !isDisplayMathDollarFence(lines[i])) {
                if (!mathContent.empty()) {
                    mathContent += "\n";
                }
                mathContent += lines[i];
                i++;
            }
            if (i < lineCount) {
                i++;
            }
            Block b;
            b.type = "math";
            b.content = mathContent;
            blocks.push_back(b);
            continue;
        }

        if (isDisplayMathBracketStart(line)) {
            std::string mathContent;
            i++;
            while (i < lineCount && !isDisplayMathBracketEnd(lines[i])) {
                if (!mathContent.empty()) {
                    mathContent += "\n";
                }
                mathContent += lines[i];
                i++;
            }
            if (i < lineCount) {
                i++;
            }
            Block b;
            b.type = "math";
            b.content = mathContent;
            blocks.push_back(b);
            continue;
        }

        if (isHorizontalRule(line)) {
            Block b;
            b.type = "hr";
            blocks.push_back(b);
            i++;
            continue;
        }

        // 标题
        int hLevel = getHeadingLevel(line);
        if (hLevel > 0) {
            std::string t = ltrim(line);
            std::string headingText = trim(t.substr(hLevel + 1)); // 跳过 # 和空格
            Block b;
            b.type = "heading";
            b.level = hLevel;
            b.inlines = parseInlines(headingText);
            blocks.push_back(b);
            i++;
            continue;
        }

        // 引用块
        if (i + 1 < lineCount && isTableHeaderLine(line)) {
            std::vector<std::string> headerCells = splitTableCells(line);
            if (isTableSeparatorLine(lines[i + 1], headerCells.size())) {
                Block b;
                b.type = "table";
                for (const std::string& cell : headerCells) {
                    b.tableHeaders.push_back(parseInlines(cell));
                }

                i += 2;
                while (i < lineCount && !trim(lines[i]).empty() && hasUnescapedPipe(lines[i])) {
                    std::vector<std::string> rowCells = splitTableCells(lines[i]);
                    std::vector<std::vector<InlineNode>> row;
                    for (size_t col = 0; col < headerCells.size(); col++) {
                        std::string cell = col < rowCells.size() ? rowCells[col] : "";
                        row.push_back(parseInlines(cell));
                    }
                    b.tableRows.push_back(row);
                    i++;
                }

                blocks.push_back(b);
                continue;
            }
        }

        std::string quoteContent;
        if (isBlockquoteLine(line, quoteContent)) {
            std::string quoteText = quoteContent;
            i++;
            while (i < lineCount) {
                std::string qc;
                if (isBlockquoteLine(lines[i], qc)) {
                    quoteText += "\n" + qc;
                    i++;
                } else {
                    break;
                }
            }
            Block b;
            b.type = "quote";
            b.children = parseBlocks(quoteText);
            blocks.push_back(b);
            continue;
        }

        // 无序列表
        std::string listItem;
        if (isUnorderedListItem(line, listItem)) {
            Block b;
            b.type = "ul";
            b.items.push_back(parseInlines(listItem));
            i++;
            while (i < lineCount) {
                std::string item;
                if (isUnorderedListItem(lines[i], item)) {
                    b.items.push_back(parseInlines(item));
                    i++;
                } else if (trim(lines[i]).empty()) {
                    // 空行可能表示列表结束，也可能是列表项间的空行
                    // 向前看一行，如果还是列表项则继续，否则结束
                    if (i + 1 < lineCount) {
                        std::string nextItem;
                        if (isUnorderedListItem(lines[i + 1], nextItem)) {
                            i++; // 跳过空行，继续列表
                            continue;
                        }
                    }
                    break;
                } else {
                    break;
                }
            }
            blocks.push_back(b);
            continue;
        }

        // 有序列表
        if (isOrderedListItem(line, listItem)) {
            Block b;
            b.type = "ol";
            b.items.push_back(parseInlines(listItem));
            i++;
            while (i < lineCount) {
                std::string item;
                if (isOrderedListItem(lines[i], item)) {
                    b.items.push_back(parseInlines(item));
                    i++;
                } else if (trim(lines[i]).empty()) {
                    if (i + 1 < lineCount) {
                        std::string nextItem;
                        if (isOrderedListItem(lines[i + 1], nextItem)) {
                            i++;
                            continue;
                        }
                    }
                    break;
                } else {
                    break;
                }
            }
            blocks.push_back(b);
            continue;
        }

        // 段落：连续的非空、非特殊行
        std::string paraText = line;
        i++;
        while (i < lineCount) {
            std::string nextLine = lines[i];
            if (trim(nextLine).empty()) {
                break;
            }
            // 如果下一行是特殊块的开头，则段落结束
            std::string dummy;
            bool nextIsTable = i + 1 < lineCount && isTableHeaderLine(nextLine) &&
                isTableSeparatorLine(lines[i + 1], splitTableCells(nextLine).size());
            std::string nextTrimmed = trim(nextLine);
            bool nextIsMath = isDisplayMathDollarFence(nextLine) ||
                isDisplayMathBracketStart(nextLine) ||
                (nextTrimmed.size() > 4 && nextTrimmed.rfind("$$", 0) == 0 &&
                    nextTrimmed.substr(nextTrimmed.size() - 2) == "$$");
            if (isCodeFence(nextLine, dummy) || isHorizontalRule(nextLine) ||
                getHeadingLevel(nextLine) > 0 ||
                isUnorderedListItem(nextLine, dummy) ||
                isOrderedListItem(nextLine, dummy) ||
                isBlockquoteLine(nextLine, dummy) ||
                nextIsTable ||
                nextIsMath) {
                break;
            }
            paraText += "\n" + nextLine;
            i++;
        }
        Block b;
        b.type = "paragraph";
        b.inlines = parseInlines(paraText);
        blocks.push_back(b);
    }

    return blocks;
}

// ==================== JSON 序列化 ====================

/** 将行内元素数组序列化为 JSON */
static std::string inlinesToJson(const std::vector<InlineNode>& nodes)
{
    if (nodes.empty()) {
        return "[]";
    }
    std::string result = "[";
    for (size_t i = 0; i < nodes.size(); i++) {
        if (i > 0) result += ",";
        const InlineNode& n = nodes[i];
        if (n.type == "link") {
            result += "{\"t\":\"link\",\"c\":\"" + jsonEscape(n.content) + "\",\"u\":\"" + jsonEscape(n.url) + "\"}";
        } else {
            result += "{\"t\":\"" + n.type + "\",\"c\":\"" + jsonEscape(n.content) + "\"}";
        }
    }
    result += "]";
    return result;
}

/** 将块级元素序列化为 JSON（前向声明，因为引用块会递归调用） */
static std::string blocksToJson(const std::vector<Block>& blocks);

static std::string inlineRowsToJson(const std::vector<std::vector<InlineNode>>& rows)
{
    std::string result = "[";
    for (size_t i = 0; i < rows.size(); i++) {
        if (i > 0) result += ",";
        result += inlinesToJson(rows[i]);
    }
    result += "]";
    return result;
}

static std::string tableRowsToJson(const std::vector<std::vector<std::vector<InlineNode>>>& rows)
{
    std::string result = "[";
    for (size_t i = 0; i < rows.size(); i++) {
        if (i > 0) result += ",";
        result += inlineRowsToJson(rows[i]);
    }
    result += "]";
    return result;
}

/** 将单个块级元素序列化为 JSON */
static std::string blockToJson(const Block& b)
{
    std::string result = "{";
    if (b.type == "heading") {
        result += "\"t\":\"heading\",\"l\":" + std::to_string(b.level);
        result += ",\"i\":" + inlinesToJson(b.inlines);
    } else if (b.type == "paragraph") {
        result += "\"t\":\"paragraph\",\"i\":" + inlinesToJson(b.inlines);
    } else if (b.type == "code") {
        result += "\"t\":\"code\",\"c\":\"" + jsonEscape(b.content) + "\"";
    } else if (b.type == "math") {
        result += "\"t\":\"math\",\"c\":\"" + jsonEscape(b.content) + "\"";
    } else if (b.type == "ul") {
        result += "\"t\":\"ul\",\"items\":[";
        for (size_t i = 0; i < b.items.size(); i++) {
            if (i > 0) result += ",";
            result += inlinesToJson(b.items[i]);
        }
        result += "]";
    } else if (b.type == "ol") {
        result += "\"t\":\"ol\",\"items\":[";
        for (size_t i = 0; i < b.items.size(); i++) {
            if (i > 0) result += ",";
            result += inlinesToJson(b.items[i]);
        }
        result += "]";
    } else if (b.type == "quote") {
        result += "\"t\":\"quote\",\"blocks\":" + blocksToJson(b.children);
    } else if (b.type == "table") {
        result += "\"t\":\"table\",\"headers\":" + inlineRowsToJson(b.tableHeaders);
        result += ",\"rows\":" + tableRowsToJson(b.tableRows);
    } else if (b.type == "hr") {
        result += "\"t\":\"hr\"";
    }
    result += "}";
    return result;
}

/** 将块级元素数组序列化为 JSON */
static std::string blocksToJson(const std::vector<Block>& blocks)
{
    if (blocks.empty()) {
        return "[]";
    }
    std::string result = "[";
    for (size_t i = 0; i < blocks.size(); i++) {
        if (i > 0) result += ",";
        result += blockToJson(blocks[i]);
    }
    result += "]";
    return result;
}

// ==================== NAPI 接口 ====================

/**
 * parseMarkdown(text: string): string
 * 解析 Markdown 文本，返回 JSON 字符串。
 */
static napi_value ParseMarkdown(napi_env env, napi_callback_info info)
{
    if (env == nullptr || info == nullptr) {
        OH_LOG_ERROR(LOG_APP, "ParseMarkdown: env or info is null");
        return nullptr;
    }

    size_t argc = 1;
    napi_value args[1] = {nullptr};
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "ParseMarkdown: napi_get_cb_info failed");
        return nullptr;
    }

    if (argc < 1) {
        OH_LOG_ERROR(LOG_APP, "ParseMarkdown: missing argument");
        napi_value empty;
        napi_create_string_utf8(env, "[]", 2, &empty);
        return empty;
    }

    size_t strLen = 0;
    if (napi_get_value_string_utf8(env, args[0], nullptr, 0, &strLen) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "ParseMarkdown: get string length failed");
        return nullptr;
    }

    // 分配 strLen + 1 字节以容纳 null 终止符
    std::string markdown;
    markdown.resize(strLen + 1);
    if (napi_get_value_string_utf8(env, args[0], &markdown[0], strLen + 1, &strLen) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "ParseMarkdown: get string value failed");
        return nullptr;
    }
    markdown.resize(strLen); // 去掉末尾的 null 终止符

    // 解析 Markdown
    std::vector<Block> blocks = parseBlocks(markdown);
    std::string json = blocksToJson(blocks);

    napi_value result;
    if (napi_create_string_utf8(env, json.c_str(), json.size(), &result) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "ParseMarkdown: napi_create_string_utf8 failed");
        return nullptr;
    }
    return result;
}

/** 模块初始化 */
static napi_value Init(napi_env env, napi_value exports)
{
    if (env == nullptr || exports == nullptr) {
        OH_LOG_ERROR(LOG_APP, "Markdown Init: env or exports is null");
        return exports;
    }

    napi_property_descriptor desc[] = {
        {"parseMarkdown", nullptr, ParseMarkdown, nullptr, nullptr, nullptr, napi_default, nullptr},
    };

    if (napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc) != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "Markdown Init: napi_define_properties failed");
        return nullptr;
    }
    return exports;
}

/** 模块描述 */
static napi_module markdownModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "markdown",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterMarkdownModule(void)
{
    napi_module_register(&markdownModule);
}
