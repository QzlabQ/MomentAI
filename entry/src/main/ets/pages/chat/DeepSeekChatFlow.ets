import { getClient } from '../../services/llm/LLMFactory';
import { LLMClient, LLMMessage } from '../../services/llm/LLMClient';

export interface DeepSeekChatFlowCallbacks {
  onStart?: () => void;
  onToken?: (token: string) => void;
  onComplete?: () => void;
  onError?: (message: string) => void;
}

interface MessageLikeError {
  message?: string;
}

export class DeepSeekChatFlow {
  private readonly client: LLMClient;

  constructor(client: LLMClient = getClient()) {
    this.client = client;
  }

  async sendMessage(
    inputText: string,
    systemPrompt: string,
    callbacks: DeepSeekChatFlowCallbacks
  ): Promise<void> {
    const trimmedInput: string = inputText.trim();

    if (trimmedInput.length === 0) {
      return;
    }

    const messages: LLMMessage[] = [];
    if (systemPrompt.trim().length > 0) {
      messages.push({
        role: 'system',
        content: systemPrompt
      });
    }
    messages.push({
      role: 'user',
      content: trimmedInput
    });

    let didHandleError: boolean = false;

    try {
      await this.client.streamChat(messages, {
        onStart: (): void => {
          callbacks.onStart?.();
        },
        onToken: (token: string): void => {
          callbacks.onToken?.(token);
        },
        onComplete: (): void => {
          callbacks.onComplete?.();
        },
        onError: (error: Error): void => {
          didHandleError = true;
          callbacks.onError?.(this.toMessage(error));
        }
      });
    } catch (error) {
      if (!didHandleError) {
        callbacks.onError?.(this.toMessage(error));
      }
    }
  }

  private toMessage(error: Object): string {
    if (error instanceof Error) {
      return error.message;
    }
    const errorWithMessage: MessageLikeError = error as MessageLikeError;
    if (typeof errorWithMessage.message === 'string') {
      return errorWithMessage.message;
    }
    return String(error);
  }
}
