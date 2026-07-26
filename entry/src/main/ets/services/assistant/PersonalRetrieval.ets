// Local personal-knowledge retrieval for the M4 assistant.
//
// Pure ArkTS keyword / token-overlap scoring — no embeddings, no native libs.
// Vector retrieval is deliberately deferred to a later milestone; this keeps the
// assistant fully on-device and dependency-free while still letting users ask
// questions like "上周会议决定了什么" or "我说过哪些产品想法" against their own
// notes, todos and recording transcripts.

import { SourceKind } from '../../models/Conversation'

export interface RetrievalDoc {
  kind: SourceKind
  id: string
  title: string
  text: string
  updatedAt: number
}

export interface RetrievalHit {
  doc: RetrievalDoc
  score: number
  snippet: string
}

const CJK_START: number = 0x4e00
const CJK_END: number = 0x9fff

function isAsciiWordChar(code: number): boolean {
  // a-z (already lower-cased) or 0-9
  return (code >= 97 && code <= 122) || (code >= 48 && code <= 57)
}

function isCjkChar(code: number): boolean {
  return code >= CJK_START && code <= CJK_END
}

/**
 * Tokenize into search terms:
 * - ASCII/number words (lower-cased runs)
 * - CJK unigrams AND bigrams of consecutive CJK chars
 *
 * Bigrams matter for Chinese, where whitespace tokenization fails: matching the
 * bigram "会议" is far more precise than the two unigrams "会" and "议".
 */
export function tokenize(text: string): string[] {
  const tokens: string[] = []
  if (!text) {
    return tokens
  }
  const normalized: string = text.toLowerCase()
  const n: number = normalized.length
  let i: number = 0
  while (i < n) {
    const code: number = normalized.charCodeAt(i)
    if (isAsciiWordChar(code)) {
      let word: string = ''
      let j: number = i
      while (j < n && isAsciiWordChar(normalized.charCodeAt(j))) {
        word += normalized[j]
        j++
      }
      tokens.push(word)
      i = j
    } else if (isCjkChar(code)) {
      tokens.push(normalized[i])
      if (i + 1 < n && isCjkChar(normalized.charCodeAt(i + 1))) {
        tokens.push(normalized[i] + normalized[i + 1])
      }
      i++
    } else {
      i++
    }
  }
  return tokens
}

export function uniqueTerms(terms: string[]): string[] {
  const out: string[] = []
  const seen: Set<string> = new Set<string>()
  for (const t of terms) {
    if (!seen.has(t)) {
      seen.add(t)
      out.push(t)
    }
  }
  return out
}

// Common Chinese function words + a few English stopwords. Deliberately excludes
// content-bearing characters (会/议/决/定…) — those are carried by CJK bigrams,
// so dropping the noisy single-char function words sharpens relevance without
// hurting recall.
const STOPWORDS: Set<string> = new Set<string>([
  '的', '了', '着', '过', '是', '在', '我', '你', '他', '她', '它', '们',
  '和', '与', '也', '就', '都', '要', '把', '被', '让', '从', '对', '而',
  '及', '或', '之', '其', '这', '那', '吗', '呢', '啊', '吧', '呀', '哦',
  '嗯', '地', '得', '有', '没', '不', '很', '太', '更', '最', '又', '再',
  '还', '只', '才', '给', '向', '并', '什', '么', '什么', '怎么', '这个',
  '那个', '我们', '你们', '他们', 'the', 'a', 'an', 'of', 'to', 'is', 'in',
  'and', 'it', 'for', 'on'
])

/** Drop stopwords from query terms so common function words don't create noise. */
export function filterQueryTerms(terms: string[]): string[] {
  return uniqueTerms(terms).filter((t: string) => !STOPWORDS.has(t))
}

/**
 * Score a document against the query terms. Weights favour multi-char terms
 * (words / CJK bigrams) over single-char noise, reward title matches, and use a
 * log-dampened term frequency so a single long note can't dominate purely by
 * repetition.
 */
export function scoreDocument(queryTerms: string[], doc: RetrievalDoc): number {
  if (queryTerms.length === 0) {
    return 0
  }
  const titleSet: Set<string> = new Set<string>(tokenize(doc.title))
  const bodyFreq: Map<string, number> = new Map<string, number>()
  const bodyTokens: string[] = tokenize(doc.text)
  for (const t of bodyTokens) {
    bodyFreq.set(t, (bodyFreq.get(t) ?? 0) + 1)
  }

  let score: number = 0
  for (const term of uniqueTerms(queryTerms)) {
    const weight: number = term.length >= 2 ? 2 : 1
    const tf: number = bodyFreq.get(term) ?? 0
    if (tf > 0) {
      score += weight * (1 + Math.log(tf))
    }
    if (titleSet.has(term)) {
      score += weight * 2
    }
  }
  return score
}

/**
 * Build a snippet centred on the first (longest-preferred) matching term so the
 * source preview shows the user *why* the item was retrieved.
 */
export function buildSnippet(text: string, terms: string[], maxLength: number): string {
  const clean: string = text.replace(/\s+/g, ' ').trim()
  if (clean.length <= maxLength) {
    return clean
  }
  const lower: string = clean.toLowerCase()
  const sorted: string[] = uniqueTerms(terms).sort((a: string, b: string) => b.length - a.length)
  let best: number = -1
  for (const t of sorted) {
    const idx: number = lower.indexOf(t)
    if (idx >= 0) {
      best = idx
      break
    }
  }
  if (best < 0) {
    return `${clean.slice(0, maxLength)}…`
  }
  const start: number = Math.max(0, best - Math.floor(maxLength / 3))
  const end: number = Math.min(clean.length, start + maxLength)
  const prefix: string = start > 0 ? '…' : ''
  const suffix: string = end < clean.length ? '…' : ''
  return `${prefix}${clean.slice(start, end).trim()}${suffix}`
}

/**
 * Retrieve the top-K most relevant documents for a query. Ties break toward the
 * most recently updated item so "上周" style questions favour recent material.
 */
export function retrieveTopK(query: string, docs: RetrievalDoc[], k: number): RetrievalHit[] {
  const terms: string[] = filterQueryTerms(tokenize(query))
  if (terms.length === 0) {
    return []
  }
  const hits: RetrievalHit[] = []
  for (const doc of docs) {
    const score: number = scoreDocument(terms, doc)
    if (score > 0) {
      hits.push({ doc, score, snippet: '' })
    }
  }
  hits.sort((a: RetrievalHit, b: RetrievalHit) => {
    if (b.score !== a.score) {
      return b.score - a.score
    }
    return b.doc.updatedAt - a.doc.updatedAt
  })
  const top: RetrievalHit[] = hits.slice(0, Math.max(0, k))
  for (const hit of top) {
    hit.snippet = buildSnippet(hit.doc.text, terms, 160)
  }
  return top
}
