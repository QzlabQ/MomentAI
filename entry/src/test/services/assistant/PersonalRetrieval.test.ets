import { describe, it, expect } from '@ohos/hypium';
import {
  buildSnippet,
  RetrievalDoc,
  RetrievalHit,
  retrieveTopK,
  scoreDocument,
  tokenize,
  uniqueTerms
} from '../../../main/ets/services/assistant/PersonalRetrieval';

function doc(id: string, title: string, text: string, updatedAt: number): RetrievalDoc {
  return { kind: 'note', id, title, text, updatedAt };
}

export default function personalRetrievalTest() {
  describe('PersonalRetrieval', () => {
    it('tokenizes ascii words and cjk unigrams plus bigrams', 0, () => {
      const tokens: string[] = tokenize('Hello 会议');
      expect(tokens.includes('hello')).assertTrue();
      expect(tokens.includes('会')).assertTrue();
      expect(tokens.includes('议')).assertTrue();
      expect(tokens.includes('会议')).assertTrue();
    });

    it('dedupes terms while preserving order', 0, () => {
      const terms: string[] = uniqueTerms(['a', 'b', 'a', 'c', 'b']);
      expect(terms.length).assertEqual(3);
      expect(terms[0]).assertEqual('a');
      expect(terms[1]).assertEqual('b');
      expect(terms[2]).assertEqual('c');
    });

    it('scores documents matching the query terms above zero', 0, () => {
      const terms: string[] = tokenize('会议决定');
      const matching: number = scoreDocument(terms, doc('1', '周会', '本次会议决定发布新版本', 10));
      const unrelated: number = scoreDocument(terms, doc('2', '午餐', '今天吃了拉面', 10));
      expect(matching > 0).assertTrue();
      expect(unrelated).assertEqual(0);
    });

    it('gives title matches extra weight', 0, () => {
      const terms: string[] = tokenize('产品');
      const titleHit: number = scoreDocument(terms, doc('1', '产品想法', '一些内容', 10));
      const bodyOnly: number = scoreDocument(terms, doc('2', '随记', '产品', 10));
      expect(titleHit > bodyOnly).assertTrue();
    });

    it('ranks the more relevant document first', 0, () => {
      const docs: RetrievalDoc[] = [
        doc('a', '午餐', '今天吃了拉面', 100),
        doc('b', '周会纪要', '会议决定下周发布产品', 50),
        doc('c', '产品想法', '关于会议和产品的更多会议想法', 40)
      ];
      const hits: RetrievalHit[] = retrieveTopK('会议决定了什么', docs, 5);
      expect(hits.length > 0).assertTrue();
      expect(hits[0].doc.id === 'b' || hits[0].doc.id === 'c').assertTrue();
      // Unrelated lunch note must not be retrieved at all.
      const ids: string[] = hits.map((h: RetrievalHit) => h.doc.id);
      expect(ids.includes('a')).assertFalse();
    });

    it('returns no hits for an empty query', 0, () => {
      const hits: RetrievalHit[] = retrieveTopK('   ', [doc('a', 't', 'body', 1)], 5);
      expect(hits.length).assertEqual(0);
    });

    it('caps results to k', 0, () => {
      const docs: RetrievalDoc[] = [];
      for (let i = 0; i < 8; i++) {
        docs.push(doc(`d${i}`, '会议', '会议记录会议内容', i));
      }
      const hits: RetrievalHit[] = retrieveTopK('会议', docs, 3);
      expect(hits.length).assertEqual(3);
    });

    it('builds a snippet centred on the matched term', 0, () => {
      const terms: string[] = tokenize('发布');
      const longText: string =
        '这是一段很长的前置内容用来占位占位占位占位占位占位占位占位占位占位' +
        '我们决定发布新版本' +
        '后面还有一些补充说明补充说明补充说明补充说明补充说明补充说明';
      const snippet: string = buildSnippet(longText, terms, 40);
      expect(snippet.includes('发布')).assertTrue();
      expect(snippet.length <= 44).assertTrue();
    });
  });
}
