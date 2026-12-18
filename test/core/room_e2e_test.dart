// Copyright 2024 LiveKit, Inc.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Modified by Shaling AI in 2026: backport the full-reconnect republish tests
// (see SHALING_PATCHES.md). Not part of upstream livekit/client-sdk-flutter.

@Timeout(Duration(seconds: 5))
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:logging/logging.dart';

import 'package:livekit_client/livekit_client.dart';
import 'package:livekit_client/src/internal/events.dart';
import 'package:livekit_client/src/proto/livekit_models.pb.dart' as lk_models;
import 'package:livekit_client/src/proto/livekit_rtc.pb.dart' as lk_rtc;
import '../mock/e2e_container.dart';
import '../mock/peerconnection_mock.dart';
import '../mock/test_data.dart';
import '../mock/websocket_mock.dart';
import 'signal_client_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late E2EContainer container;
  late Room room;
  late MockWebSocketConnector ws;
  setUp(() async {
    // configure logs for debugging
    Logger.root.level = Level.FINEST;
    Logger.root.onRecord.listen((record) {
      print('[${record.level.name}]: ${record.message}');
    });

    container = E2EContainer();
    room = container.room;
    ws = container.wsConnector;
    await container.connectRoom();
  });

  tearDown(() async {
    await container.dispose();
  });

  group('connection', () {
    test('disconnect and connect', () async {
      await room.disconnect();
      await container.connectRoom();
      expect(room.connectionState, ConnectionState.connected);
      expect(room.localParticipant?.sid, joinResponse.join.participant.sid);
    }, skip: 'todo');
  });

  // Shaling AI fork patch: tests of upstream #1302.
  test('failed republish propagates by default', () async {
    expect(room.roomOptions.recoverFailedTrackRepublish, isFalse);
    final participant = room.localParticipant!;
    final failure = StateError('republish failed');
    final track = _FailingAudioTrack('local_audio_1', failure);
    participant.addTrackPublication(
      LocalTrackPublication<LocalAudioTrack>(
        participant: participant,
        info: remoteAudioTrack.clone()..sid = 'sid_local_audio_1',
        track: track,
      ),
    );
    await expectLater(participant.rePublishAllTracks(), throwsA(same(failure)));
  });

  group('full reconnect', () {
    setUp(() {
      room.engine.roomOptions = room.roomOptions.copyWith(recoverFailedTrackRepublish: true);
      expect(room.roomOptions.copyWith().recoverFailedTrackRepublish, isTrue);
    });

    test('republish failures do not stop other tracks or the reconnection', () async {
      final participant = room.localParticipant!;
      final tracks = [
        for (final id in ['local_audio_1', 'local_audio_2']) _FailingAudioTrack(id, StateError('republish failed')),
      ];
      for (final track in tracks) {
        participant.addTrackPublication(
          LocalTrackPublication<LocalAudioTrack>(
            participant: participant,
            info: remoteAudioTrack.clone()..sid = 'sid_${track.mediaStreamTrack.id}',
            track: track,
          ),
        );
      }

      final reconnected = room.events.waitFor<RoomReconnectedEvent>(duration: const Duration(seconds: 1));
      container.engine.events.emit(const EngineRestartedEvent());
      await reconnected;

      expect(tracks.map((track) => track.startAttempts), [1, 1]);
    });

    test('no reconnected event when the server closes the room while a track is republished', () async {
      final participant = room.localParticipant!;
      final gate = Completer<void>();
      final track = _FailingAudioTrack('local_audio_1', StateError('republish failed'), gate: gate);
      participant.addTrackPublication(
        LocalTrackPublication<LocalAudioTrack>(
          participant: participant,
          info: remoteAudioTrack.clone()..sid = 'sid_local_audio_1',
          track: track,
        ),
      );

      var reconnected = false;
      final unpublished = <LocalTrackUnpublishedEvent>[];
      final listener = room.createListener()
        ..on<RoomReconnectedEvent>((_) => reconnected = true)
        ..on<LocalTrackUnpublishedEvent>(unpublished.add);
      addTearDown(listener.dispose);
      container.engine.events.emit(const EngineRestartedEvent());
      ws.onData(
        lk_rtc.SignalResponse(
          leave: lk_rtc.LeaveRequest(
            action: lk_rtc.LeaveRequest_Action.DISCONNECT,
            reason: lk_models.DisconnectReason.ROOM_DELETED,
          ),
        ).writeToBuffer(),
      );
      await room.events.waitFor<RoomDisconnectedEvent>(duration: const Duration(seconds: 1));
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(track.startAttempts, 1);
      expect(reconnected, isFalse);
      expect(unpublished, isEmpty, reason: 'the disconnect ended the session');
    });

    test('a signal drop while a track is republished does not skip the remaining tracks', () async {
      final participant = room.localParticipant!;
      final gate = Completer<void>();
      final tracks = [
        _FailingAudioTrack('local_audio_1', StateError('republish failed'), gate: gate),
        _FailingAudioTrack('local_audio_2', StateError('republish failed')),
      ];
      for (final track in tracks) {
        participant.addTrackPublication(
          LocalTrackPublication<LocalAudioTrack>(
            participant: participant,
            info: remoteAudioTrack.clone()..sid = 'sid_${track.mediaStreamTrack.id}',
            track: track,
          ),
        );
      }

      container.engine.events.emit(const EngineRestartedEvent());
      // The signal socket drops while the first track is republished, and that republish fails before signaling
      // is back: the room reads disconnected, but the engine reconnects rather than closing.
      ws.onDispose();
      expect(room.connectionState, ConnectionState.disconnected);
      expect(container.engine.isClosed, isFalse);
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(tracks.map((track) => track.startAttempts), [1, 1]);
    });

    test('a track that fails to republish is reported as unpublished', () async {
      final participant = room.localParticipant!;
      final track = _FailingAudioTrack('local_audio_1', StateError('republish failed'));
      participant.addTrackPublication(
        LocalTrackPublication<LocalAudioTrack>(
          participant: participant,
          info: remoteAudioTrack.clone()..sid = 'sid_local_audio_1',
          track: track,
        ),
      );

      final unpublished = room.events.waitFor<LocalTrackUnpublishedEvent>(duration: const Duration(seconds: 1));
      container.engine.events.emit(const EngineRestartedEvent());
      final event = await unpublished;

      expect(event.publication.sid, 'sid_local_audio_1');
      expect(participant.isMicrophoneEnabled(), isFalse);
    });

    // Shaling AI fork patch: not in upstream #1302. It pins the half of the room's guard that the upstream tests
    // leave open: the engine is not closed, but the room is no longer connected.
    test('no reconnected event when the signal drops while a track is republished', () async {
      final participant = room.localParticipant!;
      final gate = Completer<void>();
      participant.addTrackPublication(
        LocalTrackPublication<LocalAudioTrack>(
          participant: participant,
          info: remoteAudioTrack.clone()..sid = 'sid_local_audio_1',
          track: _FailingAudioTrack('local_audio_1', StateError('republish failed'), gate: gate),
        ),
      );

      var reconnected = false;
      final listener = room.createListener()..on<RoomReconnectedEvent>((_) => reconnected = true);
      addTearDown(listener.dispose);
      container.engine.events.emit(const EngineRestartedEvent());
      ws.onDispose();
      expect(room.connectionState, ConnectionState.disconnected);
      expect(container.engine.isClosed, isFalse);
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(reconnected, isFalse, reason: 'the room is not connected, so it has not reconnected');
    });

    // Shaling AI fork patch: not in upstream #1302. A muted camera or microphone that stopped its capture has no
    // native track any more, so the native plugins reject it in addTransceiver. The tracks after it must still
    // come back.
    test('a track whose native track was released does not keep a later track unpublished', () async {
      final participant = room.localParticipant!;
      final released = _PublishableAudioTrack('released_audio');
      final live = _PublishableAudioTrack('live_audio');
      MockPeerConnection.releasedTrackIds.add('released_audio');
      addTearDown(MockPeerConnection.releasedTrackIds.clear);
      // The sender it still holds belongs to the peer connection the reconnect replaced. It is not this
      // connection's to remove.
      // Like the web implementation, this transceiver returns a new sender wrapper on every read.
      released.transceiver = _FreshSenderTransceiver(released.mediaStreamTrack);
      MockPeerConnection.senderCalls.clear();
      for (final track in [released, live]) {
        participant.addTrackPublication(
          LocalTrackPublication<LocalAudioTrack>(
            participant: participant,
            info: remoteAudioTrack.clone()..sid = 'sid_${track.mediaStreamTrack.id}',
            track: track,
          ),
        );
      }

      final unpublished = <LocalTrackUnpublishedEvent>[];
      var reconnected = false;
      final listener = room.createListener()
        ..on<LocalTrackUnpublishedEvent>(unpublished.add)
        ..on<RoomReconnectedEvent>((_) => reconnected = true);
      addTearDown(listener.dispose);
      container.engine.events.emit(const EngineRestartedEvent());
      // Each republish must reach addTransceiver.
      await _answerAddTrackRequestsUntil(ws, () => reconnected);

      expect(reconnected, isTrue, reason: 'the full reconnect never finished');
      expect(unpublished.map((event) => event.publication.track), [released]);
      expect(MockPeerConnection.senderCalls, ['addTransceiver:live_audio']);
      expect(participant.trackPublications.values.map((pub) => pub.track), [live]);
    });

    // Shaling AI fork patch: not in upstream #1302. A publish that fails after it added the track's sender leaves
    // that sender on the new peer connection; the next republish would negotiate it and send the track.
    test('the sender of a track that failed to republish is removed before the next track is republished', () async {
      final participant = room.localParticipant!;
      // The test has no WebRTC plugin, so the camera's publish fails in the first platform call after
      // addTransceiver.
      final camera = _PublishableVideoTrack('camera_video');
      final microphone = _PublishableAudioTrack('microphone_audio');
      MockPeerConnection.senderCalls.clear();
      participant.addTrackPublication(
        LocalTrackPublication<LocalVideoTrack>(
          participant: participant,
          info: remoteAudioTrack.clone()
            ..sid = 'sid_camera_video'
            ..type = lk_models.TrackType.VIDEO,
          track: camera,
        ),
      );
      participant.addTrackPublication(
        LocalTrackPublication<LocalAudioTrack>(
          participant: participant,
          info: remoteAudioTrack.clone()..sid = 'sid_microphone_audio',
          track: microphone,
        ),
      );

      final unpublished = <LocalTrackUnpublishedEvent>[];
      var reconnected = false;
      final listener = room.createListener()
        ..on<LocalTrackUnpublishedEvent>(unpublished.add)
        ..on<RoomReconnectedEvent>((_) => reconnected = true);
      addTearDown(listener.dispose);
      container.engine.events.emit(const EngineRestartedEvent());
      await _answerAddTrackRequestsUntil(ws, () => reconnected);

      expect(reconnected, isTrue, reason: 'the full reconnect never finished');
      expect(MockPeerConnection.senderCalls, [
        'addTransceiver:camera_video',
        'removeTrack:camera_video',
        'addTransceiver:microphone_audio',
      ]);
      expect(unpublished.map((event) => event.publication.track), [camera]);
      expect(participant.trackPublications.values.map((pub) => pub.track), [microphone]);
    });

    // Shaling AI fork patch: not in upstream #1302. Controls: a republish in which nothing fails is unchanged.
    test('tracks that republish are published again, in order, without an unpublished event', () async {
      final participant = room.localParticipant!;
      final tracks = [_PublishableAudioTrack('audio_1'), _PublishableAudioTrack('audio_2')];
      MockPeerConnection.senderCalls.clear();
      for (final track in tracks) {
        participant.addTrackPublication(
          LocalTrackPublication<LocalAudioTrack>(
            participant: participant,
            info: remoteAudioTrack.clone()..sid = 'sid_${track.mediaStreamTrack.id}',
            track: track,
          ),
        );
      }

      final published = <LocalTrackPublishedEvent>[];
      var unpublished = false;
      var reconnected = false;
      final listener = room.createListener()
        ..on<LocalTrackPublishedEvent>(published.add)
        ..on<LocalTrackUnpublishedEvent>((_) => unpublished = true)
        ..on<RoomReconnectedEvent>((_) => reconnected = true);
      addTearDown(listener.dispose);
      container.engine.events.emit(const EngineRestartedEvent());
      await _answerAddTrackRequestsUntil(ws, () => reconnected);

      expect(reconnected, isTrue, reason: 'the full reconnect never finished');
      expect(unpublished, isFalse);
      expect(published.map((event) => event.publication.track), tracks);
      expect(participant.trackPublications.values.map((pub) => pub.track), tracks);
      expect(MockPeerConnection.senderCalls, ['addTransceiver:audio_1', 'addTransceiver:audio_2']);
    });

    test('a muted track that kept its capture is republished as muted, without a capture restart', () async {
      final participant = room.localParticipant!;
      final track = _PublishableAudioTrack('muted_audio');
      await track.start();
      await track.mute(stopOnMute: false);
      expect((track.captureStarts, track.stops), (1, 0));
      participant.addTrackPublication(
        LocalTrackPublication<LocalAudioTrack>(
          participant: participant,
          info: remoteAudioTrack.clone()..sid = 'sid_muted_audio',
          track: track,
        ),
      );

      var unpublished = false;
      var reconnected = false;
      final listener = room.createListener()
        ..on<LocalTrackUnpublishedEvent>((_) => unpublished = true)
        ..on<RoomReconnectedEvent>((_) => reconnected = true);
      addTearDown(listener.dispose);
      container.engine.events.emit(const EngineRestartedEvent());
      await _answerAddTrackRequestsUntil(ws, () => reconnected);

      expect(reconnected, isTrue, reason: 'the full reconnect never finished');
      expect(unpublished, isFalse);
      expect(participant.trackPublications.values.map((pub) => pub.track), [track]);
      final requests = ws.sentData.map(lk_rtc.SignalRequest.fromBuffer).where((r) => r.hasAddTrack()).toList();
      expect(requests.map((r) => r.addTrack.muted), [true]);
      expect((track.captureStarts, track.stops), (1, 0), reason: 'the capture was neither released nor restarted');
      expect(track.isActive, isTrue);
    });

    test('a track still published after its republish fails is not reported as unpublished', () async {
      final participant = room.localParticipant!;
      final track = _OnPublishFailingAudioTrack('local_audio_1');
      participant.addTrackPublication(
        LocalTrackPublication<LocalAudioTrack>(
          participant: participant,
          info: remoteAudioTrack.clone()..sid = 'sid_local_audio_1',
          track: track,
        ),
      );

      var unpublished = false;
      final listener = room.createListener()..on<LocalTrackUnpublishedEvent>((_) => unpublished = true);
      addTearDown(listener.dispose);
      final reconnected = room.events.waitFor<RoomReconnectedEvent>(duration: const Duration(seconds: 1));
      container.engine.events.emit(const EngineRestartedEvent());
      // Answer the republish, so it registers the publication before onPublish fails.
      lk_rtc.AddTrackRequest? request;
      for (var i = 0; i < 100 && request == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        request = ws.sentData
            .map(lk_rtc.SignalRequest.fromBuffer)
            .where((r) => r.hasAddTrack())
            .map((r) => r.addTrack)
            .firstOrNull;
      }
      expect(request, isNotNull, reason: 'the SDK never sent an AddTrackRequest');
      ws.onData(
        lk_rtc.SignalResponse(
          trackPublished: lk_rtc.TrackPublishedResponse(
            cid: request!.cid,
            track: lk_models.TrackInfo(sid: 'sid_local_audio_1', type: lk_models.TrackType.AUDIO),
          ),
        ).writeToBuffer(),
      );
      await reconnected;

      expect(track.publishAttempts, 1);
      expect(participant.trackPublications.values.map((pub) => pub.track), [track]);
      expect(unpublished, isFalse);
    });
  });

  group('room updates', () {
    test('participant join', () async {
      final publicEventsStream = room.events.streamCtrl.stream.where((event) => event is! InternalEvent);

      expect(
        publicEventsStream,
        emitsInOrder(<Matcher>[
          predicate<ParticipantStateUpdatedEvent>((event) => event.participant.sid == remoteParticipantData.sid),
          predicate<ParticipantConnectedEvent>(
            (event) => event.participant.sid == remoteParticipantData.sid,
          ),
          predicate<TrackPublishedEvent>(
            (event) => event.participant.sid == remoteParticipantData.sid,
          ),
        ]),
      );

      ws.onData(participantJoinResponse.writeToBuffer());

      await room.events.waitFor<ParticipantConnectedEvent>(duration: const Duration(seconds: 1));
      expect(room.remoteParticipants.length, 1);
    });

    test('participant join with tracks populated before connected event', () async {
      // Track whether participant has tracks when connected event fires
      bool participantHadTracksOnConnect = false;
      int trackCountOnConnect = 0;

      // Listen for ParticipantConnectedEvent
      final cancel = room.events.on<ParticipantConnectedEvent>((event) {
        // Verify participant is fully populated with tracks
        trackCountOnConnect = event.participant.trackPublications.length;
        participantHadTracksOnConnect = trackCountOnConnect > 0;
      });

      // Send participant join with tracks
      ws.onData(participantJoinResponse.writeToBuffer());

      // Wait for connected event
      await room.events.waitFor<ParticipantConnectedEvent>(duration: const Duration(seconds: 1));

      // Clean up listener
      await cancel();

      // Verify participant had tracks when connected event was emitted
      expect(participantHadTracksOnConnect, isTrue,
          reason: 'Participant should have tracks when ParticipantConnectedEvent is emitted');
      expect(trackCountOnConnect, greaterThan(0),
          reason: 'Participant should have at least one track when connected event fires');

      // Verify the participant is in the room
      expect(room.remoteParticipants.length, 1);
    });

    test('participant disconnect', () async {
      ws.onData(participantJoinResponse.writeToBuffer());
      await room.events.waitFor<ParticipantConnectedEvent>(duration: const Duration(seconds: 1));

      ws.onData(participantDisconnectResponse.writeToBuffer());
      expect(
        room.events.streamCtrl.stream,
        emitsInOrder(<Matcher>[
          predicate<TrackUnpublishedEvent>((event) => event.participant.sid == remoteParticipantData.sid),
          predicate<ParticipantDisconnectedEvent>((event) => event.participant.sid == remoteParticipantData.sid),
        ]),
      );

      await room.events.waitFor<ParticipantDisconnectedEvent>(duration: const Duration(seconds: 1));
      expect(room.remoteParticipants.length, 0);
    });

    test('participant metadata changed', () async {
      ws.onData(participantJoinResponse.writeToBuffer());
      await room.events.waitFor<ParticipantConnectedEvent>(duration: const Duration(seconds: 1));

      ws.onData(participantMetadataChangedResponse.writeToBuffer());
      expect(
        room.events.streamCtrl.stream,
        emits(
          predicate<ParticipantMetadataUpdatedEvent>((event) =>
              event.participant.metadata == participantMetadataChangedResponse.update.participants[0].metadata),
        ),
      );
    });

    test('room metadata update', () async {
      expect(
        room.events.streamCtrl.stream,
        emits(predicate<RoomMetadataChangedEvent>((event) =>
            event.metadata == roomUpdateResponse.roomUpdate.room.metadata && room.metadata == event.metadata)),
      );
      ws.onData(roomUpdateResponse.writeToBuffer());
    });

    test('connection quality', () async {
      expect(
        room.events.streamCtrl.stream,
        emits(predicate<ParticipantConnectionQualityUpdatedEvent>((event) =>
            event.participant.sid == localParticipantData.sid &&
            event.connectionQuality == ConnectionQuality.excellent)),
      );
      ws.onData(connectionQualityResponse.writeToBuffer());
    });

    test('active speakers changed', () async {
      ws.onData(participantJoinResponse.writeToBuffer());
      await room.events.waitFor<ParticipantConnectedEvent>(duration: const Duration(seconds: 1));

      expect(
        room.events.streamCtrl.stream,
        emits(
          predicate<ActiveSpeakersChangedEvent>((event) => event.speakers[0].sid == remoteParticipantData.sid),
        ),
      );
      ws.onData(activeSpeakerResponse.writeToBuffer());
    });

    test('leave', () async {
      expect(room.events.streamCtrl.stream,
          emits(predicate<RoomDisconnectedEvent>((event) => event.reason == DisconnectReason.unknown)));
      ws.onData(leaveResponse.writeToBuffer());
    });

    test('tracks arriving before participant metadata are handled once metadata arrives', () async {
      final fakeStream = _FakeMediaStream('${remoteParticipantData.sid}|remote_stream');
      final fakeTrack = _FakeMediaStreamTrack(
        id: remoteAudioTrack.sid,
        kind: 'audio',
      );

      var subscriptionException = false;
      room.events.on<TrackSubscriptionExceptionEvent>((event) {
        subscriptionException = true;
      });

      // Emit onTrack before participant update arrives.
      container.engine.events.emit(EngineTrackAddedEvent(
        track: fakeTrack,
        stream: fakeStream,
        receiver: null,
      ));

      // Now deliver participant metadata.
      ws.onData(participantJoinResponse.writeToBuffer());

      // Track should eventually subscribe once metadata is available.
      final trackSubscribed = await room.events.waitFor<TrackSubscribedEvent>(
        duration: const Duration(seconds: 1),
      );

      expect(subscriptionException, isFalse, reason: 'Track subscription should not fail when metadata arrives later');
      expect(trackSubscribed.participant.sid, remoteParticipantData.sid);
      expect(trackSubscribed.publication.track, isNotNull);
    });
  });

  group('publish guards', () {
    test('concurrent setSourceEnabled serializes calls', () async {
      final lp = room.localParticipant!;

      // Both calls will fail (no camera hardware in test), but the
      // SerialRunner should serialize them — the second waits for the
      // first to complete before executing.
      final future1 = lp.setSourceEnabled(TrackSource.camera, true);
      final future2 = lp.setSourceEnabled(TrackSource.camera, true);

      // Both should fail with the same error (no camera), not with
      // duplicate track errors or unhandled exceptions.
      final results = await Future.wait([
        future1.catchError((_) => null),
        future2.catchError((_) => null),
      ]);

      // Both calls completed (didn't hang or deadlock).
      expect(results.length, 2);
    });
  });
}

