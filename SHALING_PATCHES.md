# Shaling AI fork of livekit_client: maintainer guide

This repository is Shaling AI's fork of [livekit/client-sdk-flutter](https://github.com/livekit/client-sdk-flutter),
the Flutter package `livekit_client`. It carries a few small fixes on top of upstream releases until upstream ships
them. It is not an official LiveKit project and is not published to pub.dev: apps use it as a git dependency pinned
to a commit SHA.

Read this before you change the SDK, upgrade it, or need to know what an app build runs.

[Rules](#rules) · [Branches and tags](#branches-and-tags) · [Pinned commits](#pinned-commits) ·
[Patches](#patches) · [Making a change](#making-a-change) · [Upgrading upstream](#upgrading-to-a-newer-upstream-release) ·
[Reporting upstream](#reporting-upstream) · [Consumers](#consumers) · [Repository settings](#repository-settings)

## Rules

1. **Everything here is public**: code, comments, tests, commit messages, branch and tag names, tag messages, pull
   requests and reviews. Never write internal information into any of them: no user, account, session, room or
   phone identifiers, no customer names, no production logs, no internal links, hosts or repository names, no
   credentials. Tests use made-up values (`PA_agent`, `TR_a`).
2. **Commit as your GitHub noreply address** (`<id>+<login>@users.noreply.github.com`, from GitHub → Settings →
   Emails), not a work or personal address. Set it in your clone: `git config user.email <id>+<login>@users.noreply.github.com`.
3. **Pull requests go to this repository.** For a fork, GitHub preselects `livekit/client-sdk-flutter` as the base
   repository. Switch it to `shaling-ai/client-sdk-flutter`, with the line you change as the base branch
   (`shaling/v2.9.0`). With the CLI, run `gh repo set-default shaling-ai/client-sdk-flutter` once per clone.
   Anything meant for LiveKit goes through [Reporting upstream](#reporting-upstream).
4. **`shaling/*` branches and tags are append-only.** Never force-push them, rebase them in place or delete them.
   Apps pin commits by SHA, and pub fetches a git dependency by cloning this repository's branches and tags. A pinned
   commit that no branch or tag contains may no longer be fetchable, and every app version that pins it would stop
   building. Repository rulesets enforce this (see [Repository settings](#repository-settings)).
5. **Leave `main` and upstream's tags alone.** `main` is upstream's `main` as it was when we forked; nobody maintains
   it. GitHub Actions is off in this repository, so the workflows inherited from upstream (`.github/workflows/`:
   pub.dev publishing, web and docs deploys) never run here. Still:
   - do not use GitHub's "Sync fork" button on a `shaling/*` branch, because it merges upstream `main` into it (the
     rulesets do not stop this: a merge is a normal update);
   - do not push upstream tags to this repository;
   - push named refs only (`git push origin shaling/v2.9.0`), never `--all`, `--tags` or `--mirror`.
6. **Behaviour changes are switchable and off by default.** A patch that changes what the SDK does adds a static
   switch that the SDK reads each time it is needed (null or false = stock behaviour). That way an app can turn the
   patch off from a remote flag without a new build. If a patch cannot change behaviour that works today, for example
   a crash fix, say so in its ledger entry instead.
7. **Keep upstream's version.** `version:` in `pubspec.yaml` and `LiveKitClient.version` in `lib/src/livekit.dart`
   stay at the upstream value, because the SDK reports its version to the LiveKit server. The commit SHA identifies
   the fork.
8. **Mark every change.** Apache-2.0 section 4(b) requires the first item.
   - Each modified upstream file carries this notice below its license header. A later patch extends the
     `<what>` list of a file that already has one.

     ```dart
     // Modified by Shaling AI in 2026: <what, in a few words>
     // (see SHALING_PATCHES.md). Not part of upstream livekit/client-sdk-flutter.
     ```

   - Every changed site has a comment that starts with `Shaling AI fork patch`. Then
     `git grep -n "Shaling AI fork patch"` lists them all, and rebase conflicts are easy to place.
   - A new file starts with the Apache-2.0 header and `Copyright <year> Shaling AI`.
   - `LICENSE` and `NOTICE` stay unchanged.

## Branches and tags

| Ref | What it is |
|---|---|
| `shaling/v2.9.0` | **Maintenance line for upstream 2.9.0**: upstream tag `v2.9.0` plus our commits, linear and append-only. New work for apps on 2.9.0 starts here. |
| tags `shaling/v2.9.0-<n>` | One annotated tag for each commit an app pins, numbered from 1. Never moved or deleted. |
| `shaling/v2.9.0-stale-participant-info` | Where P1 was first published. It is frozen at `8880cb57`; do not push to it. |
| tag `shaling/livekit_client-2.9.0-stale-info-1` | First tag of `8880cb57`, made before the numbering above. Same commit as `shaling/v2.9.0-1`; keep it. |
| `main` | Upstream `main` as forked, not maintained (rule 5). |

A newer upstream base gets its own line, `shaling/v<upstream version>`, with its own tags
`shaling/v<upstream version>-<n>`. Older lines stay as they are, for the app versions that pin them.

## Pinned commits

Apps pin only commits listed here. The tip of a line may be ahead of its last tag with documentation commits.

| Tag | Commit | Base | Patches |
|---|---|---|---|
| `shaling/v2.9.0-1` | `8880cb57c54dfc66ec9c193d524e2bfb8408f1eb` | `v2.9.0` (`8f86c55`) | P1 |
| `shaling/v2.9.0-2` | `b3e7057d6f33e8fac4dfea54e55453b82b76ec53` | `v2.9.0` (`8f86c55`) | P1, with its lock-timeout follow-up (#1) |
| `shaling/v2.9.0-3` | `228e27c7b2712f82d906f8c01d87faa68d1472fe` | `v2.9.0` (`8f86c55`) | P1 and P2 (#4) |
| `shaling/v2.9.0-4` | `60e88bd46228fdb77ec42b8aee01e04519f73e98` | `v2.9.0` (`8f86c55`) | P1 to P3, audio RED publication signaling, publisher negotiation and simulcast, the per-room switches, the Darwin `flutter_webrtc` pairing and audio session scopes, the Android recording prewarm switch (#12) |
| `shaling/v2.9.0-5` | `0d271651da9dc4139c91b7a72c315ce957c2abc9` | `v2.9.0` (`8f86c55`) | All patches from `shaling/v2.9.0-4`, opt-in full reconnect republish recovery (#9) and remote track settings helpers (#10) |

## Patches

### Android recording prewarm switch (crash fix, off by default)

| | |
|---|---|
| Files | `lib/src/track/local/audio.dart`, `android/src/main/kotlin/io/livekit/plugin/LiveKitPlugin.kt`, `android/src/main/kotlin/io/livekit/plugin/RecordingPrewarm.kt` (new), `android/src/main/java/org/webrtc/audio/LKRecordingPrewarmAccess.java` (new), `android/consumer-rules.pro` (new), `android/build.gradle` |
| Switch | `LocalAudioTrack.shouldSkipAndroidRecordingPrewarm` (`bool Function()?`), read every time `startCapture()` runs on Android. Null, false or a throwing callback = stock. Observer: `LocalAudioTrack.androidRecordingPrewarmErrorObserver` |
| Upstream | livekit/libwebrtc#358 (open, unfixed in `144.7559.15` and `150.7871.10`). Related: #315 / #320 |
| Drop when | the line moves to a WebRTC-SDK whose `audio_record_jni.cc` never delivers a 0-frame buffer (fix of #358), or to a `livekit_client` that no longer prewarms on Android |

**Problem.** On Android, `LocalAudioTrack.startCapture()` asks the plugin to call
`JavaAudioDeviceModule.prewarmRecording(options)`, which applies the platform audio processing options, creates the
`AudioRecord` and starts the Java record thread before WebRTC's native `AudioRecordJni::InitRecording`.
`WebRtcAudioRecord.initRecording()` sets its "native called init" flag and releases its lock before native code stores
`frames_per_buffer_`. In that window the record thread delivers a buffer with 0 frames. Release builds do not check
the frame count, so the capture resampler is created with ratio 0, `ChunkSize()` becomes `SIZE_MAX`, and
`SincResampler::Resample` writes past its buffer (SIGSEGV on `AudioRecordJava` with `144.7559.09`; with libc++
hardening, SIGABRT). It can only happen on the first microphone open of a Flutter engine.

**Change.** With the switch on, the plugin does the first two steps of `prewarmRecording(options)` and not the third:
it applies the platform audio processing options and creates the `AudioRecord` (`initRecordingIfNeeded()`), but does
not start recording or the record thread. WebRTC starts both from native `StartRecording`, after `InitRecording` has
stored the buffer size. If the `AudioRecord` cannot be created, the plugin returns `applyFailed`, the same code stock
returns (there through an `AssertionError`). A `LinkageError` from the same-package helper returns
`prewarmSkipUnavailable`; `startCapture()` reports it to `androidRecordingPrewarmErrorObserver` and keeps the code in
the `AudioProcessingException` message. `LKRecordingPrewarmAccess` must live in package `org.webrtc.audio` to reach
package-private `WebRtcAudioRecord` members; `consumer-rules.pro` keeps it there under R8.

**Behavior with the switch on.** The microphone starts recording when WebRTC's voice engine starts sending (after the
track is negotiated), not when the track is created. Samples read before native `InitRecording` were never delivered
to WebRTC anyway, so no audio that used to reach the network is lost; the first buffer arrives later by the time
`AudioRecord.startRecording()` takes. Not compatible with `PreConnectAudioBuffer`, which needs samples before publish.
`stopLocalRecording()` does not release a created but unstarted `AudioRecord` (`stopRecordingIfNeeded()` only releases
when the record thread exists); native `StopRecording` does, and the next `InitRecording` reuses it. A failed
`AudioRecord.startRecording()` inside native `StartRecording` leaves WebRTC's start flag set, as it does on stock when
the prewarmed start fails; that is a WebRTC defect outside this patch.

**Tests.** `test/track/android_recording_prewarm_switch_test.dart` (arguments: key only on Android with the switch on,
map unchanged otherwise; failure mapping: observer called once for `prewarmSkipUnavailable`, code kept in the message,
other codes unchanged). `android/src/test/kotlin/io/livekit/plugin/RecordingPrewarmTest.kt` (stock prewarms and never
prepares; on prepares and never prewarms; `AudioRecord` and permission failures keep `applyFailed`; `LinkageError`
returns `prewarmSkipUnavailable`). The race itself is exercised on a device with jdb (holding the WebRTC worker at the
return of `initRecording()`): stock crashes, the switch on does not.

**Counts** (Flutter 3.38.4): `8706e177` 452 passed, 1 skipped; this patch 463 passed, 1 skipped with the switch
at its default and again with it forced on (the 11 new Dart tests); JVM `RecordingPrewarmTest` 6/6.

**Mutation check.** Each undo fails at least one test: the Android/switch condition in
`startLocalRecordingArguments` (1 Dart test), the observer call (1), the code kept in the message (3), the try/catch around the
callback (1), the skip branch
calling `prewarm()` instead (4 JVM tests), the `LinkageError` branch (1). The native effect is checked on a device: the
same jdb steps crash with the switch off and do not with it on.

### Darwin: `flutter_webrtc` from the paired git commit

| | |
|---|---|
| Files | `pubspec.yaml`, `.changes/darwin-webrtc-pairing` |
| Switch | None. A dependency source cannot be switched at run time. |
| Upstream | flutter-webrtc/flutter-webrtc#2158 (the WebRTC-SDK pin of P3 and of `flutter_webrtc` patch W1) |
| Drop when | the line moves to an upstream `livekit_client` whose podspecs and whose hosted `flutter_webrtc` pin the same WebRTC-SDK |

**Change.** `pubspec.yaml` takes `flutter_webrtc` from
[shaling-ai/flutter-webrtc](https://github.com/shaling-ai/flutter-webrtc) commit
`53d92f000a7e2b70437399bc9427c7ac47ddb39c` instead of hosted `1.5.2`. That commit pins `WebRTC-SDK 144.7559.10` in its
iOS and macOS podspecs, the version both podspecs of this package pin (P3), and `144.7559.09` on Android, as this
package does. An app that depends on this package and nothing else now resolves one WebRTC-SDK on Darwin without an
override of its own.

**What it changes for apps.** Pub allows one source per package. An app that declares `flutter_webrtc` itself, hosted
or from another git commit, must put that declaration under `dependency_overrides`; the root override wins. An
override that points at stock hosted `1.5.2` brings back the pod version conflict described under P3. An app that
already overrides `flutter_webrtc` with a commit of the fork's `shaling/v1.5.2` line is not affected.

**Open.** `pubspec.lock` of this repository still records the hosted source; regenerate it with the line's Flutter
version when the line next changes a dependency. Nothing reads this file in an app build.

**Tests.** None: dependency resolution is checked by `flutter pub get` in each app.

### Darwin: recording recovery for an app that owns the audio session

| | |
|---|---|
| Files | `shared_swift/LiveKitPlugin.swift` |
| Switch | The new entry `LiveKitPlugin.withExternallyManagedRecordingRecoveryPolicy` is used only by an app that calls it. `withRecordingRecoveryPolicy` accepts and rejects the same states as before. |
| Upstream | Not reported yet. The recovery scope itself is a fork patch. |
| Drop when | the recovery scope is dropped |

**Change.** The recording-recovery scope (`withRecordingRecoveryPolicy`) required automatic session management and a
cached `playAndRecord` category. The second entry is for an app that configures and activates `AVAudioSession`
itself: it requires automatic management to be off, an active session and recording enabled, and shares the
serialization of the first entry (a second scope on the same observer throws `recoveryInProgress`). iOS only.

**Tests.** `scripts/tests/test_recording_recovery_policy.py` covers the first entry. The second entry has no
automated test yet.

### Darwin: idle audio engine cleanup scope

| | |
|---|---|
| Files | `shared_swift/LiveKitPlugin.swift` |
| Switch | `LiveKitPlugin.withIdleAudioEngineCleanup` is used only by an app that calls it. Outside the scope nothing changes. |
| Upstream | Not reported yet. |
| Drop when | upstream can tear down an idle audio engine without writing `AVAudioSession` |

**Change.** Inside the scope the engine observer's lifecycle callbacks do not configure and do not deactivate
`AVAudioSession`. The caller must have established that no component owns the audio device. The scope excludes the
recovery scope and itself on the same observer (`recoveryInProgress`); the flag is cleared when the operation
returns or throws. Writes that were skipped are not replayed afterwards. iOS only.

**Known limits. Close them before an app uses the scope.**

- `applyCachedConfiguration()`, reached from the `configureNativeAudio` method call, does not check the scope and can
  still write the session while a cleanup runs.
- The lifecycle callbacks read the flag under the observer lock and write the session after releasing it, so a
  callback that read the flag just before the scope began can still write inside it.
- The flags belong to one observer instance while the static bridge holds the most recently registered observer. With
  two Flutter engines, a scope entered through the bridge does not cover the other engine's observer.

**Tests.** None yet. The Swift harness in `scripts/tests/` needs both new scopes, write and deactivation counters,
and the two interleavings above.

### Per-room forms of the RED and layer-refresh switches

| | |
|---|---|
| Files | `lib/src/options.dart`, `lib/src/core/room.dart`, `lib/src/participant/local.dart`, `test/publication/audio_red_test.dart`, `test/track/subscribed_codec_refresh_test.dart` |
| Switch | `RoomOptions.useCorrectAudioRedSignaling` and `RoomOptions.refreshVideoLayersAfterPublisherAnswer`, both `false` by default. Each is combined with its process-wide switch by OR: a room option cannot turn off a switch that is on process-wide. |
| Upstream | Same as the two entries below: upstream 2.14 for RED, upstream #1238 for the layer refresh |
| Drop when | the backport it belongs to is dropped |

**Change.** The two process-wide switches below can also be turned on for one room through `RoomOptions`, so an app
with several kinds of rooms can opt in for some of them. With both room options false and the process-wide switches
unchanged, the publish request and the layer refresh are as before.

**Side effects on existing callers.**

- `RoomOptions.copyWith` now carries `enableVisualizer` over. Before, a copy lost it.
- The process-wide RED switch is read before `track.start()` is awaited, not after. An app that flips the switch
  while a publish is in flight can see the other value.
- `RoomOptions` has two more getters and `copyWith` two more named parameters. A class that implements `RoomOptions`
  or overrides `copyWith` must add them.

**Tests.** `test/publication/audio_red_test.dart` runs every RED case in three modes (stock, room option,
process-wide switch). `test/track/subscribed_codec_refresh_test.dart` checks that a room with the option refreshes
its layers and that another room in the same process, without it, does not. `copyWith` and the read order of the
RED switch have no test.

### Publisher negotiation and simulcast

- [Upstream #1238](https://github.com/livekit/client-sdk-flutter/pull/1238) re-applies the last
  subscribed video layers after a publisher answer. Enable with
  `Room.refreshVideoLayersAfterPublisherAnswer = true` when using dynacast. The switch defaults
  to false. The test in `test/track/subscribed_codec_refresh_test.dart` exercises a signaled
  answer, a cached sender and the stock behavior.
- [Upstream #1284](https://github.com/livekit/client-sdk-flutter/pull/1284) records a deferred
  publish before an asynchronous description read can race the answer. No switch is needed:
  the formerly lost offer is sent and successful offer sequences are unchanged. Covered by
  `test/core/deferred_publisher_offer_test.dart`. Remove both backports when upgrading to
  an upstream base that includes them.

### Republish after a track fails on full reconnect

- Problem: after a full reconnect, `LocalParticipant.rePublishAllTracks()` republished the local tracks one after
  another with no error handling. When one publish threw, the tracks after it were never republished and the room
  never emitted `RoomReconnectedEvent`, so the app saw a reconnect that never finished. One way to get there: a
  muted camera or microphone that stopped its capture (`stopCameraCaptureOnMute` and `stopAudioCaptureOnMute`
  default to true) has no native track left, and the native plugins reject it in `addTransceiver` ("track is
  null" on Android, "can't addTransceiver" on iOS).
- Change: a backport of [upstream #1302](https://github.com/livekit/client-sdk-flutter/pull/1302). Each republish
  is caught and logged, and the remaining tracks are republished. A track whose publication is gone is reported
  with `LocalTrackUnpublishedEvent`; a later `setCameraEnabled(true)` or `setMicrophoneEnabled(true)` publishes a
  new track. A closed engine ends the loop without events. The room emits `RoomReconnectedEvent` only if it is
  still connected after the republish.
- One addition that upstream #1302 does not have: when the failed publish had already added a transceiver for
  the track to the new peer connection, its sender is removed from that connection before the next track is
  republished (best effort: a removal that throws is logged and the loop goes on). Without this the next
  republish negotiates the whole connection and sends a track that has just been reported as unpublished and has
  no publication to mute. A transceiver the track still holds from the replaced peer connection is left alone.
- Not backported: upstream's `clearSimulcastState()` call, which belongs to upstream #1159. This line has the
  state it clears (`LocalVideoTrack.simulcastCodecs`) but not the method, so a known defect stays: after a full
  reconnect a backup-codec sender still belongs to the replaced peer connection, and later codec subscription
  updates address it. It existed before this change and is not made worse by it; backport #1159 separately.
- Files: `lib/src/participant/local.dart`, `lib/src/core/room.dart`.
- Switch: `Room.recoverFailedTrackRepublish` (default false). Off preserves the original exception
  and completion behavior. On, a successful republish on a stable connection is unchanged. Two
  sequences behave differently, and neither completed correctly before: a publish that throws (the reconnect
  never finished), and a room that closed or lost its signal connection during the republish (it was reported as
  reconnected while disconnected).
- Tests: the `full reconnect` group in `test/core/room_e2e_test.dart`. Upstream's five tests, and five of the
  fork's: a track whose native track was released fails in `addTransceiver` and the next track ends up published;
  a camera that fails after its sender exists has that sender removed before the microphone is republished; no
  `RoomReconnectedEvent` when the signal drops during the republish; a control in which nothing fails; and a
  muted microphone that kept its capture is republished as muted, without a capture stop or restart.
  `test/mock/websocket_mock.dart` records sent messages and `test/mock/peerconnection_mock.dart` returns a mock
  transceiver and records sender calls.
- Validation: 20 tests in the file passed (10 before); full suite 455 passed / 1 skipped, against 445 passed /
  1 skipped on the line before the change. Mutation check, ten mutations, each failed at least one test: the
  stock loop restored; the closed-engine return, the still-published check, the event, the sender removal, the
  video branch and the room's guard each removed; the room's guard reduced to the engine check; the sender
  removal applied to a sender from the replaced connection; senders compared instead of transceivers.
- Changeset files in `.changes/` keep upstream's one-line format without a license header: the release script
  parses them.
- Drop when upgrading to an upstream release that includes #1302. Keep the sender removal unless upstream has an
  equivalent by then.

### Resend and reset of a remote track's settings

- Problem: an app that pauses a remote video itself (`disable()`) and later hands the decision back has no public
  way to do two things. `enable()` and `disable()` return early when the preference is already set, so an
  `UpdateTrackSettings` that the signal connection dropped is never repeated. And the only way out of an explicit
  disable is an explicit enable, which keeps overriding adaptive-stream visibility afterwards.
  `sendUpdateTrackSettings()` exists but is `@internal`.
- Change: two public methods on `RemoteTrackPublication`. `resendTrackSettings()` sends the current settings again
  when the publication is subscribed. `resetEnabledPreference()` sets the explicit request back to unset and sends
  the resulting settings. When the publication is not subscribed at that moment, the settings are sent once it is
  subscribed again (track attached and subscription allowed): the server keeps the last settings it received
  across a resubscription, so a reset that was never sent would leave it disabled there. A later `enable()` or
  `disable()` replaces an unsent reset.
- Files: `lib/src/publication/remote.dart`.
- Switch: none. Nothing in the SDK calls the two methods, and the added lines in `enable()`, `disable()`,
  `updateTrack()` and `updateSubscriptionAllowed()` act only after `resetEnabledPreference()` was called.
- Tests: the `resend and reset` group in `test/publication/remote_track_publication_test.dart` (nine tests).
  Not covered: a mounted renderer with a pending visibility debounce; an app that uses the methods checks that
  on devices.
- Validation: 13 tests in the file passed (4 before); full suite 464 passed / 1 skipped
  (455 / 1 before). Mutation check, eleven mutations, each failed at least one test: the resend returning early
  or ignoring the subscription; the reset keeping the preference, setting it to enabled, not sending, or never
  marking itself unsent; the flush missing on resubscription or on a returned permission, repeating, or ignoring
  the subscription; `disable()` keeping an unsent reset.
- Drop when an upstream release offers both, or when no app uses them.

### Audio RED publication signaling

The 2.9 publisher passed the positive `AudioPublishOptions.red` preference straight to
`AddTrackRequest.disableRed`. Set `LocalParticipant.useCorrectAudioRedSignaling = true`
before publishing to use the upstream 2.14 behavior. Omitted, null and true allow RED.
False disables it. End-to-end encryption always disables RED. Consumers with the switch
off keep their 2.9 signaling. This only controls publication signaling.

`lib/src/participant/local.dart` implements the mapping. The tests in
`test/publication/audio_red_test.dart` intercept the actual publish request in both modes.
Restoring the original assignment fails the non-encrypted opt-in tests.
Drop the switch and backport when adopting [upstream 2.14](https://github.com/livekit/client-sdk-flutter/releases/tag/v2.14.0).

### P3: WebRTC-SDK 144.7559.10 on iOS and macOS (review candidate)

| | |
|---|---|
| Files | `ios/livekit_client.podspec`, `macos/livekit_client.podspec`. No Dart, Swift or Android change. |
| Pairs with | `flutter_webrtc` 1.5.2 from [shaling-ai/flutter-webrtc](https://github.com/shaling-ai/flutter-webrtc) line `shaling/v1.5.2`, patch W1, which pins the same binary. Since the entry [Darwin: `flutter_webrtc` from the paired git commit](#darwin-flutter_webrtc-from-the-paired-git-commit), `pubspec.yaml` takes that fork commit itself. |
| Switch | None. This is a crash fix inside the native binary; nothing that works on `.09` changes. |
| Upstream | flutter-webrtc/flutter-webrtc#2158 (in `flutter_webrtc 1.6.0+hotfix.1`). Upstream `livekit_client` 2.10.0 and 2.11.0 still pin `.09`. |
| Drop when | The line moves to an upstream `livekit_client` whose podspec pins `144.7559.10` or later. |

**Problem.** WebRTC-SDK `144.7559.09` can crash with `EXC_BAD_ACCESS` on a WebRTC worker thread: `AudioEngineDevice`
reaches `FineAudioBuffer::ResetPlayout()` with a null `fine_audio_buffer_` (flutter-webrtc/flutter-webrtc#2148,
#2153). It is typically reached while `-[RTCPeerConnection close]` runs on the main thread with the app in the
background. webrtc-sdk/webrtc@f47af7bc9658 fixes it and shipped in `144.7559.10`.

**Change.** Both Darwin podspecs pin `144.7559.10`. Every pod that depends on `WebRTC-SDK` must pin the same version,
so this commit only resolves together with a `flutter_webrtc` that pins `.10`. With stock `flutter_webrtc 1.5.2`,
`pod install` fails with a version conflict instead of building.

**Why the pin alone is safe.** `.09` and `.10` have byte-identical `WebRTC.framework/Headers` and `module.modulemap`
(`ios-arm64` and simulator slices) and the same exported symbol set, so the Swift sources build unchanged. Android
keeps `io.github.webrtc-sdk:android:144.7559.09`; the defect is in the Darwin audio device module only.

**Tests.** No unit test reaches this path. Physical-device acceptance is required before merging and tagging: on iOS,
end a call that publishes the microphone while the app is in the background, several times.

### P2: stop waiting after a rejected resume

- Since: `shaling/v2.9.0-3` (commit `228e27c7`, #4).

- Switch: `ResumeLeaveAbort.shouldAbortResumeOnReconnectLeave(Engine)`, read once per
  attempt; null, false or an exception uses the unchanged stock resume body.
- Enabled scope: a `STATE_MISMATCH` reconnect leave from the socket opened by the
  current attempt, before its reconnect response has been accepted. Both protocol
  action RECONNECT and legacy canReconnect are supported; RESUME retains priority.
- A socket-bound opaque owner excludes messages from older sockets. The attempt
  waits for connect to return before throwing `ResumeAbortedByLeaveException`;
  it never races socket creation. The response wait is woken without an error
  future, and its timer is always cancelled. The retry catch independently selects
  full restart even if the leave handler's upgrade is overwritten.
- Accepted resumes, migration and other leave reasons, idle/full-restart leaves,
  retry delay, retry budget and PC-trigger policy retain their existing behavior.
- `EngineResumeAbortedByLeaveEvent` is internal observation of an actual abort.
  No application data or alarm implementation lives in this public SDK.
- Tests: `test/core/resume_leave_abort_test.dart`, including stock controls,
  early replies, old-socket replies, close-after-leave, priority, accepted-response
  boundary, callback errors, one-read semantics and two independent engines.
- Validation: 23 focused tests passed; full suite 421 passed / 1 skipped both
  with the default unset and with the default forced on. Six mutations were
  detected. Controlled physical-device testing received a real rejection and
  reduced leave-to-full-restart from 15,312 ms (off) to 319 ms (on), preserving
  the session in the successful enabled retry. This does not establish the
  natural production trigger or replace consumer release acceptance.

### P1: out-of-date ParticipantInfo removes live tracks

| | |
|---|---|
| Since | `shaling/v2.9.0-1` (commit `8880cb57`). The lock-timeout follow-up since `shaling/v2.9.0-2` (commit `b3e7057d`, #1). |
| Files | `lib/src/participant/remote.dart`, `lib/src/participant/participant.dart`, `lib/src/core/room.dart`. No new dependencies (`synchronized` is already one). |
| Tests | `test/core/stale_participant_info_test.dart`: 29 tests on the line since the two bypass tests; 27 at `shaling/v2.9.0-2`; 23 at `shaling/v2.9.0-1`. |
| Switch | `RemoteParticipant.shouldIgnoreStaleParticipantInfo` (`bool Function()?`, null = stock). Observer: `RemoteParticipant.staleParticipantInfoObserver`. |
| Upstream | Not reported yet. |
| Drop when | Upstream both ignores an out-of-date info in `RemoteParticipant.updateFromInfo` and applies a participant's held-back updates in order (see [Upgrading](#upgrading-to-a-newer-upstream-release)). |

**Problem.** `Room._onParticipantUpdateEvent` holds back ParticipantUpdates that arrive before the local participant
exists, then applies them all at once after `RoomConnectedEvent`. Two things then remove publications that are still
live, without unsubscribing:

1. `Participant.updateFromInfo` rejects an info that is older than the one already applied. But
   `RemoteParticipant.updateFromInfo` ignores that result (`//return false;`, since v2.0.0 / #435) and reconciles the
   old track list.
2. The held-back updates interleave at `await`s. An older update computes its removals after a newer one has added
   tracks, so no version check fails.

**Change.** Nothing changes while the switch is unset.

- When `shouldIgnoreStaleParticipantInfo` returns true, `updateFromInfo` runs one update at a time per participant,
  using a `synchronized` lock. An update that waits more than 5 s runs without waiting and still keeps the version
  check. For an out-of-date info, `updateFromInfo` returns `false` before touching tracks. A callback that throws
  counts as false. The switch is read once per update, so the app can return its current feature-flag value.
- `staleParticipantInfoObserver` (optional) is called for every out-of-date info, with the switch on or off. It gets
  the room, the participant and an immutable `StaleParticipantInfo`: participant sid and kind, applied and stale
  versions, the stale info's track sids, the published sids that info omits, and whether it was ignored. The compared
  state is captured right before the base class compares. Errors thrown by the observer are swallowed.
- `Participant.appliedInfoVersion` and `Participant.appliedInfoTrackSids` (`@internal`) expose the applied info.
  `Participant.isCurrentInfo` (`@protected`, since `shaling/v2.9.0-2`) tells whether an info is still the accepted one.
- `Room` flushes pending tracks after an ignored info too, as stock does after every update.

**Tests.** Every scenario runs with the switch off and on, including the order where all newer updates are held back
together. The `switch off (stock)` cases assert the defect itself: the track *is* removed. They therefore also check
that upstream still behaves this way.

**Mutation check.** Undo one part of the patch at a time and run the test file. Each undo must turn tests red:

| Undo | Tests that fail |
|---|---|
| the early `return false` for an out-of-date info | 5 `switch on` tests, e.g. "an older ParticipantInfo after a newer one" |
| the pending-track flush after an ignored info (`room.dart`) | "media queued while reconnecting attaches when the next update is an older one" |
| the `try`/`catch` around the switch call | "a switch that throws keeps the stock behaviour" |
| the omitted sids (compute them from the wrong list) | "an older ParticipantInfo after a newer one", "the snapshot holds the state the out-of-date info was compared against" (both switch states) |
| the per-participant lock | "updates parked together after the join snapshot keep every published track", "an update stuck past the lock timeout does not block later updates" |
| the lock timeout | "an update stuck past the lock timeout does not block later updates" |
| capturing the compared state, or the participant kind, before the `await` | "the snapshot holds the state the out-of-date info was compared against" |
| `-2`: the snapshot check after the base update (`_updateFromInfo`) | "an update that bypasses the queue … right after the base update: the superseded update adds no tracks" |
| `-2`: the snapshot check before each removal (`_updateTracks`) | "a timed-out update protects retained tracks when slow cleanup resumes" (all 3 variants) |
| `-2`: the publication-event filter (`_updateTracks`) | "an update that bypasses the queue … after the accepted update added a track: the track is not announced" |
| `-2`: `isCurrentInfo` made always true | the 3 "a timed-out update protects retained tracks …" variants and both bypass tests |
| `-2`: `_updateTracks` called without the snapshot | the 3 "a timed-out update protects retained tracks …" variants and "… the track is not announced" |
| `-2`: `isCurrentInfo` made always false | 9 tests, including "a rejected update after the lock timeout does not cancel accepted cleanup" |

Rows marked `-2` belong to the lock-timeout follow-up below. They were run on the line after the two bypass tests were
added. The bypass tests turn the switch off between two updates. They need that because the windows they cover are one
microtask long, and only an update that bypasses the per-participant queue can enter them. Updates that wait in the
queue, or that leave it after the lock timeout, cannot.

Full SDK suite (Flutter 3.38.4), first with no switch set, then with the switch forced on in every test:

- at `shaling/v2.9.0-1`: 392 passed, 0 failed, 1 skipped; forced on, 391 passed and 1 failed;
- at `shaling/v2.9.0-2`: 396 passed, 0 failed, 1 skipped; forced on, 395 passed and 1 failed;
- on the line with the two bypass tests (no new tag, tests only): 398 passed, 0 failed, 1 skipped; forced on, 397
  passed and 1 failed.

With the switch forced on, the one failure is "the switch defaults to the stock behaviour", as expected.

**Reconciliation after the lock timeout** (since `shaling/v2.9.0-2`).

The 5 s escape keeps a stuck native track stop from blocking all future updates, but serialization alone
does not protect the old update when that stop eventually completes. Its previously computed removal list
can delete a track retained by a newer snapshot that ran after the timeout.

With the switch ON, reconciliation now checks that its exact accepted snapshot is still current after the
base update and before each removal. Equal-version replacements and a new participant SID also supersede
that snapshot; rejected stale updates do not. New-publication events are emitted only for publications still
present and listed by the current snapshot. A retained publication is still announced even if the update
that first added it was superseded, because the newer update treats it as existing.

This does not cancel an already running native stop. It prevents its continuation from removing additional
publications under an obsolete snapshot. The OFF path and the 5 s escape remain available. Regression tests
hold a real SDK media-track cleanup at a controlled future, let a replacement snapshot pass the timeout,
then release the old cleanup and verify the retained publication survives. A rejected-update control verifies
that valid cleanup can still finish.

Validation of this follow-up: 396 tests passed and 1 was skipped; analysis, formatting, import order and
version consistency checks passed. The two same-SID retention regressions fail without the fix. The mutation
table above shows which of its checks the tests cover.

## Making a change

Fixing a patch and adding a new one follow the same steps.

1. **Check that it belongs here.** It does when all three hold:
   - the defect is in `livekit_client`;
   - the app cannot reasonably work around it;
   - no upstream release has the fix that we could move to instead (read upstream `main` and its `CHANGELOG.md` first).

   Keep the diff as small as the fix allows. Avoid new package dependencies, because every app's lockfile resolves
   them too.
2. **Set up a clone** (once):

   ```bash
   git clone https://github.com/shaling-ai/client-sdk-flutter.git
   cd client-sdk-flutter
   git remote add upstream https://github.com/livekit/client-sdk-flutter.git
   git fetch upstream --tags            # upstream tags stay in your clone (rule 5)
   gh repo set-default shaling-ai/client-sdk-flutter
   git config user.email <id>+<login>@users.noreply.github.com
   ```

3. **Branch from the line** the app uses: `git switch -c fix/<topic> origin/shaling/v2.9.0`.
4. **Write the failing test first.** Put it in the test file of the area, or in a new `test/**/<topic>_test.dart`
   with the rule 8 header. For a switchable patch, run each scenario with the switch off and on, as P1's tests do.
5. **Implement it** following rules 6–8. In the same commit, add or update the patch's entry under
   [Patches](#patches): problem, change, files, tests, switch, mutation check and drop condition.
6. **Check it** with the Flutter version the apps release with (3.38.x at the time of writing):

   ```bash
   flutter pub get
   dart format . --set-exit-if-changed   # page width 120, from analysis_options.yaml
   flutter analyze
   flutter test test/core/stale_participant_info_test.dart <your tests>
   flutter test                          # full suite; compare with the counts under Patches
   ```

   Then do the mutation check: undo each part of your change on its own and re-run your tests. Each undo must make at
   least one test fail. If the switch may be on in production, also run the full suite once with it forced on, then
   revert. For example, temporarily declare
   `static bool Function()? shouldIgnoreStaleParticipantInfo = _forcedOn; static bool _forcedOn() => true;`.
   Only tests that assert the stock default may fail.
7. **Commit, and open a pull request** in this repository against `shaling/v2.9.0` (rule 3). Make one commit per
   change, with a message that says what changes and why, in upstream's terms. A second engineer reviews it. Merge it
   with "Squash and merge" so the line stays linear.
8. **Publish it for apps.** Tag the merged commit and push the tag:

   ```bash
   git fetch origin
   git tag -a shaling/v2.9.0-<n> <commit> -m "livekit_client 2.9.0 with Shaling AI patches P1, P<k>"
   git push origin shaling/v2.9.0-<n>
   ```

   Add the tag to [Pinned commits](#pinned-commits) in a follow-up pull request. Then point the app at the full
   40-character SHA (see [Consumers](#consumers)).

## Upgrading to a newer upstream release

```bash
git fetch upstream --tags
git switch -c shaling/v<new> v<new>                  # e.g. shaling/v2.13.1 from tag v2.13.1
git cherry-pick v2.9.0..origin/shaling/v2.9.0        # our patch and documentation commits, in order
```

- Resolve conflicts at the `Shaling AI fork patch` sites. This is a new branch, so you may squash each patch into one
  commit here.
- For each patch, check whether upstream fixed the problem: read upstream's code at the patched sites and run the
  patch's tests. If a `switch off (stock)` test of P1 fails because the track is no longer removed, upstream changed
  that path. Then drop or shrink the patch instead of editing the test. Drop P1 entirely once upstream covers both
  causes: the early return and the ordering.
- Run the checks of step 6 above and push the new line. Tag it `shaling/v<new>-1`, then update this file on the new
  line: pinned commits, patches, and the base in [Branches and tags](#branches-and-tags).
- Leave the old line as it is. Moving an app to a new SDK version is a change in that app, with its own testing.

## Reporting upstream

These fixes belong upstream. Before you open an issue or a pull request at livekit/client-sdk-flutter:

1. reproduce the problem on upstream `main`, without our switch;
2. write it up in upstream's terms, with made-up identifiers (rule 1);
3. get the repository owner's OK.

Then link the issue in the patch's "Upstream" row.

## Consumers

Apps pin a commit by its full SHA, never by a tag or a branch, because both can move. A dependency override applies
the fork to every package in the app that depends on `livekit_client`:

```yaml
dependency_overrides:
  livekit_client:
    git:
      url: https://github.com/shaling-ai/client-sdk-flutter.git
      ref: 8880cb57c54dfc66ec9c193d524e2bfb8408f1eb   # shaling/v2.9.0-1
```

After you change `ref`, run `flutter pub get` with the app's release Flutter version. Check that `pubspec.lock` changed
only for this package, and that its `resolved-ref` equals `ref`. To try an unpublished change in an app, point the
override at your clone (`path: ../client-sdk-flutter`), and never commit that. Each app documents in its own
repository which commit it pins, how it turns the switches on, and how it rolls back.

## Repository settings

Only a repository admin changes these, and only with the reason recorded here.

| Setting | Value | Why |
|---|---|---|
| Default branch | `main` (upstream's, not maintained) | GitHub offers "Sync fork" on the default branch; on a maintenance line it would merge upstream `main` into it. |
| GitHub Actions | Off | The inherited workflows publish to pub.dev and deploy LiveKit's docs and web demo. None of them is ours to run. |
| Ruleset "Protect shaling branches" | `refs/heads/shaling/**`: no deletion, no force-push | Rule 4. Normal pushes, merges and new branches are allowed. |
| Ruleset "Protect shaling tags" | `refs/tags/shaling/**`: no deletion, no update, no force-push | Rule 4: a tag never moves. New tags are allowed. |

GitHub rejects a push that breaks a ruleset with "push declined due to repository rule violations". That rejection is
working as intended: add a new commit or a new tag instead. Do not relax a ruleset to get a push through.

## License

Apache License 2.0, like upstream. `LICENSE` and `NOTICE` are upstream's files, unchanged. Shaling AI's changes are
under the same license.
