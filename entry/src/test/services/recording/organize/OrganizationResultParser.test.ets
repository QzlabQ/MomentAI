import { describe, it, expect } from '@ohos/hypium';
import {
  buildNoteBody,
  ParsedOrganization,
  parseOrganizationResponse
} from '../../../../main/ets/services/recording/organize/OrganizationResultParser';

const SAMPLE: string = [
  'TITLE: 产品周会纪要',
  'SUMMARY:',
  '本次会议讨论了下一个版本的发布计划。',
  '团队确认了主要方向。',
  'DECISIONS:',
  '- 下周五发布 v2.0',
  '- 由张三负责回归测试',
  'TODOS:',
  '- 编写发布说明',
  '- 通知客服团队',
  'QUESTIONS:',
  '- 是否需要灰度发布'
].join('\n');

export default function organizationResultParserTest() {
  describe('OrganizationResultParser', () => {
    it('parses all sections from a well-formed response', 0, () => {
      const parsed: ParsedOrganization = parseOrganizationResponse(SAMPLE, '录音1');
      expect(parsed.title).assertEqual('产品周会纪要');
      expect(parsed.summary.includes('发布计划')).assertTrue();
      expect(parsed.summary.includes('主要方向')).assertTrue();
      expect(parsed.decisions.length).assertEqual(2);
      expect(parsed.decisions[0]).assertEqual('下周五发布 v2.0');
      expect(parsed.todos.length).assertEqual(2);
      expect(parsed.todos[1]).assertEqual('通知客服团队');
      expect(parsed.openQuestions.length).assertEqual(1);
    });

    it('falls back to the recording title when TITLE is missing', 0, () => {
      const parsed: ParsedOrganization = parseOrganizationResponse('SUMMARY:\n只有摘要', '我的录音');
      expect(parsed.title).assertEqual('我的录音');
      expect(parsed.summary).assertEqual('只有摘要');
    });

    it('treats 无 placeholders as empty sections', 0, () => {
      const text: string = [
        'TITLE: 空整理',
        'SUMMARY:',
        '简短摘要',
        'DECISIONS:',
        '- 无',
        'TODOS:',
        '- 无',
        'QUESTIONS:',
        '- 无'
      ].join('\n');
      const parsed: ParsedOrganization = parseOrganizationResponse(text, 'r');
      expect(parsed.decisions.length).assertEqual(0);
      expect(parsed.todos.length).assertEqual(0);
      expect(parsed.openQuestions.length).assertEqual(0);
    });

    it('strips varied bullet shapes', 0, () => {
      const text: string = [
        'TITLE: t',
        'TODOS:',
        '* 用星号',
        '1. 用数字',
        '• 用圆点'
      ].join('\n');
      const parsed: ParsedOrganization = parseOrganizationResponse(text, 'r');
      expect(parsed.todos.length).assertEqual(3);
      expect(parsed.todos[0]).assertEqual('用星号');
      expect(parsed.todos[1]).assertEqual('用数字');
      expect(parsed.todos[2]).assertEqual('用圆点');
    });

    it('returns an empty structure with fallback title on empty input', 0, () => {
      const parsed: ParsedOrganization = parseOrganizationResponse('   ', '备用');
      expect(parsed.title).assertEqual('备用');
      expect(parsed.summary).assertEqual('');
      expect(parsed.todos.length).assertEqual(0);
    });

    it('builds a note body that omits empty sections', 0, () => {
      const parsed: ParsedOrganization = {
        title: 't',
        summary: '摘要内容',
        decisions: ['决策A'],
        todos: [],
        openQuestions: []
      };
      const body: string = buildNoteBody(parsed);
      expect(body.includes('摘要')).assertTrue();
      expect(body.includes('决策')).assertTrue();
      expect(body.includes('待办建议')).assertFalse();
      expect(body.includes('未决问题')).assertFalse();
    });
  });
}