class _FakeMediaStream extends rtc.MediaStream {
  final List<rtc.MediaStreamTrack> _tracks = [];

  _FakeMediaStream(String id) : super(id, 'fake-owner');

  @override
  bool? get active => true;

  @override
  Future<void> addTrack(rtc.MediaStreamTrack track, {bool addToNative = true}) async {
    _tracks.add(track);
  }

  @override
  Future<rtc.MediaStream> clone() async => _FakeMediaStream('${id}_clone');

  @override
  List<rtc.MediaStreamTrack> getAudioTracks() => _tracks.where((t) => t.kind == 'audio').toList();

  @override
  Future<void> getMediaTracks() async {}

  @override
  List<rtc.MediaStreamTrack> getTracks() => List<rtc.MediaStreamTrack>.from(_tracks);

  @override
  List<rtc.MediaStreamTrack> getVideoTracks() => _tracks.where((t) => t.kind == 'video').toList();

  @override
  Future<void> removeTrack(rtc.MediaStreamTrack track, {bool removeFromNative = true}) async {
    _tracks.remove(track);
  }
}

class _FakeMediaStreamTrack implements rtc.MediaStreamTrack {
  @override
  rtc.StreamTrackCallback? onEnded;

  @override
  rtc.StreamTrackCallback? onMute;

