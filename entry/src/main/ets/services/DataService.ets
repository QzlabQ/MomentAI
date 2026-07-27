import { Note, Todo, TodoStatus, RepeatType, RepeatConfig } from '../models/Note'
import { preferences } from '@kit.ArkData'
import { BusinessError } from '@kit.BasicServicesKit'
import { UIUtils } from '@kit.ArkUI'
import { reminderAgentManager } from '@kit.BackgroundTasksKit'
import { notificationManager } from '@kit.NotificationKit'
import { ThemeType } from '../theme/Theme'
import { createInMemoryRecordingRepository, RecordingRepository } from './recording/RecordingRepository'
import { RecordingRecoveryService } from './recording/RecordingRecoveryService'
import { createRecordingRepository } from './recording/RecordingRepositoryFactory'

const PREFERENCES_NAME = 'moment_data'
const KEY_NOTES = 'notes'
const KEY_TODOS = 'todos'
const KEY_TAGS = 'tags'
const KEY_INITIALIZED = 'initialized'
const KEY_CURRENT_TAB = 'current_tab'
const KEY_THEME = 'theme'

const PREDEFINED_TAGS = ['工作', '学习', '生活', '重要', '随笔']

interface RawNote {
  id: string
  title: string
  content: string
  images: string[]
  tags: string[]
  createdAt: number
  updatedAt: number
  isDeleted: boolean
  deletedAt?: number
  isFavorite?: boolean
  background?: string
}

interface RawTodo {
  id: string
  title: string
  description: string
  status: string
  dueDate?: number
  repeatConfig?: RawRepeatConfig
  createdAt: number
  updatedAt: number
  isDeleted: boolean
  deletedAt?: number
  reminderId?: number
  enableReminder?: boolean
}

interface RawRepeatConfig {
  type: string
  dayOfWeek?: number
  dayOfMonth?: number
  month?: number
  dueDayOfMonth?: number
  dueMonth?: number
}

export class DataService {
  private static instance: DataService
  private dataPreferences: preferences.Preferences | null = null
  private recordingRepository: RecordingRepository = createInMemoryRecordingRepository()

  private constructor() {}

  static getInstance(): DataService {
    if (!DataService.instance) {
      DataService.instance = new DataService()
    }
    return DataService.instance
  }

