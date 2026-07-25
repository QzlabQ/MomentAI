import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { ApiKeyService } from '../ApiKeyService';
import { DeepSeekStreamParser } from './DeepSeekStreamParser';
import { LLMChatOptions, LLMClient, LLMMessage, LLMStreamListener } from './LLMClient';

interface DeepSeekRequestBody {
  model: string;
  messages: LLMMessage[];
  temperature: number;
  stream: boolean;
}

export interface DeepSeekRequestContext {
  endpoint: string;
  apiKey: string;
  body: string;
  readTimeout: number;
  connectTimeout: number;
}

export interface DeepSeekStreamRequestHandlers {
  onData: (chunk: string) => void;
  onEnd: () => void;
}

export interface DeepSeekLLMClientDeps {
  apiKey?: string;
  getApiKey?: () => string;
  endpoint?: string;
  model?: string;
  sendJsonRequest?: (request: DeepSeekRequestContext) => Promise<string>;
  sendStreamRequest?: (request: DeepSeekRequestContext, handlers: DeepSeekStreamRequestHandlers) => Promise<void>;
}

interface DeepSeekResponseMessage {
  content?: string;
}

interface DeepSeekResponseChoice {
  message?: DeepSeekResponseMessage;
}

interface DeepSeekResponseBody {
  choices?: DeepSeekResponseChoice[];
}

export class DeepSeekLLMClient implements LLMClient {
  private static readonly DEFAULT_ENDPOINT: string = 'https://api.deepseek.com/chat/completions';
  private static readonly DEFAULT_MODEL: string = 'deepseek-v4-flash';
  private static readonly DEFAULT_TEMPERATURE: number = 0.7;
  private static readonly DEFAULT_READ_TIMEOUT: number = 60000;
  private static readonly DEFAULT_CONNECT_TIMEOUT: number = 60000;

  private readonly getApiKeyValue: () => string;
  private readonly endpointValue: string;
  private readonly modelValue: string;
  private readonly sendJsonRequestImpl: (request: DeepSeekRequestContext) => Promise<string>;
  private readonly sendStreamRequestImpl: (request: DeepSeekRequestContext, handlers: DeepSeekStreamRequestHandlers) => Promise<void>;

  constructor(deps?: DeepSeekLLMClientDeps) {
    this.getApiKeyValue = deps?.getApiKey ?? (() => {
      return deps?.apiKey ?? ApiKeyService.getInstance().getApiKey();
    });
    this.endpointValue = deps?.endpoint ?? DeepSeekLLMClient.DEFAULT_ENDPOINT;
    this.modelValue = deps?.model ?? DeepSeekLLMClient.DEFAULT_MODEL;
    this.sendJsonRequestImpl = deps?.sendJsonRequest ?? ((request: DeepSeekRequestContext): Promise<string> => {
      return this.sendJsonRequest(request);
    });
    this.sendStreamRequestImpl = deps?.sendStreamRequest ?? ((
      request: DeepSeekRequestContext,
      handlers: DeepSeekStreamRequestHandlers
    ): Promise<void> => {
      return this.sendStreamRequest(request, handlers);
    });
  }

  async chat(messages: LLMMessage[], options?: LLMChatOptions): Promise<string> {
    const request: DeepSeekRequestContext = this.buildRequest(messages, false, options);
    const responseText: string = await this.sendJsonRequestImpl(request);
    return this.parseChatResponse(responseText);
  }

  async streamChat(messages: LLMMessage[], listener: LLMStreamListener, options?: LLMChatOptions): Promise<void> {
    try {
      const request: DeepSeekRequestContext = this.buildRequest(messages, true, options);
      const parser: DeepSeekStreamParser = new DeepSeekStreamParser();

      listener.onStart?.();

      await this.sendStreamRequestImpl(request, {
        onData: (chunk: string): void => {
          const tokens: string[] = parser.append(chunk);
          for (let index = 0; index < tokens.length; index++) {
            listener.onToken?.(tokens[index]);
          }
        },
        onEnd: (): void => {
          const trailingTokens: string[] = parser.finish();
          for (let index = 0; index < trailingTokens.length; index++) {
            listener.onToken?.(trailingTokens[index]);
          }
          listener.onComplete?.(parser.getFullText());
        }
      });
    } catch (error) {
      const resolvedError: Error = this.toError(error);
      listener.onError?.(resolvedError);
      throw resolvedError;
    }
  }