  @override
  rtc.StreamTrackCallback? onUnMute;

  @override
  bool enabled;

  @override
  final String id;

  @override
  final String kind;

  @override
  String? get label => '$kind-track';

  @override
  bool? get muted => false;

  _FakeMediaStreamTrack({
    required this.id,
    required this.kind,
    this.enabled = true,
  });

  @override
  Future<void> applyConstraints([Map<String, dynamic>? constraints]) async {}

  @override
  Future<rtc.MediaStreamTrack> clone() async => _FakeMediaStreamTrack(id: id, kind: kind, enabled: enabled);

  @override
  Future<void> dispose() async {}

  @override
  Future<void> adaptRes(int width, int height) async {}

  @override
  Map<String, dynamic> getConstraints() => const {};

  @override
  Map<String, dynamic> getSettings() => const {};

  @override
  Future<void> stop() async {}

  @override
  void enableSpeakerphone(bool enable) {}

  @override
  Future<ByteBuffer> captureFrame() {
    throw UnimplementedError();
  }

  @override
  Future<bool> hasTorch() async => false;

  @override
  Future<void> setTorch(bool torch) async {}

  @override
  Future<bool> switchCamera() async => false;

  @override
  String toString() => 'FakeMediaStreamTrack(id: $id, kind: $kind, enabled: $enabled)';
}

