import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'
import { MarkdownRenderer } from '../components/MarkdownRenderer'
import { DataService } from '../services/DataService'
import { AssistantService, gatherPersonalDocs } from '../services/assistant/AssistantService'
import { ConversationStore } from '../services/assistant/ConversationStore'
import {
  ChatMessage,
  ChatRole,
  Conversation,
  createChatMessage,
  createConversation,
  deriveConversationTitle,
  DEFAULT_CONVERSATION_TITLE,
  RetrievedSource
} from '../models/Conversation'
import { LLMMessage } from '../services/llm/LLMClient'

interface AssistantRouteParams {
  focusText?: string
}

const EXAMPLE_PROMPTS: string[] = [
  '上周会议决定了什么？',
  '我最近记了哪些产品想法？',
  '帮我整理本周的待办事项'
]

/** In-page observable view model so streamed tokens re-render just one bubble. */
@ObservedV2
class AssistantMessageModel {
  @Trace id: string
  @Trace role: ChatRole
  @Trace content: string
  @Trace pending: boolean
  @Trace sources: RetrievedSource[]
  createdAt: number

  constructor(
    id: string,
    role: ChatRole,
    content: string,
    pending: boolean,
    sources: RetrievedSource[],
    createdAt: number
  ) {
    this.id = id
    this.role = role
    this.content = content
    this.pending = pending
    this.sources = sources
    this.createdAt = createdAt
  }
}

@Entry
@ComponentV2
struct AssistantPage {
  private uiContext: UIContext | null = null
  private service: AssistantService | null = null
  private store: ConversationStore = new ConversationStore()
  private scroller: Scroller = new Scroller()
  private idCounter: number = 0
  private tokenTick: number = 0
  private focusContext: string = ''

  @Local messages: AssistantMessageModel[] = []
  @Local conversations: Conversation[] = []
  @Local currentConversationId: string = ''
  @Local inputText: string = ''
  @Local isStreaming: boolean = false
  @Local includePersonalData: boolean = true
  @Local showHistory: boolean = false

  async aboutToAppear(): Promise<void> {
    this.uiContext = this.getUIContext()
    const context: Context | undefined = this.uiContext.getHostContext()

    // DataService.init is idempotent; call defensively in case this page is the
    // first thing reached in a session.
    if (context) {
      const boundContext: Context = context
      try {
        await DataService.getInstance().init(boundContext)
      } catch (err) {
        console.error(`AssistantPage: DataService init failed. ${(err as Error).message}`)
      }
      await this.store.init(boundContext)
      this.conversations = await this.store.load()
      this.service = AssistantService.create(() => gatherPersonalDocs(boundContext))
    }

    this.readFocusParam()
  }

  private readFocusParam(): void {
    if (!this.uiContext) {
      return
    }
    const raw: Object = this.uiContext.getRouter().getParams()
    if (!raw) {
      return
    }
    const params = raw as AssistantRouteParams
    const focusText: string = params.focusText ?? ''
    this.focusContext = focusText.trim()
  }

  private nextId(): string {
    this.idCounter += 1
    return `${Date.now()}-${this.idCounter}`
  }

  private scrollToBottom(): void {
    this.scroller.scrollEdge(Edge.Bottom)
  }

  private buildHistory(): LLMMessage[] {
    const history: LLMMessage[] = []
    for (const model of this.messages) {
      if (model.pending) {
        continue
      }
      history.push({ role: model.role, content: model.content })
    }
    return history
  }

  private ensureConversation(): void {
    if (this.currentConversationId.length > 0) {
      return
    }
    const conversation: Conversation = createConversation(this.nextId(), Date.now())
    this.currentConversationId = conversation.id
    this.conversations = [conversation, ...this.conversations]
  }

  private toChatMessage(model: AssistantMessageModel): ChatMessage {
    return createChatMessage(model.id, model.role, model.content, model.createdAt, model.sources)
  }