  private buildRequest(messages: LLMMessage[], stream: boolean, options?: LLMChatOptions): DeepSeekRequestContext {
    const apiKey: string = this.requireApiKey();
    const body: DeepSeekRequestBody = {
      model: options?.model ?? this.modelValue,
      messages,
      temperature: options?.temperature ?? DeepSeekLLMClient.DEFAULT_TEMPERATURE,
      stream
    };

    return {
      endpoint: options?.endpoint ?? this.endpointValue,
      apiKey,
      body: JSON.stringify(body),
      readTimeout: options?.readTimeout ?? DeepSeekLLMClient.DEFAULT_READ_TIMEOUT,
      connectTimeout: options?.connectTimeout ?? DeepSeekLLMClient.DEFAULT_CONNECT_TIMEOUT
    };
  }

  private requireApiKey(): string {
    const apiKey: string = this.getApiKeyValue();
    if (!apiKey || apiKey.trim().length === 0) {
      throw new Error('请先配置API_KEY');
    }
    return apiKey;
  }

  private parseChatResponse(responseText: string): string {
    const body: DeepSeekResponseBody = JSON.parse(responseText) as DeepSeekResponseBody;
    const firstChoice: DeepSeekResponseChoice | undefined = body.choices?.[0];
    return firstChoice?.message?.content ?? '';
  }

  private async sendJsonRequest(request: DeepSeekRequestContext): Promise<string> {
    const httpRequest: http.HttpRequest = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${request.apiKey}`
      },
      extraData: request.body,
      expectDataType: http.HttpDataType.STRING,
      readTimeout: request.readTimeout,
      connectTimeout: request.connectTimeout
    };

    try {
      const response: http.HttpResponse = await httpRequest.request(request.endpoint, options);
      if (response.responseCode !== 200) {
        throw new Error(`请求失败，状态码: ${response.responseCode}`);
      }
      return response.result as string;
    } finally {
      httpRequest.destroy();
    }
  }

  private async sendStreamRequest(request: DeepSeekRequestContext, handlers: DeepSeekStreamRequestHandlers): Promise<void> {
    const httpRequest: http.HttpRequest = http.createHttp();
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${request.apiKey}`
      },
      extraData: request.body,
      readTimeout: request.readTimeout,
      connectTimeout: request.connectTimeout
    };

    const onDataReceive = (buffer: ArrayBuffer): void => {
      const chunk: string = decoder.decodeToString(new Uint8Array(buffer));
      handlers.onData(chunk);
    };
    const onDataEnd = (): void => {
      handlers.onEnd();
      completeResolve();
    };

    let completeResolve: () => void = () => {};
    let completeReject: (error: Error) => void = (_error: Error) => {};

    httpRequest.on('dataReceive', onDataReceive);
    httpRequest.on('dataEnd', onDataEnd);

    try {
      await new Promise<void>((resolve: () => void, reject: (reason?: Object) => void) => {
        let settled: boolean = false;
        completeResolve = (): void => {
          if (settled) {
            return;
          }
          settled = true;
          resolve();
        };
        completeReject = (error: Error): void => {
          if (settled) {
            return;
          }
          settled = true;
          reject(error);
        };

        this.requestStream(httpRequest, request.endpoint, options, completeReject);
      });
    } finally {
      httpRequest.off('dataReceive', onDataReceive);
      httpRequest.off('dataEnd', onDataEnd);
      httpRequest.destroy();
    }
  }

  private async requestStream(
    httpRequest: http.HttpRequest,
    endpoint: string,
    options: http.HttpRequestOptions,
    reject: (error: Error) => void
  ): Promise<void> {
    try {
      const responseCode: number = await httpRequest.requestInStream(endpoint, options);
      if (responseCode !== 200) {
        reject(new Error(`请求失败，状态码: ${responseCode}`));
      }
    } catch (error) {
      reject(this.toError(error));
    }
  }

  private toError(error: Object): Error {
    if (error instanceof Error) {
      return error;
    }
    return new Error(String(error));
  }
}
