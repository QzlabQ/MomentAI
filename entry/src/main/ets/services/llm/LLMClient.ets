export type LLMRole = 'system' | 'user' | 'assistant';

export interface LLMMessage {
  role: LLMRole;
  content: string;
}

export interface LLMChatOptions {
  temperature?: number;
  model?: string;
  endpoint?: string;
  readTimeout?: number;
  connectTimeout?: number;
}

export interface LLMStreamListener {
  onStart?: () => void;
  onToken?: (token: string) => void;
  onComplete?: (fullText: string) => void;
  onError?: (error: Error) => void;
}

export interface LLMClient {
  chat(messages: LLMMessage[], options?: LLMChatOptions): Promise<string>;
  streamChat(messages: LLMMessage[], listener: LLMStreamListener, options?: LLMChatOptions): Promise<void>;
}
