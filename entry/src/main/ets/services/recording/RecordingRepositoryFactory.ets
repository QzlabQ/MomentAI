import { relationalStore } from '@kit.ArkData'
import { BusinessError } from '@kit.BasicServicesKit'
import { Recording } from '../../models/Recording'
import { createInMemoryRecordingRepository, RecordingRepository } from './RecordingRepository'
import { RecordingLifecycleState } from './RecordingTypes'

const RECORDING_DB_NAME: string = 'moment_recordings.db'
const RECORDING_TABLE: string = 'recordings'
const NOTE_LINK_TABLE: string = 'note_recording_links'

const CREATE_RECORDING_TABLE_SQL: string =
  `CREATE TABLE IF NOT EXISTS ${RECORDING_TABLE} (` +
  'id TEXT PRIMARY KEY, ' +
  'title TEXT NOT NULL, ' +
  'audioPath TEXT NOT NULL, ' +
  'transcriptText TEXT NOT NULL, ' +
  'durationMs INTEGER NOT NULL, ' +
  'state TEXT NOT NULL, ' +
  'transcriptionSource TEXT NOT NULL DEFAULT \'cloudRealtime\', ' +
  'transcriptionStatus TEXT NOT NULL DEFAULT \'idle\', ' +
  'createdAt INTEGER NOT NULL, ' +
  'updatedAt INTEGER NOT NULL, ' +
  'lastError TEXT NOT NULL, ' +
  'latestNoteId TEXT NOT NULL' +
  ')'

const CREATE_NOTE_LINK_TABLE_SQL: string =
  `CREATE TABLE IF NOT EXISTS ${NOTE_LINK_TABLE} (` +
  'recordingId TEXT NOT NULL, ' +
  'noteId TEXT NOT NULL, ' +
  'createdAt INTEGER NOT NULL, ' +
  'PRIMARY KEY(recordingId, noteId)' +
  ')'

const UPSERT_RECORDING_SQL: string =
  `INSERT OR REPLACE INTO ${RECORDING_TABLE} (` +
  'id, title, audioPath, transcriptText, durationMs, state, transcriptionSource, transcriptionStatus, createdAt, updatedAt, lastError, latestNoteId' +
  ') VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'

const UPDATE_RECORDING_NOTE_SQL: string =
  `UPDATE ${RECORDING_TABLE} SET latestNoteId = ?, updatedAt = ? WHERE id = ?`

const UPSERT_NOTE_LINK_SQL: string =
  `INSERT OR REPLACE INTO ${NOTE_LINK_TABLE} (recordingId, noteId, createdAt) VALUES (?, ?, ?)`

const ADD_TRANSCRIPTION_SOURCE_SQL: string =
  `ALTER TABLE ${RECORDING_TABLE} ADD COLUMN transcriptionSource TEXT NOT NULL DEFAULT 'cloudRealtime'`
const ADD_TRANSCRIPTION_STATUS_SQL: string =
  `ALTER TABLE ${RECORDING_TABLE} ADD COLUMN transcriptionStatus TEXT NOT NULL DEFAULT 'idle'`
const ADD_LAST_ERROR_SQL: string =
  `ALTER TABLE ${RECORDING_TABLE} ADD COLUMN lastError TEXT NOT NULL DEFAULT ''`
const ADD_LATEST_NOTE_ID_SQL: string =
  `ALTER TABLE ${RECORDING_TABLE} ADD COLUMN latestNoteId TEXT NOT NULL DEFAULT ''`

interface RecordingColumnMigration {
  name: string
  alterSql: string
}

const RECORDING_COLUMN_MIGRATIONS: RecordingColumnMigration[] = [
  {
    name: 'transcriptionSource',
    alterSql: ADD_TRANSCRIPTION_SOURCE_SQL
  },
  {
    name: 'transcriptionStatus',
    alterSql: ADD_TRANSCRIPTION_STATUS_SQL
  },
  {
    name: 'lastError',
    alterSql: ADD_LAST_ERROR_SQL
  },
  {
    name: 'latestNoteId',
    alterSql: ADD_LATEST_NOTE_ID_SQL
  }
]

function parseRecordingState(state: string): RecordingLifecycleState {
  return state as RecordingLifecycleState
}

function normalizeColumnName(name: string): string {
  return name.trim().toLowerCase()
}

export function buildMissingRecordingColumnSqls(existingColumns: string[]): string[] {
  const existingColumnSet: Set<string> = new Set(
    existingColumns.map((columnName: string) => normalizeColumnName(columnName))
  )

  return RECORDING_COLUMN_MIGRATIONS
    .filter((migration: RecordingColumnMigration) => !existingColumnSet.has(normalizeColumnName(migration.name)))
    .map((migration: RecordingColumnMigration) => migration.alterSql)
}

async function listTableColumns(store: relationalStore.RdbStore, tableName: string): Promise<string[]> {
  const resultSet: relationalStore.ResultSet = await store.querySql(`PRAGMA table_info(${tableName})`)
  const columns: string[] = []

  try {
    if (resultSet.rowCount <= 0) {
      return columns
    }

    resultSet.goToFirstRow()
    do {
      columns.push(resultSet.getString(resultSet.getColumnIndex('name')))
    } while (resultSet.goToNextRow())

    return columns
  } finally {
    resultSet.close()
  }
}

