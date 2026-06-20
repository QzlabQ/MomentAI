import { ThemeManager } from '../theme/Theme'
import markdown from 'libmarkdown.so'

/** 行内元素接口 */
interface MarkdownInline {
  t: string       // text, bold, italic, strike, code, link
  c: string       // 内容
  u?: string      // 链接 URL（仅 link 类型）
}

/** 块级元素接口 */
interface MarkdownBlock {
  t: string       // heading, paragraph, code, ul, ol, quote, hr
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
          Span(inline.c)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .fontWeight(inline.t === 'bold' ? FontWeight.Bold : FontWeight.Normal)
            .fontStyle(inline.t === 'italic' ? FontStyle.Italic : FontStyle.Normal)
            .decoration({
              type: inline.t === 'strike' ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: ThemeManager.getInstance().colors.textPrimary
            })
            .fontFamily(inline.t === 'code' ? 'Courier New' : 'HarmonyOS Sans')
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

    } else if (block.t === 'ul') {
      Column() {
        ForEach(block.items ?? [], (item: MarkdownInline[], itemIndex: number) => {
          Row() {
            Text('•')
              .fontSize(16)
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
