import { getClient } from './llm/LLMFactory';
import { LLMChatOptions, LLMClient, LLMMessage } from './llm/LLMClient';

export interface StructuredNoteDraft {
  title: string;
  content: string;
}

export class AIService {
  private static instance: AIService | null = null;
  private static readonly MODEL: string = 'deepseek-v4-flash';
  private static readonly SHORT_READ_TIMEOUT: number = 60000;
  private static readonly LONG_READ_TIMEOUT: number = 120000;
  private static readonly CONNECT_TIMEOUT: number = 60000;

  private readonly client: LLMClient;

  private constructor(client: LLMClient) {
    this.client = client;
  }

  static getInstance(): AIService {
    if (!AIService.instance) {
      AIService.instance = new AIService(getClient());
    }
    return AIService.instance;
  }

  static createForTest(client: LLMClient): AIService {
    return new AIService(client);
  }

  static resetForTest(): void {
    AIService.instance = null;
  }

  async generateAutoTags(title: string, content: string, todoTexts: string[], existingTags: string[]): Promise<string[]> {
    const systemPrompt = `你是一个智能标签助手。根据用户提供的笔记内容，建议最合适的标签。

要求：
1. 标签要简洁明了，通常2-4个字
2. 优先使用已有的标签（如果有的话）
3. 标签要能准确反映笔记的主题和内容
4. 返回格式：只返回标签列表，用英文逗号分隔，不要有其他内容
5. 建议3-8个标签，不要太多也不要太少

现有标签列表：${existingTags.length > 0 ? existingTags.join(', ') : '无'}`;

    let userInput: string = `笔记标题：${title}\n`;
    if (content.trim().length > 0) {
      userInput += `笔记内容：${content}\n`;
    }
    if (todoTexts.length > 0) {
      userInput += `待办项：${todoTexts.join(', ')}\n`;
    }
    userInput += '\n请为这篇笔记生成合适的标签。';

    const responseText: string = await this.client.chat(
      this.buildMessages(systemPrompt, userInput),
      this.getShortFormChatOptions()
    );
    return responseText.split(',').map((tag: string) => tag.trim()).filter((tag: string) => tag.length > 0);
  }

  async summarizeText(text: string, onChunk: (chunk: string) => void): Promise<void> {
    const systemPrompt = `你是一个专业的文本总结助手。请根据用户提供的文本，生成简洁、准确、全面的总结。

要求：
1. 总结要涵盖文本的主要内容和关键信息
2. 语言要简洁明了，避免冗余
3. 保持原文的核心观点和逻辑
4. 总结的长度适中，通常为原文的1/3到1/5
5. 用中文回复
6. 不要输出Markdown格式，只使用纯文本，避免使用标题、列表、加粗、斜体等Markdown语法`;

    const userInput: string = `请对以下文本进行总结：\n\n${text}`;
    await this.streamText(systemPrompt, userInput, onChunk);
  }

  async polishText(text: string, requirement: string, onChunk: (chunk: string) => void): Promise<void> {
    let systemPrompt: string = `你是一个专业的文本润色助手。请对用户提供的文本进行润色优化。

要求：
1. 保持原文的核心意思和观点不变
2. 优化语言表达，使文本更加通顺、流畅、优美
3. 修正语法错误和用词不当
4. 提升文本的可读性和专业性
5. 根据文本的语境选择合适的风格
6. 用中文回复
7. 不要输出Markdown格式，只使用纯文本，避免使用标题、列表、加粗、斜体等Markdown语法`;

    if (requirement.trim().length > 0) {
      systemPrompt += `

8. 特别注意用户的润色要求：${requirement.trim()}`;
    }

    const userInput: string = `请对以下文本进行润色：\n\n${text}`;
    await this.streamText(systemPrompt, userInput, onChunk);
  }

  async expandText(text: string, requirement: string, onChunk: (chunk: string) => void): Promise<void> {
    let systemPrompt: string = `你是一个专业的文本扩写助手。请对用户提供的文本进行扩写，丰富内容。

要求：
1. 保持原文的核心意思和观点不变
2. 合理扩展内容，增加细节和例子
3. 使文本更加充实、生动、有深度
4. 保持原文的风格和语气
5. 用中文回复
6. 不要输出Markdown格式，只使用纯文本，避免使用标题、列表、加粗、斜体等Markdown语法`;

    if (requirement.trim().length > 0) {
      systemPrompt += `

7. 特别注意用户的扩写要求：${requirement.trim()}`;
    }

    const userInput: string = `请对以下文本进行扩写：\n\n${text}`;
    await this.streamText(systemPrompt, userInput, onChunk);
  }

