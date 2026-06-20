import { http } from '@kit.NetworkKit'
import { DeepSeekMessage, DeepSeekRequest, DeepSeekResponse, DeepSeekChoice } from '../models/DeepSeek'
import { ApiKeyService } from './ApiKeyService'

export class AIService {
  private static instance: AIService
  private API_URL: string = 'https://api.deepseek.com/chat/completions'
  private MODEL: string = 'deepseek-v4-flash'

  private constructor() {}

  static getInstance(): AIService {
    if (!AIService.instance) {
      AIService.instance = new AIService()
    }
    return AIService.instance
  }

  /**
   * 获取当前生效的 API Key
   * 优先使用用户自定义 Key，未配置时使用默认 Key
   */
  private get API_KEY(): string {
    return ApiKeyService.getInstance().getApiKey()
  }

  async generateAutoTags(title: string, content: string, todoTexts: string[], existingTags: string[]): Promise<string[]> {
    if (!this.API_KEY) {
      throw new Error('请先配置API_KEY')
    }

    // 构建提示词
    const systemPrompt = `你是一个智能标签助手。根据用户提供的笔记内容，建议最合适的标签。

要求：
1. 标签要简洁明了，通常2-4个字
2. 优先使用已有的标签（如果有的话）
3. 标签要能准确反映笔记的主题和内容
4. 返回格式：只返回标签列表，用英文逗号分隔，不要有其他内容
5. 建议3-8个标签，不要太多也不要太少

现有标签列表：${existingTags.length > 0 ? existingTags.join(', ') : '无'}`

    // 构建用户输入
    let userInput = `笔记标题：${title}\n`
    if (content.trim()) {
      userInput += `笔记内容：${content}\n`
    }
    if (todoTexts.length > 0) {
      userInput += `待办项：${todoTexts.join(', ')}\n`
    }
    userInput += '\n请为这篇笔记生成合适的标签。'

    const httpRequest = http.createHttp()
    
    const messages: DeepSeekMessage[] = []
    messages.push(new DeepSeekMessage('system', systemPrompt))
    messages.push(new DeepSeekMessage('user', userInput))

    const requestBody = new DeepSeekRequest(this.MODEL, messages, 0.7)

    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${this.API_KEY}`
      },
      extraData: JSON.stringify(requestBody),
      expectDataType: http.HttpDataType.STRING,
      readTimeout: 60000,
      connectTimeout: 60000
    }

    try {
      const data = await httpRequest.request(this.API_URL, options)
      
      if (data.responseCode === 200) {
        const result = this.parseDeepSeekResponse(data.result as string)
        if (result.choices && result.choices.length > 0) {
          const responseText = result.choices[0].message.content
          // 解析返回的标签列表
          const tags = responseText.split(',').map(tag => tag.trim()).filter(tag => tag.length > 0)
          httpRequest.destroy()
          return tags
        }
      }
      
      httpRequest.destroy()
      throw new Error(`请求失败，状态码: ${data.responseCode}`)
    } catch (error) {
      httpRequest.destroy()
      if (error instanceof Error) {
        throw error
      } else {
        throw new Error(String(error))
      }
    }
  }

  parseDeepSeekResponse(jsonString: string): DeepSeekResponse {
    const jsonObj = JSON.parse(jsonString) as Record<string, Object>
    const response = new DeepSeekResponse()
    
    if (jsonObj['id']) {
      response.id = jsonObj['id'] as string
    }
    if (jsonObj['object']) {
      response.object = jsonObj['object'] as string
    }
    if (jsonObj['created']) {
      response.created = jsonObj['created'] as number
    }
    if (jsonObj['model']) {
      response.model = jsonObj['model'] as string
    }
    if (jsonObj['choices']) {
      const choicesArray = jsonObj['choices'] as Record<string, Object>[]
      response.choices = choicesArray.map((choiceObj: Record<string, Object>) => {
        const choice = new DeepSeekChoice()
        if (choiceObj['index']) {
          choice.index = choiceObj['index'] as number
        }
        if (choiceObj['finish_reason']) {
          choice.finish_reason = choiceObj['finish_reason'] as string
        }
        if (choiceObj['message']) {
          const messageObj = choiceObj['message'] as Record<string, string>
          choice.message = new DeepSeekMessage(messageObj['role'] || '', messageObj['content'] || '')
        }
        return choice
      })
    }
    
    return response
  }

  async summarizeText(text: string, onChunk: (chunk: string) => void): Promise<void> {
    if (!this.API_KEY) {
      throw new Error('请先配置API_KEY')
    }

    const systemPrompt = `你是一个专业的文本总结助手。请根据用户提供的文本，生成简洁、准确、全面的总结。

要求：
1. 总结要涵盖文本的主要内容和关键信息
2. 语言要简洁明了，避免冗余
3. 保持原文的核心观点和逻辑
4. 总结的长度适中，通常为原文的1/3到1/5
5. 用中文回复
6. 不要输出Markdown格式，只使用纯文本，避免使用标题、列表、加粗、斜体等Markdown语法`

    const userInput = `请对以下文本进行总结：\n\n${text}`

    await this.request(systemPrompt, userInput, onChunk)
  }

  async polishText(text: string, requirement: string, onChunk: (chunk: string) => void): Promise<void> {
    if (!this.API_KEY) {
      throw new Error('请先配置API_KEY')
    }

    let systemPrompt = `你是一个专业的文本润色助手。请对用户提供的文本进行润色优化。

要求：
1. 保持原文的核心意思和观点不变
2. 优化语言表达，使文本更加通顺、流畅、优美
3. 修正语法错误和用词不当
4. 提升文本的可读性和专业性
5. 根据文本的语境选择合适的风格
6. 用中文回复
7. 不要输出Markdown格式，只使用纯文本，避免使用标题、列表、加粗、斜体等Markdown语法`

    // 如果有自定义润色要求，将其添加到提示词中
    if (requirement.trim() !== '') {
      systemPrompt += `

8. 特别注意用户的润色要求：${requirement.trim()}`
    }

    const userInput = `请对以下文本进行润色：\n\n${text}`

    await this.request(systemPrompt, userInput, onChunk)
  }

  async expandText(text: string, requirement: string, onChunk: (chunk: string) => void): Promise<void> {
    if (!this.API_KEY) {
      throw new Error('请先配置API_KEY')
    }

    let systemPrompt = `你是一个专业的文本扩写助手。请对用户提供的文本进行扩写，丰富内容。

要求：
1. 保持原文的核心意思和观点不变
2. 合理扩展内容，增加细节和例子
3. 使文本更加充实、生动、有深度
4. 保持原文的风格和语气
5. 用中文回复
6. 不要输出Markdown格式，只使用纯文本，避免使用标题、列表、加粗、斜体等Markdown语法`

    // 如果有自定义扩写要求，将其添加到提示词中
    if (requirement.trim() !== '') {
      systemPrompt += `

7. 特别注意用户的扩写要求：${requirement.trim()}`
    }

    const userInput = `请对以下文本进行扩写：\n\n${text}`

    await this.request(systemPrompt, userInput, onChunk)
  }

  async generateTodos(text: string): Promise<string[]> {
    if (!this.API_KEY) {
      throw new Error('请先配置API_KEY')
    }

    const systemPrompt = `你是一个专业的待办项生成助手。请根据用户提供的文本内容，分析其中需要执行的任务，生成待办项列表。

要求：
1. 仔细阅读文本，识别出需要完成的任务
2. 每个待办项要简洁明了，用动词开头
3. 待办项要切实可行，具有可操作性
4. 输出格式：只返回待办项列表，每个待办项用换行分隔，不要有其他内容
5. 用中文回复
6. 不要输出Markdown格式，只使用纯文本
7. 只生成待办项文本，不需要添加复选框标记`

    const userInput = `请根据以下文本生成待办项：\n\n${text}`

    const httpRequest = http.createHttp()
    
    const messages: DeepSeekMessage[] = []
    messages.push(new DeepSeekMessage('system', systemPrompt))
    messages.push(new DeepSeekMessage('user', userInput))

    const requestBody = new DeepSeekRequest(this.MODEL, messages, 0.7, false)

    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${this.API_KEY}`
      },
      extraData: JSON.stringify(requestBody),
      expectDataType: http.HttpDataType.STRING,
      readTimeout: 120000,
      connectTimeout: 60000
    }

    try {
      const data = await httpRequest.request(this.API_URL, options)
      
      if (data.responseCode === 200) {
        const result = this.parseDeepSeekResponse(data.result as string)
        if (result.choices && result.choices.length > 0) {
          const responseText = result.choices[0].message.content
          const todos = responseText.split('\n').map(line => line.trim()).filter(line => line.length > 0)
          httpRequest.destroy()
          return todos
        }
      }
      
      httpRequest.destroy()
      throw new Error(`请求失败，状态码: ${data.responseCode}`)
    } catch (error) {
      httpRequest.destroy()
      if (error instanceof Error) {
        throw error
      } else {
        throw new Error(String(error))
      }
    }
  }

  private async request(systemPrompt: string, userInput: string, onChunk: (chunk: string) => void): Promise<void> {
    const httpRequest = http.createHttp()
    
    const messages: DeepSeekMessage[] = []
    messages.push(new DeepSeekMessage('system', systemPrompt))
    messages.push(new DeepSeekMessage('user', userInput))

    const requestBody = new DeepSeekRequest(this.MODEL, messages, 0.7, false)

    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${this.API_KEY}`
      },
      extraData: JSON.stringify(requestBody),
      expectDataType: http.HttpDataType.STRING,
      readTimeout: 120000,
      connectTimeout: 60000
    }

    try {
      const data = await httpRequest.request(this.API_URL, options)
      
      if (data.responseCode === 200) {
        const result = this.parseDeepSeekResponse(data.result as string)
        if (result.choices && result.choices.length > 0) {
          const responseText = result.choices[0].message.content
          onChunk(responseText)
        }
      } else {
        throw new Error(`请求失败，状态码: ${data.responseCode}`)
      }
    } catch (error) {
      if (error instanceof Error) {
        throw error
      } else {
        throw new Error(String(error))
      }
    } finally {
      httpRequest.destroy()
    }
  }
}
