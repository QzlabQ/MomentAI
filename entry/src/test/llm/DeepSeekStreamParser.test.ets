import { describe, it, expect } from '@ohos/hypium';
import { DeepSeekStreamParser } from '../../main/ets/services/llm/DeepSeekStreamParser';

export default function deepSeekStreamParserTest() {
  describe('DeepSeekStreamParser', () => {
    it('collects streamed delta content in order', 0, () => {
      const parser = new DeepSeekStreamParser();

      const firstTokens: string[] = parser.append('data: {"choices":[{"delta":{"content":"你"}}]}\n');
      const secondTokens: string[] = parser.append('data: {"choices":[{"delta":{"content":"好"}}]}\n');
      const thirdTokens: string[] = parser.append('data: {"choices":[{"delta":{"content":"呀"}}]}\n');

      expect(firstTokens.length).assertEqual(1);
      expect(firstTokens[0]).assertEqual('你');
      expect(secondTokens.length).assertEqual(1);
      expect(secondTokens[0]).assertEqual('好');
      expect(thirdTokens.length).assertEqual(1);
      expect(thirdTokens[0]).assertEqual('呀');
      expect(parser.getFullText()).assertEqual('你好呀');
      expect(parser.isDone()).assertEqual(false);
    });

    it('ignores empty deltas and stops on done marker', 0, () => {
      const parser = new DeepSeekStreamParser();

      const emptyTokens: string[] = parser.append('data: {"choices":[{"delta":{}}]}\n');
      const blankTokens: string[] = parser.append('data: {"choices":[{"delta":{"content":""}}]}\n');
      const realTokens: string[] = parser.append('data: {"choices":[{"delta":{"content":"完成"}}]}\n');
      const doneTokens: string[] = parser.append('data: [DONE]\n');
      const trailingTokens: string[] = parser.append('data: {"choices":[{"delta":{"content":"忽略"}}]}\n');

      expect(emptyTokens.length).assertEqual(0);
      expect(blankTokens.length).assertEqual(0);
      expect(realTokens.length).assertEqual(1);
      expect(realTokens[0]).assertEqual('完成');
      expect(doneTokens.length).assertEqual(0);
      expect(trailingTokens.length).assertEqual(0);
      expect(parser.getFullText()).assertEqual('完成');
      expect(parser.isDone()).assertEqual(true);
    });

    it('buffers split chunks until a full data line is available', 0, () => {
      const parser = new DeepSeekStreamParser();

      const firstTokens: string[] = parser.append('data: {"cho');
      const secondTokens: string[] = parser.append('ices":[{"delta":{"content":"分"}}]}\n');

      expect(firstTokens.length).assertEqual(0);
      expect(secondTokens.length).assertEqual(1);
      expect(secondTokens[0]).assertEqual('分');
      expect(parser.getFullText()).assertEqual('分');
    });

    it('processes the final buffered line on finish without trailing newline', 0, () => {
      const parser = new DeepSeekStreamParser();

      const bufferedTokens: string[] = parser.append('data: {"choices":[{"delta":{"content":"尾"}}]}');
      const finishedTokens: string[] = parser.finish();

      expect(bufferedTokens.length).assertEqual(0);
      expect(finishedTokens.length).assertEqual(1);
      expect(finishedTokens[0]).assertEqual('尾');
      expect(parser.getFullText()).assertEqual('尾');
    });
  });
}
