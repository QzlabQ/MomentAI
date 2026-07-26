// M3 organization templates + pure prompt assembly.
//
// Isolated from the M2-owned RecordingOrganizer/AIService. We build our own
// prompt here (and call getClient() directly in the service) so the output uses
// a structured, section-tagged format we fully control and can parse
// deterministically — the fixed "TITLE:/BODY:" format in AIService can't carry
// separate decisions / todo suggestions / open questions.

import { LLMMessage } from '../../llm/LLMClient'
import { OrganizationTemplate, OrganizationTemplateId } from '../../../models/RecordingOrganization'

export const ORGANIZATION_TEMPLATES: OrganizationTemplate[] = [
  {
    id: 'meetingMinutes',
    name: '会议纪要',
    description: '整理为会议纪要：概述、讨论要点、决策与待办',
    requirement: '这是一段会议录音。请整理为规范的会议纪要，重点提炼会议的决策事项、明确的待办分工，以及尚未达成一致的开放问题。'
  },
  {
    id: 'ideaDigest',
    name: '灵感整理',
    description: '整理零散想法：主题归类、核心观点与可执行的下一步',
    requirement: '这是一段个人灵感/想法的口述录音。请把零散的想法归类整理，提炼核心观点，并把可以立即执行的想法转化为待办。'
  },
  {
    id: 'callHighlights',
    name: '通话要点',
    description: '整理通话内容：关键信息、约定事项与后续跟进',
    requirement: '这是一段通话录音。请提炼通话中的关键信息与双方约定，明确需要后续跟进的事项，并标注仍需确认的问题。'
  }
]

export function findTemplate(id: OrganizationTemplateId): OrganizationTemplate {
  const found: OrganizationTemplate | undefined = ORGANIZATION_TEMPLATES.find(
    (t: OrganizationTemplate) => t.id === id
  )
  // The template list is closed and every OrganizationTemplateId has an entry;
  // fall back to the first template defensively rather than throwing.
  return found ?? ORGANIZATION_TEMPLATES[0]
}

// Section markers the model must emit. Kept ASCII + uppercase so parsing is
// robust regardless of the CJK body content.
export const SECTION_TITLE: string = 'TITLE:'
export const SECTION_SUMMARY: string = 'SUMMARY:'
export const SECTION_DECISIONS: string = 'DECISIONS:'
export const SECTION_TODOS: string = 'TODOS:'
export const SECTION_QUESTIONS: string = 'QUESTIONS:'

export function buildOrganizationSystemPrompt(template: OrganizationTemplate): string {
  return `你是一个把录音转写整理为结构化笔记的助手。
${template.requirement}

请严格按以下纯文本格式输出，不要使用 Markdown 代码块或表格：
${SECTION_TITLE} <一句话标题>
${SECTION_SUMMARY}
<2-4 句话的摘要>
${SECTION_DECISIONS}
- <决策1>
- <决策2>
${SECTION_TODOS}
- <待办1>
- <待办2>
${SECTION_QUESTIONS}
- <未决问题1>

格式要求：
- 每个小节标题必须独占一行，并与上面给出的英文标记完全一致。
- ${SECTION_DECISIONS}、${SECTION_TODOS}、${SECTION_QUESTIONS} 下每行一个条目，以「- 」开头。
- 待办要以动词开头、可执行；若转写中没有明确待办，该小节写「- 无」。
- 若某个小节没有内容，同样写「- 无」，不要省略小节标题。
- 使用与转写相同的语言（默认中文）。`
}

export function buildOrganizationUserInput(recordingTitle: string, transcriptText: string): string {
  const title: string = recordingTitle.trim().length > 0 ? recordingTitle.trim() : '未命名录音'
  return `录音标题：${title}\n转写内容：\n${transcriptText.trim()}`
}

export function buildOrganizationMessages(
  template: OrganizationTemplate,
  recordingTitle: string,
  transcriptText: string
): LLMMessage[] {
  return [
    { role: 'system', content: buildOrganizationSystemPrompt(template) },
    { role: 'user', content: buildOrganizationUserInput(recordingTitle, transcriptText) }
  ]
}
