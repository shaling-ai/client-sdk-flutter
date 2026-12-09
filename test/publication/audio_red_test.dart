// Copyright 2026 Shaling AI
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

import 'package:flutter_test/flutter_test.dart';

import 'package:livekit_client/livekit_client.dart';
import 'package:livekit_client/src/core/engine.dart';
import 'package:livekit_client/src/proto/livekit_models.pb.dart' as models;
import 'package:livekit_client/src/proto/livekit_rtc.pb.dart' as rtc;
import '../mock/e2ee_fake_manager.dart';

class _RecordingEngine extends Engine {
  _RecordingEngine(RoomOptions options) : super(connectOptions: const ConnectOptions(), roomOptions: options);

  late rtc.AddTrackRequest request;
  final captured = StateError('Captured publish request before negotiation');

  @override
  Future<models.TrackInfo> addTrack(rtc.AddTrackRequest req) async {
    request = req;
    throw captured;
  }
}

class _AudioTrack extends Fake implements LocalAudioTrack {
  @override
  AudioPublishOptions? get lastPublishOptions => null;
  @override
  String getCid() => 'test-mic';
  @override
  TrackType get kind => TrackType.AUDIO;
  @override
  TrackSource get source => TrackSource.microphone;
  @override
  bool get muted => false;
  @override
  bool get isActive => true;
  @override
  Future<bool> start() async => false;
}

class _Room extends Room {
  _Room({required super.engine, required this.e2eeManager});

  @override
  final E2EEManager? e2eeManager;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (label, options, encrypted, expectedDisableRed) in [
    ('room default', null, false, false),
    ('enabled', const AudioPublishOptions(red: true), false, false),
    ('disabled', const AudioPublishOptions(red: false), false, true),
    ('unspecified', const AudioPublishOptions(red: null), false, false),
    ('encrypted, enabled', const AudioPublishOptions(red: true), true, true),
    ('encrypted, disabled', const AudioPublishOptions(red: false), true, true),
  ]) {
    for (final mode in ['stock', 'per-room', 'global']) {
      test('microphone publication signals the RED preference ($label, mode=$mode)', () async {
        if (mode == 'global') {
          LocalParticipant.useCorrectAudioRedSignaling = true;
          addTearDown(() => LocalParticipant.useCorrectAudioRedSignaling = false);
        }
        final engine = _RecordingEngine(RoomOptions(useCorrectAudioRedSignaling: mode == 'per-room'));
        final room = _Room(
          engine: engine,
          e2eeManager: encrypted ? TestE2EEManager() : null,
        );
        addTearDown(room.dispose);
        final participant = await LocalParticipant.createFromInfo(
          room: room,
          info: models.ParticipantInfo(sid: 'PA_test', identity: 'test'),
        );
        addTearDown(participant.dispose);

        await expectLater(
            participant.publishAudioTrack(_AudioTrack(), publishOptions: options), throwsA(same(engine.captured)));
        expect(engine.request.disableRed, mode != 'stock' ? expectedDisableRed : encrypted || (options?.red ?? true));
      });
    }
  }
}