  async init(context: Context): Promise<void> {
    try {
      this.dataPreferences = await preferences.getPreferences(context, PREFERENCES_NAME)
      this.recordingRepository = await createRecordingRepository(context)
      
      // 检查是否已初始化
      const initialized = await this.dataPreferences.get(KEY_INITIALIZED, false) as boolean
      if (!initialized) {
        // 初始化预定义标签
        await this.dataPreferences.put(KEY_TAGS, JSON.stringify(PREDEFINED_TAGS))
        await this.dataPreferences.put(KEY_INITIALIZED, true)
        await this.dataPreferences.flush()
      }

      await this.recoverHistoricalRecordings()
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to init DataService. Code: ${error.code}, message: ${error.message}`)
    }
  }

  private async recoverHistoricalRecordings(): Promise<void> {
    const recoveryService: RecordingRecoveryService = new RecordingRecoveryService(
      this.recordingRepository,
      async (): Promise<Note[]> => this.getNotes()
    )

    try {
      await recoveryService.recover()
    } catch (err) {
      const error: BusinessError = err as BusinessError
      console.error(`Failed to recover historical recordings. Code: ${error.code}, message: ${error.message}`)
    }
  }

  getRecordingRepository(): RecordingRepository {
    return this.recordingRepository
  }

  async getNotes(): Promise<Note[]> {
    if (!this.dataPreferences) return []
    try {
      const notesJson = await this.dataPreferences.get(KEY_NOTES, '[]') as string
      const rawNotes = JSON.parse(notesJson) as RawNote[]
      return rawNotes.filter(raw => !raw.isDeleted).map(raw => UIUtils.makeObserved(this.deserializeNote(raw)))
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to get notes. Code: ${error.code}, message: ${error.message}`)
      return []
    }
  }

  private deserializeNote(raw: RawNote): Note {
    const note = new Note(
      raw.title,
      raw.content,
      [...(raw.images || [])],
      [...(raw.tags || [])]
    )
    note.id = raw.id
    note.createdAt = raw.createdAt
    note.updatedAt = raw.updatedAt
    note.isDeleted = raw.isDeleted || false
    note.deletedAt = raw.deletedAt
    note.isFavorite = raw.isFavorite || false
    note.background = raw.background || ''
    return note
  }

  private serializeNote(note: Note): RawNote {
    return {
      id: note.id,
      title: note.title,
      content: note.content,
      images: note.images,
      tags: note.tags,
      createdAt: note.createdAt,
      updatedAt: note.updatedAt,
      isDeleted: note.isDeleted,
      deletedAt: note.deletedAt,
      isFavorite: note.isFavorite,
      background: note.background
    }
  }

  async saveNote(note: Note): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const notesJson = await this.dataPreferences.get(KEY_NOTES, '[]') as string
      const rawNotes = JSON.parse(notesJson) as RawNote[]
      const existingIndex = rawNotes.findIndex(n => n.id === note.id)
      
      // 确保更新时间戳
      note.updatedAt = Date.now()
      
      const serialized = this.serializeNote(note)
      if (existingIndex >= 0) {
        rawNotes[existingIndex] = serialized
      } else {
        rawNotes.unshift(serialized)
      }
      await this.dataPreferences.put(KEY_NOTES, JSON.stringify(rawNotes))
      await this.dataPreferences.flush()
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to save note. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async getTodos(): Promise<Todo[]> {
    if (!this.dataPreferences) return []
    try {
      const todosJson = await this.dataPreferences.get(KEY_TODOS, '[]') as string
      const rawTodos = JSON.parse(todosJson) as RawTodo[]
      return rawTodos.filter(raw => !raw.isDeleted).map(raw => UIUtils.makeObserved(this.deserializeTodo(raw)))
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to get todos. Code: ${error.code}, message: ${error.message}`)
      return []
    }
  }

  private deserializeTodo(raw: RawTodo): Todo {
    const todo = new Todo(
      raw.title,
      raw.description,
      raw.status as TodoStatus,
      raw.dueDate,
      new RepeatConfig(raw.repeatConfig?.type as RepeatType || RepeatType.NONE)
    )
    todo.id = raw.id
    todo.createdAt = raw.createdAt
    todo.updatedAt = raw.updatedAt
    todo.isDeleted = raw.isDeleted || false
    todo.deletedAt = raw.deletedAt
    todo.reminderId = raw.reminderId
    todo.enableReminder = raw.enableReminder || false
    if (raw.repeatConfig) {
      todo.repeatConfig.dayOfWeek = raw.repeatConfig.dayOfWeek
      todo.repeatConfig.dayOfMonth = raw.repeatConfig.dayOfMonth
      todo.repeatConfig.month = raw.repeatConfig.month
      todo.repeatConfig.dueDayOfMonth = raw.repeatConfig.dueDayOfMonth
      todo.repeatConfig.dueMonth = raw.repeatConfig.dueMonth
    }
    return todo
  }

  private serializeTodo(todo: Todo): RawTodo {
    const raw: RawTodo = {
      id: todo.id,
      title: todo.title,
      description: todo.description,
      status: todo.status as string,
      dueDate: todo.dueDate,
      createdAt: todo.createdAt,
      updatedAt: todo.updatedAt,
      isDeleted: todo.isDeleted,
      deletedAt: todo.deletedAt,
      reminderId: todo.reminderId,
      enableReminder: todo.enableReminder || false
    }
    if (todo.repeatConfig) {
      raw.repeatConfig = {
        type: todo.repeatConfig.type as string
      }
      if (todo.repeatConfig.dayOfWeek !== undefined) {
        raw.repeatConfig.dayOfWeek = todo.repeatConfig.dayOfWeek
      }
      if (todo.repeatConfig.dayOfMonth !== undefined) {
        raw.repeatConfig.dayOfMonth = todo.repeatConfig.dayOfMonth
      }
      if (todo.repeatConfig.month !== undefined) {
        raw.repeatConfig.month = todo.repeatConfig.month
      }
      if (todo.repeatConfig.dueDayOfMonth !== undefined) {
        raw.repeatConfig.dueDayOfMonth = todo.repeatConfig.dueDayOfMonth
      }
      if (todo.repeatConfig.dueMonth !== undefined) {
        raw.repeatConfig.dueMonth = todo.repeatConfig.dueMonth
      }
    }
    return raw
  }

  private cloneRepeatConfig(repeatConfig: RepeatConfig): RepeatConfig {
    const cloned = new RepeatConfig(repeatConfig.type)
    cloned.dayOfWeek = repeatConfig.dayOfWeek
    cloned.dayOfMonth = repeatConfig.dayOfMonth
    cloned.month = repeatConfig.month
    cloned.dueDayOfMonth = repeatConfig.dueDayOfMonth
    cloned.dueMonth = repeatConfig.dueMonth
    return cloned
  }

  private getDaysInMonth(year: number, month: number): number {
    return new Date(year, month + 1, 0).getDate()
  }

  private getNextMonthlyDueDate(currentDate: Date, targetDay: number): Date {
    const nextDate = new Date(currentDate)
    nextDate.setDate(1)
    for (let offset = 1; offset <= 24; offset++) {
      const candidateMonth = currentDate.getMonth() + offset
      const candidate = new Date(currentDate.getFullYear(), candidateMonth, 1, currentDate.getHours(), currentDate.getMinutes(), 0, 0)
      if (targetDay <= this.getDaysInMonth(candidate.getFullYear(), candidate.getMonth())) {
        candidate.setDate(targetDay)
        return candidate
      }
    }
    nextDate.setMonth(currentDate.getMonth() + 1)
    nextDate.setDate(this.getDaysInMonth(nextDate.getFullYear(), nextDate.getMonth()))
    return nextDate
  }

  private getNextYearlyDueDate(currentDate: Date, targetMonth: number, targetDay: number): Date {
    const candidate = new Date(currentDate.getFullYear() + 1, targetMonth - 1, 1, currentDate.getHours(), currentDate.getMinutes(), 0, 0)
    const validDay = Math.min(targetDay, this.getDaysInMonth(candidate.getFullYear(), candidate.getMonth()))
    candidate.setDate(validDay)
    return candidate
  }

  private calculateNextDueDate(todo: Todo): number | undefined {
    if (!todo.dueDate || todo.repeatConfig.type === RepeatType.NONE) {
      return undefined
    }

    const currentDate = new Date(todo.dueDate)
    const nextDate = new Date(currentDate)

    switch (todo.repeatConfig.type) {
      case RepeatType.DAILY:
        nextDate.setDate(nextDate.getDate() + 1)
        return nextDate.getTime()
      case RepeatType.WEEKLY:
        nextDate.setDate(nextDate.getDate() + 7)
        return nextDate.getTime()
      case RepeatType.MONTHLY:
        return this.getNextMonthlyDueDate(currentDate, todo.repeatConfig.dueDayOfMonth ?? currentDate.getDate()).getTime()
      case RepeatType.YEARLY:
        return this.getNextYearlyDueDate(
          currentDate,
          todo.repeatConfig.dueMonth ?? currentDate.getMonth() + 1,
          todo.repeatConfig.dueDayOfMonth ?? currentDate.getDate()
        ).getTime()
      default:
        return undefined
    }
  }

  private async createNextRepeatTodo(completedTodo: Todo, nextDueDateOverride?: number): Promise<Todo | undefined> {
    const nextDueDate = nextDueDateOverride ?? this.calculateNextDueDate(completedTodo)
    if (!nextDueDate) {
      return undefined
    }

    const nextTodo = new Todo(
      completedTodo.title,
      completedTodo.description,
      TodoStatus.PENDING,
      nextDueDate,
      this.cloneRepeatConfig(completedTodo.repeatConfig)
    )
    nextTodo.enableReminder = completedTodo.enableReminder

    if (nextTodo.enableReminder && nextTodo.dueDate && nextTodo.dueDate > Date.now()) {
      nextTodo.reminderId = await this.publishTodoReminder(nextTodo)
    }
    return nextTodo
  }

  async saveTodo(todo: Todo): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const todos = await this.getTodos()
      const existingIndex = todos.findIndex(t => t.id === todo.id)
      if (existingIndex >= 0) {
        // 取消旧的提醒
        if (todos[existingIndex].reminderId) {
          await this.cancelTodoReminder(todos[existingIndex].reminderId!)
        }
        // 创建新的 Todo 对象实例，确保引用更新
        const updatedTodo = new Todo(
          todo.title, 
          todo.description, 
          todo.status, 
          todo.dueDate, 
          todo.repeatConfig
        )
        updatedTodo.id = todo.id
        updatedTodo.createdAt = todo.createdAt
        updatedTodo.updatedAt = Date.now()
        updatedTodo.reminderId = todo.reminderId
        updatedTodo.enableReminder = todo.enableReminder
        todos[existingIndex] = updatedTodo
      } else {
        todos.unshift(todo)
      }
      const rawTodos = todos.map(t => this.serializeTodo(t))
      await this.dataPreferences.put(KEY_TODOS, JSON.stringify(rawTodos))
      await this.dataPreferences.flush()

      // 如果启用了提醒且设置了未来的到期时间，发布系统提醒
      if (todo.enableReminder && todo.dueDate && todo.dueDate > Date.now()) {
        const reminderId = await this.publishTodoReminder(todo)
        if (reminderId) {
          todo.reminderId = reminderId
          const updatedRawTodos = JSON.parse(await this.dataPreferences.get(KEY_TODOS, '[]') as string) as RawTodo[]
          const savedIndex = updatedRawTodos.findIndex(t => t.id === todo.id)
          if (savedIndex >= 0) {
            updatedRawTodos[savedIndex].reminderId = reminderId
            await this.dataPreferences.put(KEY_TODOS, JSON.stringify(updatedRawTodos))
            await this.dataPreferences.flush()
          }
        }
      }
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to save todo. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async deleteTodo(todoId: string): Promise<void> {
    if (!this.dataPreferences) return
    try {
      // 取消提醒
      const todosJson = await this.dataPreferences.get(KEY_TODOS, '[]') as string
      const allRawTodos = JSON.parse(todosJson) as RawTodo[]
      const rawTodo = allRawTodos.find(t => t.id === todoId)
      if (rawTodo?.reminderId) {
        await this.cancelTodoReminder(rawTodo.reminderId)
      }
      const todos = await this.getTodos()
      const filteredTodos = todos.filter(t => t.id !== todoId)
      const rawTodos = filteredTodos.map(t => this.serializeTodo(t))
      await this.dataPreferences.put(KEY_TODOS, JSON.stringify(rawTodos))
      await this.dataPreferences.flush()
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to delete todo. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async updateTodoStatus(todoId: string, status: TodoStatus, nextDueDateOverride?: number): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const todos = await this.getTodos()
      const todo = todos.find(t => t.id === todoId)
      if (todo) {
        if (todo.status === status) {
          return
        }
        if (status === TodoStatus.COMPLETED && todo.reminderId) {
          await this.cancelTodoReminder(todo.reminderId)
          todo.reminderId = undefined
        }
        todo.status = status
        todo.updatedAt = Date.now()
        if (status === TodoStatus.COMPLETED && todo.repeatConfig.type !== RepeatType.NONE) {
          const nextTodo = await this.createNextRepeatTodo(todo, nextDueDateOverride)
          if (nextTodo) {
            todos.unshift(nextTodo)
          }
        }
        const rawTodos = todos.map(t => this.serializeTodo(t))
        await this.dataPreferences.put(KEY_TODOS, JSON.stringify(rawTodos))
        await this.dataPreferences.flush()
      }
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to update todo status. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async getAllTags(): Promise<string[]> {
    if (!this.dataPreferences) return []
    try {
      const tagsJson = await this.dataPreferences.get(KEY_TAGS, '[]') as string
      let tags = JSON.parse(tagsJson) as string[]
      
      // 从笔记中收集标签并合并
      const notes = await this.getNotes()
      const tagSet = new Set<string>(tags)
      
      notes.forEach(note => {
        note.tags.forEach(tag => tagSet.add(tag))
      })
      
      const allTags = Array.from(tagSet).sort()
      
      // 保存合并后的标签
      await this.dataPreferences.put(KEY_TAGS, JSON.stringify(allTags))
      await this.dataPreferences.flush()
      
      return allTags
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to get tags. Code: ${error.code}, message: ${error.message}`)
      return []
    }
  }

  async addTag(tag: string): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const tags = await this.getAllTags()
      if (!tags.includes(tag)) {
        tags.push(tag)
        tags.sort()
        await this.dataPreferences.put(KEY_TAGS, JSON.stringify(tags))
        await this.dataPreferences.flush()
      }
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to add tag. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async deleteTag(tag: string): Promise<void> {
    if (!this.dataPreferences) return
    try {
      // 读取所有笔记（包括回收站中的）
      const notesJson = await this.dataPreferences.get(KEY_NOTES, '[]') as string
      const rawNotes = JSON.parse(notesJson) as RawNote[]
      let notesUpdated = false
      
      for (let i = 0; i < rawNotes.length; i++) {
        const note = rawNotes[i]
        if (note.tags && note.tags.includes(tag)) {
          notesUpdated = true
          rawNotes[i].tags = note.tags.filter(t => t !== tag)
          rawNotes[i].updatedAt = Date.now()
        }
      }
      
      // 更新独立的标签列表
      const currentTags = await this.getAllTags()
      const updatedTags = currentTags.filter(t => t !== tag)
      await this.dataPreferences.put(KEY_TAGS, JSON.stringify(updatedTags))
      
      if (notesUpdated) {
        await this.dataPreferences.put(KEY_NOTES, JSON.stringify(rawNotes))
      }
      
      await this.dataPreferences.flush()
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to delete tag. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async getTrashedNotes(): Promise<Note[]> {
    if (!this.dataPreferences) return []
    try {
      const notesJson = await this.dataPreferences.get(KEY_NOTES, '[]') as string
      const rawNotes = JSON.parse(notesJson) as RawNote[]
      return rawNotes.filter(raw => raw.isDeleted).map(raw => UIUtils.makeObserved(this.deserializeNote(raw)))
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to get trashed notes. Code: ${error.code}, message: ${error.message}`)
      return []
    }
  }

  async getFavoriteNotes(): Promise<Note[]> {
    if (!this.dataPreferences) return []
    try {
      const notesJson = await this.dataPreferences.get(KEY_NOTES, '[]') as string
      const rawNotes = JSON.parse(notesJson) as RawNote[]
      return rawNotes.filter(raw => !raw.isDeleted && raw.isFavorite).map(raw => UIUtils.makeObserved(this.deserializeNote(raw)))
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to get favorite notes. Code: ${error.code}, message: ${error.message}`)
      return []
    }
  }

  async setNoteFavorite(noteId: string, isFavorite: boolean): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const notesJson = await this.dataPreferences.get(KEY_NOTES, '[]') as string
      const rawNotes = JSON.parse(notesJson) as RawNote[]
      const noteIndex = rawNotes.findIndex(n => n.id === noteId)
      if (noteIndex >= 0) {
        rawNotes[noteIndex].isFavorite = isFavorite
        rawNotes[noteIndex].updatedAt = Date.now()
        await this.dataPreferences.put(KEY_NOTES, JSON.stringify(rawNotes))
        await this.dataPreferences.flush()
      }
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to set note favorite. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async setNoteBackground(noteId: string, background: string): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const notesJson = await this.dataPreferences.get(KEY_NOTES, '[]') as string
      const rawNotes = JSON.parse(notesJson) as RawNote[]
      const noteIndex = rawNotes.findIndex(n => n.id === noteId)
      if (noteIndex >= 0) {
        rawNotes[noteIndex].background = background
        rawNotes[noteIndex].updatedAt = Date.now()
        await this.dataPreferences.put(KEY_NOTES, JSON.stringify(rawNotes))
        await this.dataPreferences.flush()
      }
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to set note background. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async getTrashedTodos(): Promise<Todo[]> {
    if (!this.dataPreferences) return []
    try {
      const todosJson = await this.dataPreferences.get(KEY_TODOS, '[]') as string
      const rawTodos = JSON.parse(todosJson) as RawTodo[]
      return rawTodos.filter(raw => raw.isDeleted).map(raw => UIUtils.makeObserved(this.deserializeTodo(raw)))
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to get trashed todos. Code: ${error.code}, message: ${error.message}`)
      return []
    }
  }

  async moveNoteToTrash(noteId: string): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const notesJson = await this.dataPreferences.get(KEY_NOTES, '[]') as string
      const rawNotes = JSON.parse(notesJson) as RawNote[]
      const noteIndex = rawNotes.findIndex(n => n.id === noteId)
      if (noteIndex >= 0) {
        rawNotes[noteIndex].isDeleted = true
        rawNotes[noteIndex].deletedAt = Date.now()
        await this.dataPreferences.put(KEY_NOTES, JSON.stringify(rawNotes))
        await this.dataPreferences.flush()
      }
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to move note to trash. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async moveTodoToTrash(todoId: string): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const todosJson = await this.dataPreferences.get(KEY_TODOS, '[]') as string
      const rawTodos = JSON.parse(todosJson) as RawTodo[]
      const todoIndex = rawTodos.findIndex(t => t.id === todoId)
      if (todoIndex >= 0) {
        // 取消提醒
        if (rawTodos[todoIndex].reminderId) {
          await this.cancelTodoReminder(rawTodos[todoIndex].reminderId!)
        }
        rawTodos[todoIndex].isDeleted = true
        rawTodos[todoIndex].deletedAt = Date.now()
        await this.dataPreferences.put(KEY_TODOS, JSON.stringify(rawTodos))
        await this.dataPreferences.flush()
      }
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to move todo to trash. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async restoreNoteFromTrash(noteId: string): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const notesJson = await this.dataPreferences.get(KEY_NOTES, '[]') as string
      const rawNotes = JSON.parse(notesJson) as RawNote[]
      const noteIndex = rawNotes.findIndex(n => n.id === noteId)
      if (noteIndex >= 0) {
        rawNotes[noteIndex].isDeleted = false
        rawNotes[noteIndex].deletedAt = undefined
        await this.dataPreferences.put(KEY_NOTES, JSON.stringify(rawNotes))
        await this.dataPreferences.flush()
      }
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to restore note from trash. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async restoreTodoFromTrash(todoId: string): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const todosJson = await this.dataPreferences.get(KEY_TODOS, '[]') as string
      const rawTodos = JSON.parse(todosJson) as RawTodo[]
      const todoIndex = rawTodos.findIndex(t => t.id === todoId)
      if (todoIndex >= 0) {
        rawTodos[todoIndex].isDeleted = false
        rawTodos[todoIndex].deletedAt = undefined
        await this.dataPreferences.put(KEY_TODOS, JSON.stringify(rawTodos))
        await this.dataPreferences.flush()
        // 如果到期时间仍在未来，重新发布提醒
        const dueDate = rawTodos[todoIndex].dueDate
        if (dueDate && dueDate > Date.now()) {
          const todo = this.deserializeTodo(rawTodos[todoIndex])
          const reminderId = await this.publishTodoReminder(todo)
          if (reminderId) {
            rawTodos[todoIndex].reminderId = reminderId
            await this.dataPreferences.put(KEY_TODOS, JSON.stringify(rawTodos))
            await this.dataPreferences.flush()
          }
        }
      }
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to restore todo from trash. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async permanentlyDeleteNote(noteId: string): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const notesJson = await this.dataPreferences.get(KEY_NOTES, '[]') as string
      const rawNotes = JSON.parse(notesJson) as RawNote[]
      const filteredNotes = rawNotes.filter(n => n.id !== noteId)
      await this.dataPreferences.put(KEY_NOTES, JSON.stringify(filteredNotes))
      await this.dataPreferences.flush()
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to permanently delete note. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async permanentlyDeleteTodo(todoId: string): Promise<void> {
    if (!this.dataPreferences) return
    try {
      const todosJson = await this.dataPreferences.get(KEY_TODOS, '[]') as string
      const rawTodos = JSON.parse(todosJson) as RawTodo[]
      const rawTodo = rawTodos.find(t => t.id === todoId)
      if (rawTodo?.reminderId) {
        await this.cancelTodoReminder(rawTodo.reminderId)
      }
      const filteredTodos = rawTodos.filter(t => t.id !== todoId)
      await this.dataPreferences.put(KEY_TODOS, JSON.stringify(filteredTodos))
      await this.dataPreferences.flush()
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to permanently delete todo. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async checkNotificationPermission(): Promise<boolean> {
    try {
      return await notificationManager.isNotificationEnabled()
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to check notification permission. Code: ${error.code}, message: ${error.message}`)
      return false
    }
  }

  async publishTodoReminder(todo: Todo): Promise<number | undefined> {
    if (!todo.dueDate || todo.dueDate <= Date.now()) {
      return undefined
    }
    try {
      const dueDate = new Date(todo.dueDate)
      const calendar: reminderAgentManager.ReminderRequestCalendar = {
        reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
        dateTime: {
          year: dueDate.getFullYear(),
          month: dueDate.getMonth() + 1,
          day: dueDate.getDate(),
          hour: dueDate.getHours(),
          minute: dueDate.getMinutes(),
          second: dueDate.getSeconds()
        },
        title: '待办提醒',
        content: todo.title,
        ringDuration: 5,
        slotType: notificationManager.SlotType.SOCIAL_COMMUNICATION
      }
      const reminderId = await reminderAgentManager.publishReminder(calendar)
      return reminderId
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to publish todo reminder. Code: ${error.code}, message: ${error.message}`)
      return undefined
    }
  }

  async cancelTodoReminder(reminderId: number): Promise<void> {
    try {
      await reminderAgentManager.cancelReminder(reminderId)
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to cancel todo reminder. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async getCurrentTab(): Promise<number> {
    if (!this.dataPreferences) return 0
    try {
      return await this.dataPreferences.get(KEY_CURRENT_TAB, 0) as number
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to get current tab. Code: ${error.code}, message: ${error.message}`)
      return 0
    }
  }

  async saveCurrentTab(index: number): Promise<void> {
    if (!this.dataPreferences) return
    try {
      await this.dataPreferences.put(KEY_CURRENT_TAB, index)
      await this.dataPreferences.flush()
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to save current tab. Code: ${error.code}, message: ${error.message}`)
    }
  }

  async getTheme(): Promise<ThemeType> {
    if (!this.dataPreferences) return ThemeType.BLUE
    try {
      const value = await this.dataPreferences.get(KEY_THEME, ThemeType.BLUE) as string
      switch (value) {
        case ThemeType.GREEN: return ThemeType.GREEN
        case ThemeType.RED: return ThemeType.RED
        case ThemeType.ORANGE: return ThemeType.ORANGE
        default: return ThemeType.BLUE
      }
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to get theme. Code: ${error.code}, message: ${error.message}`)
      return ThemeType.BLUE
    }
  }

  async saveTheme(theme: ThemeType): Promise<void> {
    if (!this.dataPreferences) return
    try {
      await this.dataPreferences.put(KEY_THEME, theme)
      await this.dataPreferences.flush()
    } catch (err) {
      let error = err as BusinessError
      console.error(`Failed to save theme. Code: ${error.code}, message: ${error.message}`)
    }
  }
}