// Shaling AI fork patch: helper tracks of upstream #1302's tests.
/// Publishes, then fails in [onPublish], after the publication is registered.
class _OnPublishFailingAudioTrack extends LocalAudioTrack {
  int publishAttempts = 0;

  _OnPublishFailingAudioTrack(String id)
      : super(
          TrackSource.microphone,
          _FakeMediaStream('local_stream'),
          _FakeMediaStreamTrack(id: id, kind: 'audio'),
          const AudioCaptureOptions(),
        );

  @override
  Future<void> startCapture() async {}

  @override
  Future<bool> onPublish() async {
    publishAttempts++;
    await super.onPublish();
    throw StateError('processor failed');
  }
}

class _FailingAudioTrack extends LocalAudioTrack {
  final Object error;
  final Completer<void>? gate;
  int startAttempts = 0;

  _FailingAudioTrack(String id, this.error, {this.gate})
      : super(
          TrackSource.microphone,
          _FakeMediaStream('local_stream'),
          _FakeMediaStreamTrack(id: id, kind: 'audio'),
          const AudioCaptureOptions(),
        );

  @override
  Future<void> startCapture() async {
    startAttempts++;
    await gate?.future;
    throw error;
  }
}

// Shaling AI fork patch: helpers of the fork's full-reconnect tests.
/// Answers each AddTrackRequest the SDK sends as the server would, until [done] or a second has passed.
Future<void> _answerAddTrackRequestsUntil(MockWebSocketConnector ws, bool Function() done) async {
  final answered = <String>{};
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final requests =
        ws.sentData.map(lk_rtc.SignalRequest.fromBuffer).where((r) => r.hasAddTrack()).map((r) => r.addTrack).toList();
    for (final request in requests.where((r) => answered.add(r.cid))) {
      ws.onData(
        lk_rtc.SignalResponse(
          trackPublished: lk_rtc.TrackPublishedResponse(
            cid: request.cid,
            track: lk_models.TrackInfo(sid: 'sid_${request.cid}', type: request.type),
          ),
        ).writeToBuffer(),
      );
    }
  }
}

