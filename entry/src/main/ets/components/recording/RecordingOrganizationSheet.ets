import {
  OrganizationResult,
  OrganizationTemplateId,
  TodoSuggestion
} from '../../models/RecordingOrganization';
import { ThemeManager } from '../../theme/Theme';

const ORGANIZE_TEMPLATE_TITLE: string = '整理模板';
const ORGANIZE_RUN_BUTTON: string = '开始整理';
const ORGANIZE_SAVE_BUTTON: string = '保存整理结果';
const ORGANIZE_PREVIEW_TITLE: string = '整理预览';
const ORGANIZE_TITLE_LABEL: string = '笔记标题';
const ORGANIZE_TITLE_PLACEHOLDER: string = '输入整理后的笔记标题';
const ORGANIZE_SUMMARY_TITLE: string = '摘要';
const ORGANIZE_DECISIONS_TITLE: string = '决策';
const ORGANIZE_QUESTIONS_TITLE: string = '未决问题';
const ORGANIZE_TODO_TITLE: string = '待办建议';
const ORGANIZE_TEMPLATE_MEETING: string = '会议纪要';
const ORGANIZE_TEMPLATE_IDEA: string = '灵感整理';
const ORGANIZE_TEMPLATE_CALL: string = '通话要点';
const ORGANIZE_EMPTY_HINT: string = '先选择模板，再开始整理当前录音内容。';
const ORGANIZE_EMPTY_LIST: string = '无';

@ComponentV2
export struct RecordingOrganizationSheet {
  @Param titleText: string = ''
  @Param templateId: OrganizationTemplateId = 'meetingMinutes'
  @Param draftTitle: string = ''
  @Param isRunning: boolean = false
  @Param result: OrganizationResult | null = null
  @Param selectedTodoIds: string[] = []
  @Event onTemplateIdChange: (value: OrganizationTemplateId) => void = () => {}
  @Event onDraftTitleChange: (value: string) => void = () => {}
  @Event onToggleTodo: (todoId: string) => void = () => {}
  @Event onRun: () => void = () => {}
  @Event onSave: () => void = () => {}
  @Event onClose: () => void = () => {}

  private isSelected(todoId: string): boolean {
    return this.selectedTodoIds.includes(todoId);
  }

  @Builder
  private templateChip(id: OrganizationTemplateId, label: string) {
    Text(label)
      .fontSize(14)
      .fontColor(this.templateId === id
        ? ThemeManager.getInstance().colors.textOnPrimary
        : ThemeManager.getInstance().colors.textPrimary)
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .backgroundColor(this.templateId === id
        ? ThemeManager.getInstance().colors.primary
        : ThemeManager.getInstance().colors.surfaceSoft)
      .borderRadius(10)
      .onClick(() => {
        this.onTemplateIdChange(id);
      });
  }

  @Builder
  private stringListSection(title: string, items: string[]) {
    Column({ space: 8 }) {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
        .width('100%');

      if (items.length === 0) {
        Text(ORGANIZE_EMPTY_LIST)
          .fontSize(14)
          .fontColor(ThemeManager.getInstance().colors.textTertiary)
          .width('100%');
      } else {
        ForEach(items, (item: string, index: number) => {
          Text(`${index + 1}. ${item}`)
            .fontSize(14)
            .lineHeight(22)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .width('100%');
        }, (item: string, index: number) => `${title}-${item}-${index}`);
      }
    }
    .width('100%');
  }

  @Builder
  private todoRow(todo: TodoSuggestion) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Row() {}
          .width(22)
          .height(22)
          .borderRadius(11)
          .border({
            width: 1.5,
            color: this.isSelected(todo.id)
              ? ThemeManager.getInstance().colors.primary
              : ThemeManager.getInstance().colors.border
          })
          .backgroundColor(this.isSelected(todo.id)
            ? ThemeManager.getInstance().colors.primarySoft
            : ThemeManager.getInstance().colors.surface);

