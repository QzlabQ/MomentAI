# Audio-First Roadmap Design

**Purpose:** Reframe the second-iteration roadmap around durable recordings, streaming transcription, AI organization, and traceable notes and todos.

## Decision

M0 and M1 are complete. M1 remains the editor-local dictation feature: it turns speech into text at the current caret or selection. It does not become the storage model for long-form recordings.

The next product capability is a durable recording flow. On phones, the existing bottom navigation keeps the Notes and Todos destinations. A circular microphone action sits between them. Activating it immediately starts a recording session and opens the recording screen. It is an action, not a third tab; returning restores the user's prior tab.

## Product Model

Recordings are primary source material. Streaming ASR produces a live transcript during capture but the audio remains the source of truth. AI can organize a transcript into notes or propose todos. Every generated result retains a durable link to the originating recording so the user can review the original context.

```
phone microphone action
  -> recording session
  -> local audio file + streaming ASR
  -> persisted recording and final transcript
  -> user-triggered AI organization
  -> note/todo result linked to the recording
```

This supports ephemeral ideas, meetings, and future recording types without treating audio as an opaque attachment to a note.

## Architecture

M2 moves the relational data foundation forward. `preferences` remains for light application settings and legacy data, while `relationalStore` becomes the owner of recording metadata, transcript data, and source links. Actual audio is stored in the application sandbox; the database stores an application-controlled relative reference, never audio blobs or untrusted absolute paths.

The recording domain has four responsibilities:

- `RecordingSession`: starts, pauses/stops, survives interruption, and commits the audio asset before downstream work.
- `Transcription`: consumes ASR partial/final events, persists final text and recovery state, and remains swappable between device ASR and a future user-authorized cloud backend.
- `RecordingRepository`: owns RDB reads/writes for recordings, transcripts, and their lifecycle state.
- `RecordingOrganizer`: sends user-selected transcript content to the existing LLM abstraction and creates source-linked note or todo proposals.

`NoteRecordingLink` is a separate relationship table. It permits one recording to produce several notes and lets a later composite note cite several recordings. M2 provides record-level navigation only. M5 may add transcript segments with reliable timestamps, then expose note-section-to-playback seeking.

## M2 Contract

M2 is complete when it provides one safe vertical flow:

1. The middle microphone action starts recording without an intermediate hub.
2. The recording view displays duration, recording state, and streaming transcription.
3. Stopping produces a playable local recording with its final transcript in the recording library.
4. The user can request AI organization and receives an editable note with a visible source-recording block.
5. Selecting that block opens the source recording detail.

M2 does not include speaker diarization, timestamp-accurate seeking, automatic todo writes, cloud audio upload, call recording, or sync. These belong to later milestones because they require separate platform, privacy, or ASR guarantees.

## Failure And Privacy Rules

Audio preservation is the first invariant. A successful audio write is committed even if permission changes, ASR returns an error, the process is interrupted, the device is offline, or AI organization fails. The recording moves into an explicit state such as `pendingTranscription`, `transcriptionFailed`, `ready`, or `organizationFailed`; the UI offers an appropriate retry action.

No AI request is made until the user requests organization. The default payload is transcript text and the requested template only. The raw audio stays in the application sandbox. A future cloud-ASR or upload option must be opt-in and disclose what is uploaded and retained.

## Delivery Sequence

| Milestone | Outcome |
| --- | --- |
| M2, weeks 1-4 after M1 | Recording closed loop, RDB library, streaming ASR, audio playback, AI note and source link. |
| M3, weeks 5-7 | Meeting/idea templates, todo proposals, repeat organization, recovery queue. |
| M4, weeks 8-11 | Formal multi-turn AI assistant and local retrieval across notes, todos, and transcripts. |
| M5, weeks 12-15 | Timestamp segments, source-position playback, chapters, semantic search, optional speaker features. |
| M6, on demand | BFF, cloud ASR, key custody, quota control, and cross-device services. |

## Validation

Automated coverage should target recording lifecycle transitions, migration/repository behavior, transcript aggregation, source-link creation, and recovery decisions. Device acceptance should cover microphone permission, immediate record start, playback after app restart, partial/final transcript display, interruption, ASR failure, offline AI failure, retry, and source navigation from an AI-generated note.

## Non-Goals

- Replacing the existing Notes/Todos home navigation with a recording-first tab.
- Treating the M1 editor dictation flow as a substitute for durable audio capture.
- Introducing cloud audio upload or call recording without separate product and privacy design.
