import { RetrievedSource } from '../../models/Conversation'

export interface AssistantSourceRouteTarget {
  url: string
  params: Record<string, Object>
}

interface NoteRouteParams extends Record<string, Object> {
  noteId: Object
}

interface TodoRouteParams extends Record<string, Object> {
  todoId: Object
}

interface RecordingRouteParams extends Record<string, Object> {
  recordingId: Object
}

export function resolveAssistantSourceRoute(source: RetrievedSource): AssistantSourceRouteTarget {
  if (source.kind === 'note') {
    const params: NoteRouteParams = {
      noteId: source.id as Object
    }
    const target: AssistantSourceRouteTarget = {
      url: 'pages/NoteEdit',
      params
    }
    return target
  }

  if (source.kind === 'todo') {
    const params: TodoRouteParams = {
      todoId: source.id as Object
    }
    const target: AssistantSourceRouteTarget = {
      url: 'pages/TodoEdit',
      params
    }
    return target
  }

  const params: RecordingRouteParams = {
    recordingId: source.id as Object
  }
  const target: AssistantSourceRouteTarget = {
    url: 'pages/RecordingDetailPage',
    params
  }
  return target
}