  async generateTodos(text: string): Promise<string[]> {
    const systemPrompt = `你是一个专业的待办项生成助手。请根据用户提供的文本内容，分析其中需要执行的任务，生成待办项列表。

要求：
1. 仔细阅读文本，识别出需要完成的任务
2. 每个待办项要简洁明了，用动词开头
3. 待办项要切实可行，具有可操作性
4. 输出格式：只返回待办项列表，每个待办项用换行分隔，不要有其他内容
5. 用中文回复
6. 不要输出Markdown格式，只使用纯文本
7. 只生成待办项文本，不需要添加复选框标记`;

    const userInput: string = `请根据以下文本生成待办项：\n\n${text}`;
    const responseText: string = await this.client.chat(
      this.buildMessages(systemPrompt, userInput),
      this.getLongFormChatOptions()
    );
    return responseText.split('\n').map((line: string) => line.trim()).filter((line: string) => line.length > 0);
  }

  async generateStructuredNoteFromTranscript(
    recordingTitle: string,
    transcriptText: string,
    requirement: string = ''
  ): Promise<StructuredNoteDraft> {
    let systemPrompt = `You convert a raw transcript into a clean plain-text note.
Return exactly this format:
TITLE: <short note title>
BODY:
<plain-text note body>

Body requirements:
- keep the note concise and readable
- include a short summary paragraph
- include a "Key Points" section
- include an "Action Items" section when actions are present
- include an "Open Questions" section when uncertainty remains
- do not use markdown tables
- do not wrap the response in code fences`;

    if (requirement.trim().length > 0) {
      systemPrompt += `\n- follow this extra instruction: ${requirement.trim()}`;
    }

    const userInput: string =
      `Recording title: ${recordingTitle}\n` +
      `Transcript:\n${transcriptText.trim()}`;
    const responseText: string = await this.client.chat(
      this.buildMessages(systemPrompt, userInput),
      this.getLongFormChatOptions()
    );
    return this.parseStructuredNoteResponse(responseText, recordingTitle);
  }

  private async streamText(systemPrompt: string, userInput: string, onChunk: (chunk: string) => void): Promise<void> {
    await this.client.streamChat(this.buildMessages(systemPrompt, userInput), {
      onToken: (token: string): void => {
        onChunk(token);
      }
    }, this.getLongFormChatOptions());
  }

  private buildMessages(systemPrompt: string, userInput: string): LLMMessage[] {
    return [
      { role: 'system', content: systemPrompt },
      { role: 'user', content: userInput }
    ];
  }

  private parseStructuredNoteResponse(responseText: string, fallbackTitle: string): StructuredNoteDraft {
    const normalized: string = responseText.replace(/\r/g, '').trim();
    const defaultTitle: string = fallbackTitle.trim().length > 0 ? fallbackTitle.trim() : 'Recording Note';
    if (normalized.length === 0) {
      return {
        title: defaultTitle,
        content: ''
      };
    }

    const titleMatch: RegExpMatchArray | null = normalized.match(/^TITLE:\s*(.+)$/m);
    const bodyIndex: number = normalized.indexOf('BODY:');
    const title: string = titleMatch?.[1]?.trim().length ? titleMatch[1].trim() : defaultTitle;
    const content: string = bodyIndex >= 0
      ? normalized.slice(bodyIndex + 'BODY:'.length).trim()
      : normalized;

    return {
      title,
      content
    };
  }

  private getShortFormChatOptions(): LLMChatOptions {
    return {
      model: AIService.MODEL,
      temperature: 0.7,
      readTimeout: AIService.SHORT_READ_TIMEOUT,
      connectTimeout: AIService.CONNECT_TIMEOUT
    };
  }

  private getLongFormChatOptions(): LLMChatOptions {
    return {
      model: AIService.MODEL,
      temperature: 0.7,
      readTimeout: AIService.LONG_READ_TIMEOUT,
      connectTimeout: AIService.CONNECT_TIMEOUT
    };
  }
}