        if (this.isSelected(todo.id)) {
          Text('✓')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeManager.getInstance().colors.primary);
        }
      }

      Column({ space: 4 }) {
        Text(todo.title)
          .fontSize(14)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .width('100%');

        if (todo.detail.trim().length > 0) {
          Text(todo.detail)
            .fontSize(12)
            .lineHeight(18)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
            .width('100%');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .padding(12)
    .backgroundColor(ThemeManager.getInstance().colors.surface)
    .borderRadius(12)
    .border({ width: 1, color: ThemeManager.getInstance().colors.border })
    .onClick(() => {
      this.onToggleTodo(todo.id);
    });
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {}
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeManager.getInstance().colors.overlay)
        .onClick(() => {
          this.onClose();
        });

      Column({ space: 16 }) {
        Row() {
          Text(this.titleText.trim().length > 0 ? this.titleText : ORGANIZE_TEMPLATE_TITLE)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1);

          Button('关闭')
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .onClick(() => {
              this.onClose();
            });
        }
        .width('100%');

        Text(ORGANIZE_TEMPLATE_TITLE)
          .fontSize(14)
          .fontColor(ThemeManager.getInstance().colors.textTertiary)
          .width('100%');

        Row({ space: 8 }) {
          this.templateChip('meetingMinutes', ORGANIZE_TEMPLATE_MEETING);
          this.templateChip('ideaDigest', ORGANIZE_TEMPLATE_IDEA);
          this.templateChip('callHighlights', ORGANIZE_TEMPLATE_CALL);
        }
        .width('100%');

        Scroll() {
          Column({ space: 14 }) {
            if (this.result === null) {
              Text(ORGANIZE_EMPTY_HINT)
                .fontSize(14)
                .lineHeight(22)
                .fontColor(ThemeManager.getInstance().colors.textSecondary)
                .width('100%')
                .padding({ top: 6, bottom: 6 });
            } else {
              Column({ space: 14 }) {
                Text(ORGANIZE_PREVIEW_TITLE)
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeManager.getInstance().colors.textPrimary)
                  .width('100%');

                Column({ space: 8 }) {
                  Text(ORGANIZE_TITLE_LABEL)
                    .fontSize(13)
                    .fontColor(ThemeManager.getInstance().colors.textTertiary)
                    .width('100%');

                  TextInput({
                    text: this.draftTitle,
                    placeholder: ORGANIZE_TITLE_PLACEHOLDER
                  })
                    .width('100%')
                    .height(44)
                    .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
                    .borderRadius(10)
                    .padding({ left: 12, right: 12 })
                    .onChange((value: string) => {
                      this.onDraftTitleChange(value);
                    });
                }
                .width('100%');

                Column({ space: 8 }) {
                  Text(ORGANIZE_SUMMARY_TITLE)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeManager.getInstance().colors.textPrimary)
                    .width('100%');

                  Text(this.result.summary)
                    .fontSize(14)
                    .lineHeight(22)
                    .fontColor(ThemeManager.getInstance().colors.textSecondary)
                    .width('100%');
                }
                .width('100%');

                this.stringListSection(ORGANIZE_DECISIONS_TITLE, this.result.decisions);
                this.stringListSection(ORGANIZE_QUESTIONS_TITLE, this.result.openQuestions);

                Column({ space: 8 }) {
                  Text(ORGANIZE_TODO_TITLE)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeManager.getInstance().colors.textPrimary)
                    .width('100%');

                  if (this.result.todoSuggestions.length === 0) {
                    Text(ORGANIZE_EMPTY_LIST)
                      .fontSize(14)
                      .fontColor(ThemeManager.getInstance().colors.textTertiary)
                      .width('100%');
                  } else {
                    ForEach(this.result.todoSuggestions, (todo: TodoSuggestion) => {
                      this.todoRow(todo);
                    }, (todo: TodoSuggestion) => todo.id);
                  }
                }
                .width('100%');
              }
              .width('100%');
            }
          }
          .width('100%')
          .padding({ bottom: 8 });
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off);

        Row({ space: 12 }) {
          Button(this.isRunning ? '整理中...' : ORGANIZE_RUN_BUTTON)
            .layoutWeight(1)
            .height(44)
            .borderRadius(14)
            .backgroundColor(ThemeManager.getInstance().colors.primary)
            .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
            .enabled(!this.isRunning)
            .onClick(() => {
              this.onRun();
            });

          Button(ORGANIZE_SAVE_BUTTON)
            .layoutWeight(1)
            .height(44)
            .borderRadius(14)
            .backgroundColor(ThemeManager.getInstance().colors.surface)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .border({ width: 1, color: ThemeManager.getInstance().colors.border })
            .enabled(!this.isRunning && this.result !== null)
            .onClick(() => {
              this.onSave();
            });
        }
        .width('100%');
      }
      .width('100%')
      .constraintSize({ maxHeight: '82%' })
      .padding({ left: 20, right: 20, top: 20, bottom: 28 })
      .backgroundColor(ThemeManager.getInstance().colors.bg)
      .borderRadius({ topLeft: 24, topRight: 24 });
    }
    .width('100%')
    .height('100%');
  }
}