/// A camera track that publishes without a capture device.
class _PublishableVideoTrack extends LocalVideoTrack {
  _PublishableVideoTrack(String id)
      : super(
          TrackSource.camera,
          _FakeMediaStream('local_stream'),
          _FakeMediaStreamTrack(id: id, kind: 'video'),
          const CameraCaptureOptions(),
        );

  @override
  Future<void> startCapture() async {}
}

/// A transceiver of a replaced peer connection whose `sender` is a new wrapper on every read.
class _FreshSenderTransceiver implements rtc.RTCRtpTransceiver {
  _FreshSenderTransceiver(this._track);

  final rtc.MediaStreamTrack _track;

  @override
  rtc.RTCRtpSender get sender => MockRtpSender(_track);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A microphone track that publishes without a capture device, and counts its capture starts and stops.
class _PublishableAudioTrack extends LocalAudioTrack {
  int captureStarts = 0;
  int stops = 0;

  _PublishableAudioTrack(String id)
      : super(
          TrackSource.microphone,
          _FakeMediaStream('local_stream'),
          _FakeMediaStreamTrack(id: id, kind: 'audio'),
          const AudioCaptureOptions(),
        );

  @override
  Future<void> startCapture() async => captureStarts++;

  @override
  Future<bool> stop() async {
    stops++;
    return super.stop();
  }
}
