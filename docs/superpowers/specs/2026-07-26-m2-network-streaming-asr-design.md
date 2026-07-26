# M2 Network Streaming ASR Design

**Status:** Proposed on July 26, 2026

**Purpose:** Replace the current device ASR main path in M2 with a network-backed real-time ASR architecture that can support live captions during recording and continuous sessions longer than 10 minutes.

## Context

The current M2 recording flow already proves four important product bets:

- audio should be preserved locally even when downstream work fails
- transcript text should appear while the user is still speaking
- AI note generation should happen after transcription, not before
- every generated note should link back to its source recording

What is not working is the ASR main path. The present implementation is built around `@kit.CoreSpeechKit` streaming recognition in `StreamingSpeechRecognizerBackend.ets`. In practice this path is too slow for the "audio-first note" experience and still exposes hard duration pressure during manual acceptance. That makes it a poor fit for the product target of meeting-style, free-form, 10+ minute continuous capture.

This design keeps the M2 product shape from [2026-07-26-audio-first-roadmap-design.md](./2026-07-26-audio-first-roadmap-design.md), but replaces the transcription backbone.

## Goals

- Show live transcript text while the user is speaking.
- Support recordings longer than 10 minutes without the current one-minute-style recognition ceiling.
- Preserve local audio even if ASR disconnects, times out, or returns an error.
- Keep AI note generation and recording-to-note linking on top of the transcript flow we already have.
- Add separate ASR settings instead of overloading the existing DeepSeek key configuration.

## Non-Goals

- speaker diarization
- timestamp-accurate transcript seeking
- multilingual ASR in v1
- cloud audio archive or account sync
- automatic todo creation without user confirmation
- replacing the existing M1 editor dictation flow

## Approaches Considered

### Option A: Direct client connection to a real-time ASR vendor over WebSocket

The app captures PCM once, writes it to a local WAV file, and streams the same audio frames to a cloud ASR provider over WebSocket. Partial and final transcript events update the existing recording transcript reducer.

Why this is the recommended v1:

- it matches the desired "speech appears on screen while talking" interaction
- it avoids the duration ceiling and pacing sensitivity of the current device path
- it fits the user's decision to accept network dependency and separate ASR credentials
- it keeps implementation localized to the client app and does not require a new backend before validating product value

Tradeoffs:

- users must configure ASR credentials separately
- the app must handle network disconnects and provider-specific auth carefully
- direct client credentials are less secure than a future brokered backend

### Option B: Add a BFF proxy first and route all real-time ASR through our own service

This gives us better key custody, provider switching, and quota control from day one.

Why it is not the v1 recommendation:

- it adds a second product surface before we know the capture UX is right
- it increases infrastructure and operational scope substantially
- it slows delivery of the core recording experience the team wants to validate now

### Option C: Keep device ASR as the main path and use cloud ASR only as fallback

This looks attractive on paper because it keeps an offline story, but it does not solve the main product problem.

Why it is not the v1 recommendation:

- the slow and duration-limited path would still be the default experience
- the app would carry two complex streaming stacks before either one is fully stable
- fallback logic would make debugging much harder in the first usable release

## Recommendation

Use **Option A** as the M2 main path: direct client WebSocket ASR to a cloud vendor, with **Alibaba Cloud real-time ASR** as the first concrete adapter.

Reasoning:

- its official product positioning matches live dictation, meeting, and assistant-like real-time speech scenarios
- the authentication shape is more reasonable for user-managed client-side configuration than providers that require a heavier signing flow
- it gives us the fastest route to a working "audio note" experience without committing early to a permanent backend architecture

Official references reviewed on July 26, 2026:

- Alibaba Cloud Model Studio real-time speech recognition: https://help.aliyun.com/zh/model-studio/real-time-speech-recognition-user-guide
- Tencent Cloud real-time speech recognition WebSocket: https://cloud.tencent.com/document/product/1093/48982

## Product Decision

M2 will treat networked streaming ASR as the primary transcription route for recording capture. The previous `CoreSpeechKit` backend may remain behind an internal interface for experiments or emergency fallback, but it is no longer the product main path and should not shape the capture UX or acceptance criteria.

The user-facing promise becomes:

1. tap the middle microphone action
2. recording starts immediately
3. transcript text appears progressively while speaking
4. stopping preserves a playable recording regardless of ASR outcome
5. if transcript text exists, the user can run AI organization and create a source-linked note

## Architecture

### Runtime pipeline

```text
AudioCapturer
  -> WaveFileWriter (local source-of-truth audio)
  -> RealtimeAsrBackend
       -> VendorWebSocketClient
       -> partial/final transcript events
  -> RecordingTranscriptReducer
  -> RecordingRepository
  -> RecordingOrganizer / AIService
```

The key design rule is that audio persistence and live transcription are siblings, not parent and child. If ASR fails, audio capture must still complete cleanly.

### Component boundaries

#### `RecordingSessionService`

Keep this service as the top-level session orchestrator. It already owns recording lifecycle, transcript callbacks, repository persistence, and final session summary creation. In M2 it should be refactored to depend on a new ASR abstraction rather than directly constructing `StreamingSpeechRecognizerBackend`.

Its responsibilities remain:

- start and stop the audio capturer
- fan out audio frames to file writer and ASR backend
- update the transcript reducer with partial and final results
- persist recording state transitions
- surface session errors to the UI

#### `RealtimeAsrBackend`

Introduce a new recording transcription interface that is transport-agnostic and vendor-agnostic.

Suggested contract:

- `start(listener)`
- `writeAudio(buffer)`
- `stop()`
- `cancel()`
- `shutdown()`

This replaces the assumption that "streaming recognizer" means Core Speech Kit. The current device backend can be adapted to this interface if we want to preserve it as a fallback, but new code should target the interface, not the local engine.

