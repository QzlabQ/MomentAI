export class DeepSeekMessage {
  role: string
  content: string

  constructor(role: string, content: string) {
    this.role = role
    this.content = content
  }
}

export class DeepSeekChoice {
  index: number
  message: DeepSeekMessage
  finish_reason: string

  constructor(index: number = 0, message: DeepSeekMessage = new DeepSeekMessage('', ''), finish_reason: string = '') {
    this.index = index
    this.message = message
    this.finish_reason = finish_reason
  }
}

export class DeepSeekUsage {
  prompt_tokens: number
  completion_tokens: number
  total_tokens: number

  constructor(prompt_tokens: number = 0, completion_tokens: number = 0, total_tokens: number = 0) {
    this.prompt_tokens = prompt_tokens
    this.completion_tokens = completion_tokens
    this.total_tokens = total_tokens
  }
}

export class DeepSeekResponse {
  id: string
  object: string
  created: number
  model: string
  choices: DeepSeekChoice[]
  usage: DeepSeekUsage

  constructor(id: string = '', object: string = '', created: number = 0, model: string = '', choices: DeepSeekChoice[] = [], usage: DeepSeekUsage = new DeepSeekUsage()) {
    this.id = id
    this.object = object
    this.created = created
    this.model = model
    this.choices = choices
    this.usage = usage
  }
}

export class DeepSeekRequest {
  model: string
  messages: DeepSeekMessage[]
  temperature: number
  stream?: boolean

  constructor(model: string, messages: DeepSeekMessage[], temperature: number = 0.7, stream: boolean = false) {
    this.model = model
    this.messages = messages
    this.temperature = temperature
    this.stream = stream
  }
}
