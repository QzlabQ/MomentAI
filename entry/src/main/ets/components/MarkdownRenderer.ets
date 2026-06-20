import { ThemeManager } from '../theme/Theme'
import markdown from 'libmarkdown.so'

/** 行内元素接口 */
interface MarkdownInline {
  t: string       // text, bold, italic, strike, code, link, math
  c: string       // 内容
  u?: string      // 链接 URL（仅 link 类型）
}

/** readMathGroup 返回结果 */
interface MathGroup {
  content: string
  next: number
}

/** LaTeX 命令 -> Unicode 符号映射（键为去掉反斜杠的命令名） */
const MATH_SYMBOLS: Map<string, string> = new Map<string, string>([
  // 小写希腊字母
  ['alpha', 'α'], ['beta', 'β'], ['gamma', 'γ'], ['delta', 'δ'], ['epsilon', 'ε'],
  ['varepsilon', 'ε'], ['zeta', 'ζ'], ['eta', 'η'], ['theta', 'θ'], ['vartheta', 'ϑ'],
  ['iota', 'ι'], ['kappa', 'κ'], ['lambda', 'λ'], ['mu', 'μ'], ['nu', 'ν'], ['xi', 'ξ'],
  ['omicron', 'ο'], ['pi', 'π'], ['varpi', 'ϖ'], ['rho', 'ρ'], ['varrho', 'ϱ'],
  ['sigma', 'σ'], ['varsigma', 'ς'], ['tau', 'τ'], ['upsilon', 'υ'], ['phi', 'φ'],
  ['varphi', 'φ'], ['chi', 'χ'], ['psi', 'ψ'], ['omega', 'ω'],
  // 大写希腊字母
  ['Gamma', 'Γ'], ['Delta', 'Δ'], ['Theta', 'Θ'], ['Lambda', 'Λ'], ['Xi', 'Ξ'],
  ['Pi', 'Π'], ['Sigma', 'Σ'], ['Upsilon', 'Υ'], ['Phi', 'Φ'], ['Psi', 'Ψ'], ['Omega', 'Ω'],
  // 运算符与关系符
  ['times', '×'], ['div', '÷'], ['pm', '±'], ['mp', '∓'], ['cdot', '·'], ['ast', '∗'],
  ['star', '⋆'], ['circ', '∘'], ['bullet', '•'], ['leq', '≤'], ['le', '≤'], ['geq', '≥'],
  ['ge', '≥'], ['neq', '≠'], ['ne', '≠'], ['equiv', '≡'], ['approx', '≈'], ['cong', '≅'],
  ['sim', '∼'], ['simeq', '≃'], ['propto', '∝'], ['ll', '≪'], ['gg', '≫'],
  ['subset', '⊂'], ['supset', '⊃'], ['subseteq', '⊆'], ['supseteq', '⊇'], ['in', '∈'],
  ['notin', '∉'], ['ni', '∋'], ['cup', '∪'], ['cap', '∩'], ['emptyset', '∅'],
  ['varnothing', '∅'], ['forall', '∀'], ['exists', '∃'], ['nexists', '∄'], ['neg', '¬'],
  ['land', '∧'], ['wedge', '∧'], ['lor', '∨'], ['vee', '∨'], ['oplus', '⊕'],
  ['otimes', '⊗'], ['infty', '∞'], ['partial', '∂'], ['nabla', '∇'], ['sum', '∑'],
  ['prod', '∏'], ['int', '∫'], ['oint', '∮'], ['angle', '∠'], ['perp', '⊥'],
  ['parallel', '∥'], ['cdots', '⋯'], ['ldots', '…'], ['dots', '…'], ['vdots', '⋮'],
  ['ddots', '⋱'], ['to', '→'], ['rightarrow', '→'], ['leftarrow', '←'],
  ['Rightarrow', '⇒'], ['Leftarrow', '⇐'], ['leftrightarrow', '↔'],
  ['Leftrightarrow', '⇔'], ['mapsto', '↦'], ['uparrow', '↑'], ['downarrow', '↓'],
  ['langle', '⟨'], ['rangle', '⟩'], ['lfloor', '⌊'], ['rfloor', '⌋'], ['lceil', '⌈'],
  ['rceil', '⌉'], ['prime', '′'], ['hbar', 'ℏ'], ['ell', 'ℓ'], ['Re', 'ℜ'], ['Im', 'ℑ'],
  ['aleph', 'ℵ'], ['triangle', '△'], ['square', '□'], ['dagger', '†'], ['ddagger', '‡'],
  ['deg', '°'], ['degree', '°'], ['therefore', '∴'], ['because', '∵'],
  ['subsetneq', '⊊'], ['supsetneq', '⊋'], ['setminus', '∖'], ['backslash', '\\']
])

