import { DeepSeekLLMClient } from './DeepSeekLLMClient';
import { LLMClient } from './LLMClient';

let cachedClient: LLMClient | null = null;

export function getClient(): LLMClient {
  if (cachedClient === null) {
    cachedClient = new DeepSeekLLMClient();
  }
  return cachedClient;
}

export function setClientForTesting(client: LLMClient | null): void {
  cachedClient = client;
}