async function ensureRecordingSchema(store: relationalStore.RdbStore): Promise<void> {
  await store.executeSql(CREATE_RECORDING_TABLE_SQL)
  const existingColumns: string[] = await listTableColumns(store, RECORDING_TABLE)
  const missingColumnSqls: string[] = buildMissingRecordingColumnSqls(existingColumns)

  for (const sql of missingColumnSqls) {
    await store.executeSql(sql)
  }

  await store.executeSql(CREATE_NOTE_LINK_TABLE_SQL)
}

class RdbRecordingRepository implements RecordingRepository {
  private store: relationalStore.RdbStore

  constructor(store: relationalStore.RdbStore) {
    this.store = store
  }

  async saveRecording(recording: Recording): Promise<void> {
    await this.store.executeSql(UPSERT_RECORDING_SQL, [
      recording.id,
      recording.title,
      recording.audioPath,
      recording.transcriptText,
      recording.durationMs,
      recording.state,
      recording.transcriptionSource,
      recording.transcriptionStatus,
      recording.createdAt,
      recording.updatedAt,
      recording.lastError,
      recording.latestNoteId
    ])
  }

  async getRecording(id: string): Promise<Recording | null> {
    const recordings: Recording[] = await this.queryRecordings(
      `SELECT id, title, audioPath, transcriptText, durationMs, state, transcriptionSource, transcriptionStatus, createdAt, updatedAt, lastError, latestNoteId ` +
      `FROM ${RECORDING_TABLE} WHERE id = ?`,
      [id]
    )
    return recordings.length > 0 ? recordings[0] : null
  }

  async listRecordings(): Promise<Recording[]> {
    return this.queryRecordings(
      `SELECT id, title, audioPath, transcriptText, durationMs, state, transcriptionSource, transcriptionStatus, createdAt, updatedAt, lastError, latestNoteId ` +
      `FROM ${RECORDING_TABLE} ORDER BY updatedAt DESC`
    )
  }

  async linkNote(recordingId: string, noteId: string): Promise<void> {
    const now: number = Date.now()
    await this.store.executeSql(UPSERT_NOTE_LINK_SQL, [recordingId, noteId, now])
    await this.store.executeSql(UPDATE_RECORDING_NOTE_SQL, [noteId, now, recordingId])
  }

  async listLinkedNoteIds(recordingId: string): Promise<string[]> {
    return this.queryIdList(
      `SELECT noteId FROM ${NOTE_LINK_TABLE} WHERE recordingId = ? ORDER BY createdAt DESC`,
      [recordingId],
      'noteId'
    )
  }

  async listRecordingIdsForNote(noteId: string): Promise<string[]> {
    return this.queryIdList(
      `SELECT recordingId FROM ${NOTE_LINK_TABLE} WHERE noteId = ? ORDER BY createdAt DESC`,
      [noteId],
      'recordingId'
    )
  }

  private async queryRecordings(sql: string, bindArgs?: relationalStore.ValueType[]): Promise<Recording[]> {
    const resultSet: relationalStore.ResultSet = await this.store.querySql(sql, bindArgs ?? [])
    const recordings: Recording[] = []

    try {
      if (resultSet.rowCount <= 0) {
        return recordings
      }

      resultSet.goToFirstRow()
      do {
        recordings.push({
          id: resultSet.getString(resultSet.getColumnIndex('id')),
          title: resultSet.getString(resultSet.getColumnIndex('title')),
          audioPath: resultSet.getString(resultSet.getColumnIndex('audioPath')),
          transcriptText: resultSet.getString(resultSet.getColumnIndex('transcriptText')),
          durationMs: resultSet.getLong(resultSet.getColumnIndex('durationMs')),
          state: parseRecordingState(resultSet.getString(resultSet.getColumnIndex('state'))),
          transcriptionSource: resultSet.getString(resultSet.getColumnIndex('transcriptionSource')) as 'cloudRealtime' | 'deviceFallback',
          transcriptionStatus: resultSet.getString(resultSet.getColumnIndex('transcriptionStatus')) as 'idle' | 'streaming' | 'ready' | 'failed',
          createdAt: resultSet.getLong(resultSet.getColumnIndex('createdAt')),
          updatedAt: resultSet.getLong(resultSet.getColumnIndex('updatedAt')),
          lastError: resultSet.getString(resultSet.getColumnIndex('lastError')),
          latestNoteId: resultSet.getString(resultSet.getColumnIndex('latestNoteId'))
        })
      } while (resultSet.goToNextRow())

      return recordings
    } finally {
      resultSet.close()
    }
  }

  private async queryIdList(
    sql: string,
    bindArgs: relationalStore.ValueType[],
    columnName: string
  ): Promise<string[]> {
    const resultSet: relationalStore.ResultSet = await this.store.querySql(sql, bindArgs)
    const ids: string[] = []

    try {
      if (resultSet.rowCount <= 0) {
        return ids
      }

      resultSet.goToFirstRow()
      do {
        ids.push(resultSet.getString(resultSet.getColumnIndex(columnName)))
      } while (resultSet.goToNextRow())

      return ids
    } finally {
      resultSet.close()
    }
  }
}

export async function createRecordingRepository(context: Context): Promise<RecordingRepository> {
  try {
    const config: relationalStore.StoreConfig = {
      name: RECORDING_DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S3
    }
    const store: relationalStore.RdbStore = await relationalStore.getRdbStore(context, config)
    await ensureRecordingSchema(store)
    return new RdbRecordingRepository(store)
  } catch (err) {
    const error: BusinessError = err as BusinessError
    console.error(`Failed to create recording repository. Code: ${error.code}, message: ${error.message}`)
    return createInMemoryRecordingRepository()
  }
}