#### `AlibabaRealtimeAsrBackend`

Create the first concrete implementation on top of WebSocket. It owns:

- provider endpoint setup
- authentication headers or query parameters required by the vendor
- protocol-specific start, audio, finish, and close frames
- parsing of partial and final transcript events into the app's common transcript payload
- connection state and retryable error reporting

This backend should not know about notes, pages, or repositories.

#### `AsrSettingsService`

Add a dedicated settings owner for ASR provider configuration. It should be independent from `ApiKeyService`, because DeepSeek and ASR have different providers, lifecycles, and validation rules.

Suggested responsibilities:

- persist ASR provider choice
- persist provider credentials securely
- validate that required fields exist before capture starts
- provide the selected provider configuration to backend factories

#### `RecordingRetryTranscriptionService`

Keep the recovery concept, but change its role. Instead of replaying local WAV back into Core Speech Kit, it should be able to perform a non-live retry against the chosen cloud ASR path. For v1, this can remain a manual retry initiated from recording detail.

## Data Model

The current recording entity can stay mostly intact for M2. We do not need timestamp-level transcript segments yet. We do need clearer transcription provenance and failure state.

Recommended additions:

- `transcriptionSource`: `cloudRealtime` | `deviceFallback`
- `transcriptionStatus`: `idle` | `streaming` | `ready` | `failed`
- `lastError`: keep existing field and reuse it for connection, auth, and provider failures

We should **not** store raw partial transcript history in the database for v1. Keep partial text in memory during the session and persist the finalized transcript text at stop time. This keeps the schema simple and avoids writing noisy intermediate states for long sessions.

## Settings UX

Settings gains a separate ASR section, distinct from DeepSeek.

V1 scope:

- provider: fixed to Alibaba for the first release, even if the internal model allows more later
- language: fixed to Mandarin Chinese
- credentials: store the exact provider-required fields in a dedicated secure store path
- validation: the recording button should fail fast with a clear message if ASR config is incomplete

The app should not bundle a shared vendor secret. Users configure their own ASR credentials, just as they already do for the LLM side.

## UI And State Behavior

No major UI architecture change is required. The main changes are state semantics.

### Recording capture page

The recording page should distinguish:

- `connecting`: opening ASR session
- `recording`: audio capture is active and transcript is streaming
- `asrFailedButRecording`: audio capture continues, but live transcript is unavailable
- `stopping`: finishing capture and waiting for final transcript settlement
- `ready`: recording and transcript are usable
- `failed`: recording exists but transcription failed completely

This is slightly richer than the current state model, but it matches the failure modes of a real network connection.

### Recording detail page

The detail page should show:

- recording playback regardless of transcript status
- final transcript text when available
- a clear failed-state message when ASR was unavailable
- manual retry transcription when the recording has audio but no usable transcript
- AI organize action only when transcript text is present

## Error Handling

The first invariant is still **audio first**.

Rules:

- if ASR fails during startup, the user should see the failure immediately and the session should not silently continue as if captions are working
- if ASR fails after recording has started, audio capture should continue unless audio capture itself fails
- if stop is pressed while ASR is disconnected, finalize and preserve the audio file anyway
- if final transcript text is empty, save the recording in a recoverable failed state rather than deleting it
- if AI organization fails, do not alter the recording or transcript payload

User-visible error classes should be normalized into a small set:

- missing ASR configuration
- network unavailable
- authentication failed
- provider rejected audio or session
- local microphone/audio capture failed

## Privacy And Security

This architecture changes privacy posture and should say so clearly in-product.

V1 rules:

- raw audio is captured locally first
- live audio is streamed to the user-configured ASR provider during transcription
- AI note generation continues to send transcript text, not raw audio, to the LLM path
- the app should disclose that real-time ASR is a network feature and depends on the configured provider

This is acceptable because the user explicitly chose a network-backed ASR dependency. A future BFF can improve key custody without changing the UX contract.

## Testing

### Automated

Add or update tests for:

- transcript reducer behavior with partial and final cloud events
- `RecordingSessionService` when ASR succeeds, disconnects mid-session, or fails before the first transcript
- ASR backend message parsing and state transitions
- settings validation and credential presence checks
- retry transcription state updates

### Manual acceptance

Manual acceptance should specifically cover:

1. with valid ASR config, speaking shows progressive transcript updates during capture
2. a recording longer than 10 minutes can continue without the previous timeout failure
3. disabling network mid-session preserves audio and surfaces a recoverable transcription failure
4. stopping always produces a playable recording detail page
5. AI-generated notes still link back to the source recording

## Rollout Strategy

This design intentionally stages complexity.

Phase 1:

- direct Alibaba WebSocket ASR
- Mandarin only
- single provider in settings
- manual retry transcription

Phase 2, only if needed:

- optional device fallback backend
- provider abstraction with more than one vendor
- BFF proxy for key custody and quota control

## Impact On Existing Artifacts

This design updates the ASR portion of M2 and supersedes the Core Speech Kit assumption in:

- [docs/03-Roadmap.md](/E:/2026spring/homo/shits/MomentAI/docs/03-Roadmap.md)
- [docs/superpowers/plans/2026-07-26-m2-recording-closed-loop.md](/E:/2026spring/homo/shits/MomentAI/docs/superpowers/plans/2026-07-26-m2-recording-closed-loop.md)

The roadmap direction still holds. What changes is the transcription backbone and the acceptance criteria for long-duration live captions.

## Open Decision Resolved Here

For M2, we are explicitly choosing:

- network dependency: yes
- separate ASR configuration: yes
- direct vendor connection from the client: yes
- Mandarin-only v1: yes
- audio-first persistence even when transcription fails: yes

That makes this spec narrow enough to turn into a fresh implementation plan next.