  private async persistCurrent(): Promise<void> {
    if (this.currentConversationId.length === 0) {
      return
    }
    const chatMessages: ChatMessage[] = this.messages.map(
      (m: AssistantMessageModel) => this.toChatMessage(m)
    )
    const firstUser: AssistantMessageModel | undefined = this.messages.find(
      (m: AssistantMessageModel) => m.role === 'user'
    )
    const title: string = firstUser ? deriveConversationTitle(firstUser.content) : DEFAULT_CONVERSATION_TITLE

    const updated: Conversation[] = this.conversations.map((c: Conversation) => {
      if (c.id !== this.currentConversationId) {
        return c
      }
      const next: Conversation = {
        id: c.id,
        title,
        messages: chatMessages,
        createdAt: c.createdAt,
        updatedAt: Date.now()
      }
      return next
    })
    this.conversations = updated
    await this.store.saveAll(updated)
  }

  private async sendMessage(): Promise<void> {
    const text: string = this.inputText.trim()
    if (text.length === 0 || this.isStreaming || !this.service) {
      return
    }

    this.inputText = ''
    this.ensureConversation()

    const history: LLMMessage[] = this.buildHistory()
    const now: number = Date.now()
    const userModel = new AssistantMessageModel(this.nextId(), 'user', text, false, [], now)
    const assistantModel = new AssistantMessageModel(this.nextId(), 'assistant', '', true, [], now + 1)
    this.messages = [...this.messages, userModel, assistantModel]
    this.isStreaming = true
    this.scrollToBottom()

    try {
      const sources: RetrievedSource[] = await this.service.ask({
        query: text,
        history,
        focusContext: this.focusContext,
        includePersonalData: this.includePersonalData,
        onToken: (token: string): void => {
          assistantModel.content += token
          this.tokenTick += 1
          if (this.tokenTick % 6 === 0) {
            this.scrollToBottom()
          }
        }
      })
      assistantModel.sources = sources
    } catch (err) {
      const message: string = (err as Error).message
      assistantModel.content = assistantModel.content.length > 0
        ? assistantModel.content
        : `抱歉，回答时出错了：${message}`
    }

    assistantModel.pending = false
    this.isStreaming = false
    await this.persistCurrent()
    this.scrollToBottom()
  }

  private async startNewConversation(): Promise<void> {
    if (this.isStreaming) {
      return
    }
    await this.persistCurrent()
    this.messages = []
    this.currentConversationId = ''
    this.showHistory = false
  }

  private loadConversation(conversation: Conversation): void {
    if (this.isStreaming) {
      return
    }
    this.currentConversationId = conversation.id
    this.messages = conversation.messages.map((m: ChatMessage) =>
      new AssistantMessageModel(m.id, m.role, m.content, false, m.sources, m.createdAt)
    )
    this.showHistory = false
    this.scrollToBottom()
  }

  private async deleteConversation(id: string): Promise<void> {
    const remaining: Conversation[] = this.conversations.filter((c: Conversation) => c.id !== id)
    this.conversations = remaining
    await this.store.saveAll(remaining)
    if (id === this.currentConversationId) {
      this.messages = []
      this.currentConversationId = ''
    }
  }

  private openSource(source: RetrievedSource): void {
    if (!this.uiContext) {
      return
    }
    const router = this.uiContext.getRouter()
    if (source.kind === 'note') {
      router.pushUrl({ url: 'pages/NoteEdit', params: { noteId: source.id } })
    } else if (source.kind === 'todo') {
      router.pushUrl({ url: 'pages/TodoEdit', params: { todoId: source.id } })
    } else {
      // Recording detail param contract is owned by the in-flight M2 work; route
      // to the library (no params) so this stays decoupled from it.
      router.pushUrl({ url: 'pages/RecordingLibraryPage' })
    }
  }

  private sourceLabel(source: RetrievedSource): string {
    if (source.kind === 'todo') {
      return '待办'
    }
    if (source.kind === 'recording') {
      return '录音'
    }
    return '笔记'
  }

