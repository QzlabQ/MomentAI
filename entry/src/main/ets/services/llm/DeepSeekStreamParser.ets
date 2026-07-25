interface DeepSeekStreamDelta {
  content?: string;
}

interface DeepSeekStreamChoice {
  delta?: DeepSeekStreamDelta;
}

interface DeepSeekStreamPayload {
  choices?: DeepSeekStreamChoice[];
}

export class DeepSeekStreamParser {
  private buffer: string = '';
  private fullText: string = '';
  private done: boolean = false;

  append(chunk: string): string[] {
    if (this.done || chunk.length === 0) {
      return [];
    }

    this.buffer += chunk;
    const lines: string[] = this.buffer.split('\n');
    this.buffer = lines.pop() ?? '';

    const tokens: string[] = [];
    for (let index = 0; index < lines.length; index++) {
      const line: string = lines[index].trim();
      const nextTokens: string[] = this.parseLine(line);
      for (let tokenIndex = 0; tokenIndex < nextTokens.length; tokenIndex++) {
        const token: string = nextTokens[tokenIndex];
        this.fullText += token;
        tokens.push(token);
      }
      if (this.done) {
        break;
      }
    }

    return tokens;
  }

  finish(): string[] {
    if (this.done || this.buffer.trim().length === 0) {
      this.buffer = '';
      return [];
    }

    const line: string = this.buffer.trim();
    this.buffer = '';

    const tokens: string[] = this.parseLine(line);
    for (let tokenIndex = 0; tokenIndex < tokens.length; tokenIndex++) {
      const token: string = tokens[tokenIndex];
      this.fullText += token;
    }
    return tokens;
  }

  getFullText(): string {
    return this.fullText;
  }

  isDone(): boolean {
    return this.done;
  }

  private parseLine(line: string): string[] {
    if (line.length === 0 || !line.startsWith('data:')) {
      return [];
    }

    const payloadText: string = line.slice(5).trim();
    if (payloadText.length === 0) {
      return [];
    }

    if (payloadText === '[DONE]') {
      this.done = true;
      return [];
    }

    const payload: DeepSeekStreamPayload = JSON.parse(payloadText) as DeepSeekStreamPayload;
    const choices: DeepSeekStreamChoice[] = payload.choices ?? [];
    const tokens: string[] = [];

    for (let index = 0; index < choices.length; index++) {
      const content: string = choices[index].delta?.content ?? '';
      if (content.length > 0) {
        tokens.push(content);
      }
    }

    return tokens;
  }
}