/** 上标 Unicode 映射 */
const SUP_MAP: Map<string, string> = new Map<string, string>([
  ['0', '⁰'], ['1', '¹'], ['2', '²'], ['3', '³'], ['4', '⁴'], ['5', '⁵'], ['6', '⁶'],
  ['7', '⁷'], ['8', '⁸'], ['9', '⁹'], ['+', '⁺'], ['-', '⁻'], ['=', '⁼'], ['(', '⁽'],
  [')', '⁾'], ['n', 'ⁿ'], ['i', 'ⁱ']
])

/** 下标 Unicode 映射 */
const SUB_MAP: Map<string, string> = new Map<string, string>([
  ['0', '₀'], ['1', '₁'], ['2', '₂'], ['3', '₃'], ['4', '₄'], ['5', '₅'], ['6', '₆'],
  ['7', '₇'], ['8', '₈'], ['9', '₉'], ['+', '₊'], ['-', '₋'], ['=', '₌'], ['(', '₍'],
  [')', '₎']
])

function isAsciiLetter(ch: string): boolean {
  return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

/** 将一段文本转换为上标/下标 Unicode；若无法全部转换则回退为 prefix(text) 形式 */
function toScript(text: string, map: Map<string, string>, prefix: string): string {
  if (text.length === 0) {
    return ''
  }
  let out = ''
  for (let k = 0; k < text.length; k++) {
    const m = map.get(text.charAt(k))
    if (m === undefined) {
      return `${prefix}(${text})`
    }
    out += m
  }
  return out
}

/** 从 start 处读取一个参数组：{...}、\command 或单个字符 */
function readMathGroup(s: string, start: number): MathGroup {
  let i = start
  while (i < s.length && s.charAt(i) === ' ') {
    i++
  }
  if (i >= s.length) {
    return { content: '', next: i }
  }
  const ch = s.charAt(i)
  if (ch === '{') {
    let depth = 1
    let j = i + 1
    let inner = ''
    while (j < s.length && depth > 0) {
      const c = s.charAt(j)
      if (c === '{') {
        depth++
        inner += c
      } else if (c === '}') {
        depth--
        if (depth > 0) {
          inner += c
        }
      } else {
        inner += c
      }
      j++
    }
    return { content: inner, next: j }
  }
  if (ch === '\\' && i + 1 < s.length) {
    let j = i + 1
    if (isAsciiLetter(s.charAt(j))) {
      let cmd = '\\'
      while (j < s.length && isAsciiLetter(s.charAt(j))) {
        cmd += s.charAt(j)
        j++
      }
      return { content: cmd, next: j }
    }
    return { content: s.substring(i, i + 2), next: i + 2 }
  }
  return { content: ch, next: i + 1 }
}

/**
 * 将 LaTeX 数学内容转换为可读的 Unicode 文本。
 * 不是完整的排版引擎，但能正确呈现常见的希腊字母、运算符、分式、根号、上下标等。
 */
function convertMath(input: string): string {
  let out = ''
  let i = 0
  const n = input.length
  while (i < n) {
    const ch = input.charAt(i)
    if (ch === '\\') {
      if (i + 1 < n && isAsciiLetter(input.charAt(i + 1))) {
        let cmd = ''
        let j = i + 1
        while (j < n && isAsciiLetter(input.charAt(j))) {
          cmd += input.charAt(j)
          j++
        }
        if (cmd === 'frac' || cmd === 'dfrac' || cmd === 'tfrac') {
          const g1 = readMathGroup(input, j)
          const g2 = readMathGroup(input, g1.next)
          out += `(${convertMath(g1.content)})/(${convertMath(g2.content)})`
          i = g2.next
          continue
        }
        if (cmd === 'sqrt') {
          let k = j
          while (k < n && input.charAt(k) === ' ') {
            k++
          }
          let indexStr = ''
          if (k < n && input.charAt(k) === '[') {
            const close = input.indexOf(']', k)
            if (close !== -1) {
              indexStr = input.substring(k + 1, close)
              k = close + 1
            }
          }
          const g = readMathGroup(input, k)
          const idx = indexStr.length > 0 ? toScript(convertMath(indexStr), SUP_MAP, '^') : ''
          out += `${idx}√(${convertMath(g.content)})`
          i = g.next
          continue
        }
        if (cmd === 'text' || cmd === 'mathrm' || cmd === 'mathbf' || cmd === 'mathit' ||
          cmd === 'mathsf' || cmd === 'mathtt' || cmd === 'mathcal' || cmd === 'mathbb' ||
          cmd === 'operatorname' || cmd === 'boldsymbol') {
          const g = readMathGroup(input, j)
          out += cmd === 'text' ? g.content : convertMath(g.content)
          i = g.next
          continue
        }
        if (cmd === 'left' || cmd === 'right') {
          i = j
          if (i < n && input.charAt(i) === '.') {
            i++
          }
          continue
        }
        if (cmd === 'quad' || cmd === 'qquad') {
          out += '  '
          i = j
          continue
        }
        const sym = MATH_SYMBOLS.get(cmd)
        out += sym !== undefined ? sym : cmd
        i = j
        continue
      } else if (i + 1 < n) {
        const c = input.charAt(i + 1)
        if (c === ',' || c === ';' || c === ':' || c === '!' || c === ' ') {
          out += ' '
        } else if (c === '\\') {
          out += '\n'
        } else {
          out += c
        }
        i += 2
        continue
      } else {
        i++
        continue
      }
    }
    if (ch === '{' || ch === '}') {
      i++
      continue
    }
    if (ch === '^') {
      const g = readMathGroup(input, i + 1)
      out += toScript(convertMath(g.content), SUP_MAP, '^')
      i = g.next
      continue
    }
    if (ch === '_') {
      const g = readMathGroup(input, i + 1)
      out += toScript(convertMath(g.content), SUB_MAP, '_')
      i = g.next
      continue
    }
    out += ch
    i++
  }
  return out
}

/** 块级元素接口 */
interface MarkdownBlock {
  t: string       // heading, paragraph, code, math, ul, ol, quote, table, hr
  l?: number      // 标题层级
  c?: string      // 代码块内容
  i?: MarkdownInline[]        // 行内元素（标题、段落）
  items?: MarkdownInline[][]  // 列表项
  blocks?: MarkdownBlock[]    // 引用块子元素
  headers?: MarkdownInline[][]
  rows?: MarkdownInline[][][]
}

/**
 * Markdown 渲染组件。
 * 接收原始 Markdown 文本，调用 C++ Native 解析引擎，渲染为 ArkUI 组件。
 */
@ComponentV2
struct MarkdownRenderer {
  @Require @Param content: string
  @Local blocks: MarkdownBlock[] = []

  aboutToAppear() {
    this.parseContent()
  }

  parseContent() {
    try {
      // 显式标注返回值类型为 string
      const json: string = markdown.parseMarkdown(this.content)
      // 按照官方文档建议，使用 Record<string, Object> 标注 JSON.parse 返回值类型
      const parsed: Record<string, Object>[] = JSON.parse(json)
      this.blocks = this.convertBlocks(parsed)
    } catch (e) {
      this.blocks = []
    }
  }

  /** 将 Record 数组转换为 MarkdownBlock 数组 */
  convertBlocks(arr: Record<string, Object>[]): MarkdownBlock[] {
    const result: MarkdownBlock[] = []
    for (const item of arr) {
      const block: MarkdownBlock = {
        t: item['t'] as string
      }
      if (item['l'] !== undefined) {
        block.l = item['l'] as number
      }
      if (item['c'] !== undefined) {
        block.c = item['c'] as string
      }
      if (item['i'] !== undefined) {
        block.i = this.convertInlines(item['i'] as Record<string, Object>[])
      }
      if (item['items'] !== undefined) {
        const itemsArr = item['items'] as Object[]
        const items: MarkdownInline[][] = []
        for (const itemArr of itemsArr) {
          items.push(this.convertInlines(itemArr as Record<string, Object>[]))
        }
        block.items = items
      }
      if (item['blocks'] !== undefined) {
        block.blocks = this.convertBlocks(item['blocks'] as Record<string, Object>[])
      }
      if (item['headers'] !== undefined) {
        const headersArr = item['headers'] as Object[]
        const headers: MarkdownInline[][] = []
        for (const headerArr of headersArr) {
          headers.push(this.convertInlines(headerArr as Record<string, Object>[]))
        }
        block.headers = headers
      }
      if (item['rows'] !== undefined) {
        const rowsArr = item['rows'] as Object[]
        const rows: MarkdownInline[][][] = []
        for (const rowArr of rowsArr) {
          const cells: MarkdownInline[][] = []
          const cellArrs = rowArr as Object[]
          for (const cellArr of cellArrs) {
            cells.push(this.convertInlines(cellArr as Record<string, Object>[]))
          }
          rows.push(cells)
        }
        block.rows = rows
      }
      result.push(block)
    }
    return result
  }

  /** 将 Record 数组转换为 MarkdownInline 数组 */
  convertInlines(arr: Record<string, Object>[]): MarkdownInline[] {
    const result: MarkdownInline[] = []
    for (const item of arr) {
      const inline: MarkdownInline = {
        t: item['t'] as string,
        c: item['c'] as string
      }
      if (item['u'] !== undefined) {
        inline.u = item['u'] as string
      }
      result.push(inline)
    }
    return result
  }

  /** 根据标题层级返回字号 */
  getHeadingFontSize(level: number): number {
    switch (level) {
      case 1: return 28
      case 2: return 24
      case 3: return 20
      case 4: return 18
      case 5: return 16
      default: return 16
    }
  }

  getTableWidth(block: MarkdownBlock): number {
    return Math.max((block.headers?.length ?? 0) * 128, 128)
  }

  formatInlineMath(content: string): string {
    return ` ${convertMath(content)} `
  }

  build() {
    Column() {
      if (this.blocks.length === 0) {
        Text('（空）')
          .fontSize(16)
          .fontColor(ThemeManager.getInstance().colors.textTertiary)
      }
      ForEach(this.blocks, (block: MarkdownBlock, index: number) => {
        this.renderBlock(block, index)
      }, (block: MarkdownBlock, index: number) => `block-${index}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 渲染单个块级元素 */
  @Builder renderInlineText(inlines: MarkdownInline[], keyPrefix: string, isHeader: boolean = false) {
    Text() {
      ForEach(inlines, (inline: MarkdownInline, i: number) => {
        if (inline.t === 'code') {
          Span(inline.c)
            .fontColor(ThemeManager.getInstance().colors.danger)
            .fontFamily('Courier New')
            .fontSize(14)
        } else if (inline.t === 'link') {
          Span(inline.c)
            .fontColor(ThemeManager.getInstance().colors.primary)
            .decoration({
              type: TextDecorationType.Underline,
              color: ThemeManager.getInstance().colors.primary
            })
        } else if (inline.t === 'math') {
          Span(this.formatInlineMath(inline.c))
            .fontColor(ThemeManager.getInstance().colors.primary)
            .fontFamily('Times New Roman')
            .fontSize(15)
        } else {
          Span(inline.c)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .fontWeight(isHeader || inline.t === 'bold' ? FontWeight.Bold : FontWeight.Normal)
            .fontStyle(inline.t === 'italic' ? FontStyle.Italic : FontStyle.Normal)
            .decoration({
              type: inline.t === 'strike' ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: ThemeManager.getInstance().colors.textPrimary
            })
        }
      }, (inline: MarkdownInline, i: number) => `${keyPrefix}-${i}`)
    }
    .fontSize(14)
    .lineHeight(22)
    .maxLines(2)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .width('100%')
  }

  @Builder renderTableCell(inlines: MarkdownInline[], keyPrefix: string, isHeader: boolean) {
    Column() {
      this.renderInlineText(inlines, keyPrefix, isHeader)
    }
    .width(128)
    .height(56)
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor(isHeader ? ThemeManager.getInstance().colors.surfaceSoft : ThemeManager.getInstance().colors.surface)
    .border({ width: 1, color: ThemeManager.getInstance().colors.border })
    .justifyContent(FlexAlign.Center)
    .clip(true)
  }

  @Builder renderBlock(block: MarkdownBlock, index: number) {
    if (block.t === 'heading') {
      Text() {
        ForEach(block.i ?? [], (inline: MarkdownInline, i: number) => {
          Span(inline.t === 'math' ? this.formatInlineMath(inline.c) : inline.c)
            .fontColor(inline.t === 'math' ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.textPrimary)
            .fontWeight(inline.t === 'bold' ? FontWeight.Bold : FontWeight.Normal)
            .fontStyle(inline.t === 'italic' ? FontStyle.Italic : FontStyle.Normal)
            .decoration({
              type: inline.t === 'strike' ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: ThemeManager.getInstance().colors.textPrimary
            })
            .fontFamily(inline.t === 'code' ? 'Courier New' : (inline.t === 'math' ? 'Times New Roman' : 'HarmonyOS Sans'))
        }, (inline: MarkdownInline, i: number) => `h-${index}-${i}`)
      }
      .fontSize(this.getHeadingFontSize(block.l ?? 1))
      .fontWeight(FontWeight.Bold)
      .fontColor(ThemeManager.getInstance().colors.textPrimary)
      .width('100%')
      .margin({ top: index > 0 ? 16 : 0, bottom: 8 })

    } else if (block.t === 'paragraph') {
      Text() {
        ForEach(block.i ?? [], (inline: MarkdownInline, i: number) => {
          if (inline.t === 'code') {
            Span(inline.c)
              .fontColor(ThemeManager.getInstance().colors.danger)
              .fontFamily('Courier New')
              .fontSize(14)
          } else if (inline.t === 'link') {
            Span(inline.c)
              .fontColor(ThemeManager.getInstance().colors.primary)
              .decoration({
                type: TextDecorationType.Underline,
                color: ThemeManager.getInstance().colors.primary
              })
          } else if (inline.t === 'math') {
            Span(this.formatInlineMath(inline.c))
              .fontColor(ThemeManager.getInstance().colors.primary)
              .fontFamily('Times New Roman')
              .fontSize(17)
          } else {
            Span(inline.c)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .fontWeight(inline.t === 'bold' ? FontWeight.Bold : FontWeight.Normal)
              .fontStyle(inline.t === 'italic' ? FontStyle.Italic : FontStyle.Normal)
              .decoration({
                type: inline.t === 'strike' ? TextDecorationType.LineThrough : TextDecorationType.None,
                color: ThemeManager.getInstance().colors.textPrimary
              })
          }
        }, (inline: MarkdownInline, i: number) => `p-${index}-${i}`)
      }
      .fontSize(16)
      .lineHeight(26)
      .fontColor(ThemeManager.getInstance().colors.textPrimary)
      .width('100%')
      .margin({ top: 4, bottom: 4 })

    } else if (block.t === 'code') {
      Text(block.c ?? '')
        .fontSize(14)
        .fontFamily('Courier New')
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
        .lineHeight(22)
        .width('100%')
        .padding(12)
        .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
        .borderRadius(8)
        .margin({ top: 8, bottom: 8 })

    } else if (block.t === 'math') {
      Scroll() {
        Text(convertMath(block.c ?? ''))
          .fontSize(18)
          .fontFamily('Times New Roman')
          .fontColor(ThemeManager.getInstance().colors.primary)
          .lineHeight(28)
          .padding({ left: 16, right: 16, top: 14, bottom: 14 })
          .backgroundColor(ThemeManager.getInstance().colors.primarySoft)
          .borderRadius(10)
      }
      .scrollable(ScrollDirection.Horizontal)
      .width('100%')
      .margin({ top: 8, bottom: 8 })

    } else if (block.t === 'ul') {
      Column() {
        ForEach(block.items ?? [], (item: MarkdownInline[], itemIndex: number) => {
          Row() {
            Text('•')
              .fontSize(16)
              .lineHeight(24)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .margin({ right: 8 })

            Text() {
              ForEach(item, (inline: MarkdownInline, i: number) => {
                if (inline.t === 'code') {
                  Span(inline.c)
                    .fontColor(ThemeManager.getInstance().colors.danger)
                    .fontFamily('Courier New')
                    .fontSize(14)
                } else if (inline.t === 'link') {
                  Span(inline.c)
                    .fontColor(ThemeManager.getInstance().colors.primary)
                    .decoration({
                      type: TextDecorationType.Underline,
                      color: ThemeManager.getInstance().colors.primary
                    })
                } else if (inline.t === 'math') {
                  Span(this.formatInlineMath(inline.c))
                    .fontColor(ThemeManager.getInstance().colors.primary)
                    .fontFamily('Times New Roman')
                    .fontSize(17)
                } else {
                  Span(inline.c)
                    .fontColor(ThemeManager.getInstance().colors.textPrimary)
                    .fontWeight(inline.t === 'bold' ? FontWeight.Bold : FontWeight.Normal)
                    .fontStyle(inline.t === 'italic' ? FontStyle.Italic : FontStyle.Normal)
                    .decoration({
                      type: inline.t === 'strike' ? TextDecorationType.LineThrough : TextDecorationType.None,
                      color: ThemeManager.getInstance().colors.textPrimary
                    })
                }
              }, (inline: MarkdownInline, i: number) => `ul-${index}-${itemIndex}-${i}`)
            }
            .fontSize(16)
            .lineHeight(24)
            .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .margin({ top: 2, bottom: 2 })
        }, (item: MarkdownInline[], itemIndex: number) => `ul-${index}-${itemIndex}`)
      }
      .width('100%')
      .margin({ top: 4, bottom: 4 })

    } else if (block.t === 'ol') {
      Column() {
        ForEach(block.items ?? [], (item: MarkdownInline[], itemIndex: number) => {
          Row() {
            Text(`${itemIndex + 1}.`)
              .fontSize(16)
              .lineHeight(24)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .margin({ right: 8 })

            Text() {
              ForEach(item, (inline: MarkdownInline, i: number) => {
                if (inline.t === 'code') {
                  Span(inline.c)
                    .fontColor(ThemeManager.getInstance().colors.danger)
                    .fontFamily('Courier New')
                    .fontSize(14)
                } else if (inline.t === 'link') {
                  Span(inline.c)
                    .fontColor(ThemeManager.getInstance().colors.primary)
                    .decoration({
                      type: TextDecorationType.Underline,
                      color: ThemeManager.getInstance().colors.primary
                    })
                } else if (inline.t === 'math') {
                  Span(this.formatInlineMath(inline.c))
                    .fontColor(ThemeManager.getInstance().colors.primary)
                    .fontFamily('Times New Roman')
                    .fontSize(17)
                } else {
                  Span(inline.c)
                    .fontColor(ThemeManager.getInstance().colors.textPrimary)
                    .fontWeight(inline.t === 'bold' ? FontWeight.Bold : FontWeight.Normal)
                    .fontStyle(inline.t === 'italic' ? FontStyle.Italic : FontStyle.Normal)
                    .decoration({
                      type: inline.t === 'strike' ? TextDecorationType.LineThrough : TextDecorationType.None,
                      color: ThemeManager.getInstance().colors.textPrimary
                    })
                }
              }, (inline: MarkdownInline, i: number) => `ol-${index}-${itemIndex}-${i}`)
            }
            .fontSize(16)
            .lineHeight(24)
            .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .margin({ top: 2, bottom: 2 })
        }, (item: MarkdownInline[], itemIndex: number) => `ol-${index}-${itemIndex}`)
      }
      .width('100%')
      .margin({ top: 4, bottom: 4 })

    } else if (block.t === 'table') {
      Scroll() {
        Column() {
          Row() {
            ForEach(block.headers ?? [], (cell: MarkdownInline[], cellIndex: number) => {
              this.renderTableCell(cell, `table-${index}-header-${cellIndex}`, true)
            }, (cell: MarkdownInline[], cellIndex: number) => `table-${index}-header-${cellIndex}`)
          }
          .width(this.getTableWidth(block))

          ForEach(block.rows ?? [], (row: MarkdownInline[][], rowIndex: number) => {
            Row() {
              ForEach(row, (cell: MarkdownInline[], cellIndex: number) => {
                this.renderTableCell(cell, `table-${index}-${rowIndex}-${cellIndex}`, false)
              }, (cell: MarkdownInline[], cellIndex: number) => `table-${index}-${rowIndex}-${cellIndex}`)
            }
            .width(this.getTableWidth(block))
          }, (row: MarkdownInline[][], rowIndex: number) => `table-${index}-${rowIndex}`)
        }
        .width(this.getTableWidth(block))
      }
      .scrollable(ScrollDirection.Horizontal)
      .width('100%')
      .margin({ top: 8, bottom: 8 })

    } else if (block.t === 'quote') {
      Column() {
        ForEach(block.blocks ?? [], (childBlock: MarkdownBlock, childIndex: number) => {
          this.renderBlock(childBlock, childIndex)
        }, (childBlock: MarkdownBlock, childIndex: number) => `quote-${index}-${childIndex}`)
      }
      .width('100%')
      .padding({ left: 12, top: 8, bottom: 8 })
      .border({ width: { left: 3 }, color: { left: ThemeManager.getInstance().colors.border } })
      .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
      .borderRadius({ topLeft: 4, bottomLeft: 4 })
      .margin({ top: 8, bottom: 8 })

    } else if (block.t === 'hr') {
      Divider()
        .color(ThemeManager.getInstance().colors.border)
        .margin({ top: 12, bottom: 12 })
    }
  }
}

export { MarkdownRenderer }