  build() {
    Stack() {
      this.mainView()
      if (this.showHistory) {
        this.historyOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  mainView() {
    Column() {
      this.header()

      Column() {
        if (this.messages.length === 0) {
          this.emptyState()
        } else {
          List({ space: 12, scroller: this.scroller }) {
            ForEach(this.messages, (model: AssistantMessageModel) => {
              ListItem() {
                this.messageBubble(model)
              }
            }, (model: AssistantMessageModel) => model.id)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }

        this.composer()
      }
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  header() {
    Row() {
      Button() {
        Image($r('app.media.return'))
          .width(24)
          .height(24)
      }
      .type(ButtonType.Normal)
      .backgroundColor(Color.Transparent)
      .width(44)
      .height(44)
      .onClick(() => {
        this.uiContext?.getRouter().back()
      })

      Text('AI 助手')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
        .layoutWeight(1)
        .padding({ left: 8 })

      Button() {
        Text('历史')
          .fontSize(15)
          .fontColor(ThemeManager.getInstance().colors.textSecondary)
      }
      .type(ButtonType.Normal)
      .backgroundColor(Color.Transparent)
      .height(44)
      .padding({ left: 10, right: 10 })
      .onClick(() => {
        this.showHistory = true
      })

      Button() {
        Text('新对话')
          .fontSize(15)
          .fontColor(ThemeManager.getInstance().colors.primary)
      }
      .type(ButtonType.Normal)
      .backgroundColor(Color.Transparent)
      .height(44)
      .padding({ left: 10, right: 10 })
      .enabled(!this.isStreaming)
      .onClick(() => {
        this.startNewConversation()
      })
    }
    .width('100%')
    .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
    .padding({
      left: DeviceUtils.getPageSidePadding(),
      right: DeviceUtils.getPageSidePadding(),
      top: 8,
      bottom: 8
    })
  }

  @Builder
  emptyState() {
    Column({ space: 14 }) {
      Text('你的个人 AI 助手')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)

      Text('基于你的笔记、待办和录音转写作答，并标注信息来源。')
        .fontSize(14)
        .fontColor(ThemeManager.getInstance().colors.textTertiary)
        .textAlign(TextAlign.Center)
        .maxLines(3)

      Column({ space: 10 }) {
        ForEach(EXAMPLE_PROMPTS, (prompt: string) => {
          Text(prompt)
            .fontSize(15)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .width('100%')
            .textAlign(TextAlign.Center)
            .backgroundColor(ThemeManager.getInstance().colors.surface)
            .borderRadius(10)
            .onClick(() => {
              this.inputText = prompt
            })
        }, (prompt: string) => prompt)
      }
      .width('80%')
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 24, right: 24 })
  }

  @Builder
  messageBubble(model: AssistantMessageModel) {
    Column() {
      if (model.role === 'user') {
        Row() {
          Blank()
          Text(model.content)
            .fontSize(16)
            .fontColor(Color.White)
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .backgroundColor(ThemeManager.getInstance().colors.primary)
            .borderRadius(14)
            .constraintSize({ maxWidth: '82%' })
        }
        .width('100%')
      } else {
        Column() {
          if (model.pending && model.content.length === 0) {
            Text('正在思考…')
              .fontSize(15)
              .fontColor(ThemeManager.getInstance().colors.textTertiary)
          } else if (model.pending) {
            // Live stream: plain text while tokens arrive (MarkdownRenderer only
            // parses in aboutToAppear, so we render Markdown once complete).
            Text(model.content)
              .fontSize(16)
              .lineHeight(26)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .width('100%')
          } else {
            MarkdownRenderer({ content: model.content })
          }

          if (!model.pending && model.sources.length > 0) {
            this.sourceList(model.sources)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .backgroundColor(ThemeManager.getInstance().colors.surface)
        .borderRadius(14)
        .constraintSize({ maxWidth: '92%' })
      }
    }
    .width('100%')
    .alignItems(model.role === 'user' ? HorizontalAlign.End : HorizontalAlign.Start)
    .padding({ left: DeviceUtils.getListSidePadding(), right: DeviceUtils.getListSidePadding() })
  }

  @Builder
  sourceList(sources: RetrievedSource[]) {
    Column({ space: 6 }) {
      Divider()
        .color(ThemeManager.getInstance().colors.border)
        .margin({ top: 8, bottom: 2 })

      Text('信息来源')
        .fontSize(12)
        .fontColor(ThemeManager.getInstance().colors.textTertiary)

      ForEach(sources, (source: RetrievedSource, index: number) => {
        Row({ space: 6 }) {
          Text(`[${index + 1}] ${this.sourceLabel(source)}`)
            .fontSize(12)
            .fontColor(ThemeManager.getInstance().colors.primary)
            .backgroundColor(ThemeManager.getInstance().colors.primarySoft)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(6)

          Text(source.title.trim().length > 0 ? source.title : '无标题')
            .fontSize(13)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.openSource(source)
        })
      }, (source: RetrievedSource, index: number) => `${source.kind}-${source.id}-${index}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ top: 2 })
  }

  @Builder
  composer() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Toggle({ type: ToggleType.Switch, isOn: this.includePersonalData })
          .selectedColor(ThemeManager.getInstance().colors.primary)
          .onChange((isOn: boolean) => {
            this.includePersonalData = isOn
          })
        Text('引用我的笔记 / 待办 / 录音')
          .fontSize(13)
          .fontColor(ThemeManager.getInstance().colors.textTertiary)
        Blank()
      }
      .width('100%')

      Row({ space: 10 }) {
        TextArea({ text: this.inputText, placeholder: '问点什么…' })
          .layoutWeight(1)
          .constraintSize({ minHeight: 44, maxHeight: 120 })
          .borderRadius(10)
          .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .enabled(!this.isStreaming)
          .onChange((value: string) => {
            this.inputText = value
          })

        Button(this.isStreaming ? '回答中' : '发送')
          .height(44)
          .constraintSize({ minWidth: 72 })
          .borderRadius(10)
          .backgroundColor(ThemeManager.getInstance().colors.primary)
          .fontColor(Color.White)
          .enabled(!this.isStreaming && this.inputText.trim().length > 0)
          .onClick(() => {
            this.sendMessage()
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .padding({
      left: DeviceUtils.getPageSidePadding(),
      right: DeviceUtils.getPageSidePadding(),
      top: 10,
      bottom: 14
    })
  }

  @Builder
  historyOverlay() {
    Column() {
      Column() {
        Row() {
          Text('对话历史')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)
          Button() {
            Text('关闭')
              .fontSize(15)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
          }
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.showHistory = false
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 8 })

        if (this.conversations.length === 0) {
          Column() {
            Text('还没有历史对话')
              .fontSize(14)
              .fontColor(ThemeManager.getInstance().colors.textTertiary)
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          List({ space: 8 }) {
            ForEach(this.conversations, (conversation: Conversation) => {
              ListItem() {
                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Text(conversation.title.length > 0 ? conversation.title : DEFAULT_CONVERSATION_TITLE)
                      .fontSize(15)
                      .fontColor(ThemeManager.getInstance().colors.textPrimary)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                    Text(`${conversation.messages.length} 条消息`)
                      .fontSize(12)
                      .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  .onClick(() => {
                    this.loadConversation(conversation)
                  })

                  Button() {
                    Text('删除')
                      .fontSize(13)
                      .fontColor(ThemeManager.getInstance().colors.danger)
                  }
                  .type(ButtonType.Normal)
                  .backgroundColor(Color.Transparent)
                  .onClick(() => {
                    this.deleteConversation(conversation.id)
                  })
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 12, bottom: 12 })
                .backgroundColor(ThemeManager.getInstance().colors.surface)
                .borderRadius(10)
              }
            }, (conversation: Conversation) => conversation.id)
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 12, right: 12 })
          .scrollBar(BarState.Off)
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
      .height('100%')
      .backgroundColor(ThemeManager.getInstance().colors.bg)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
