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

// Shaling AI fork patch: Android recording prewarm switch (see SHALING_PATCHES.md).

import 'package:flutter/services.dart' show PlatformException;

import 'package:flutter_test/flutter_test.dart';

import 'package:livekit_client/livekit_client.dart';

void main() {
  final processing = <String, dynamic>{
    'echoCancellation': true,
    'echoCancellationMode': 'auto',
    'noiseSuppression': true,
  };

  tearDown(() {
    LocalAudioTrack.shouldSkipAndroidRecordingPrewarm = null;
    LocalAudioTrack.androidRecordingPrewarmErrorObserver = null;
  });

  group('startLocalRecordingArguments', () {
    test('Android with the switch on adds the skip key and keeps every option', () {
      final args = startLocalRecordingArguments(processing, isAndroid: true, skipAndroidPrewarm: true);
      expect(args['skipRecordingPrewarm'], isTrue);
      expect(Map<String, dynamic>.from(args)..remove('skipRecordingPrewarm'), equals(processing));
    });

    test('Android with the switch off sends exactly the stock arguments', () {
      final args = startLocalRecordingArguments(processing, isAndroid: true, skipAndroidPrewarm: false);
      expect(args, equals(processing));
      expect(args.containsKey('skipRecordingPrewarm'), isFalse);
    });

    test('other platforms never see the key', () {
      final args = startLocalRecordingArguments(processing, isAndroid: false, skipAndroidPrewarm: true);
      expect(args, equals(processing));
    });

    test('does not mutate the processing map', () {
      startLocalRecordingArguments(processing, isAndroid: true, skipAndroidPrewarm: true);
      expect(processing.containsKey('skipRecordingPrewarm'), isFalse);
    });
  });

  group('readSkipAndroidRecordingPrewarm', () {
    test('no callback is stock', () {
      expect(LocalAudioTrack.readSkipAndroidRecordingPrewarm(), isFalse);
    });

    test('returns what the callback returns, read on every call', () {
      var value = false;
      var calls = 0;
      LocalAudioTrack.shouldSkipAndroidRecordingPrewarm = () {
        calls++;
        return value;
      };
      expect(LocalAudioTrack.readSkipAndroidRecordingPrewarm(), isFalse);
      value = true;
      expect(LocalAudioTrack.readSkipAndroidRecordingPrewarm(), isTrue);
      value = false;
      expect(LocalAudioTrack.readSkipAndroidRecordingPrewarm(), isFalse);
      expect(calls, 3);
    });

    test('a callback that throws is stock and does not throw', () {
      LocalAudioTrack.shouldSkipAndroidRecordingPrewarm = () => throw StateError('boom');
      expect(LocalAudioTrack.readSkipAndroidRecordingPrewarm(), isFalse);
    });
  });

  group('startLocalRecordingFailure', () {
    test('prewarm-skip unavailable notifies the observer once and keeps the code in the message', () {
      final seen = <String>[];
      LocalAudioTrack.androidRecordingPrewarmErrorObserver = (code, message) => seen.add('$code|$message');
      final error = startLocalRecordingFailure(PlatformException(
        code: androidRecordingPrewarmSkipUnavailableCode,
        message: "Method 'initRecordingIfNeeded' is inaccessible",
      ));
      expect(seen, ["prewarmSkipUnavailable|Method 'initRecordingIfNeeded' is inaccessible"]);
      expect(error.reason, AudioProcessingFailureReason.unknown);
      expect(error.message, "prewarmSkipUnavailable: Method 'initRecordingIfNeeded' is inaccessible");
    });

    test('prewarm-skip unavailable with an empty message still carries the code', () {
      final error = startLocalRecordingFailure(PlatformException(code: androidRecordingPrewarmSkipUnavailableCode));
      expect(error.message, 'prewarmSkipUnavailable');
    });

    test('an observer that throws does not change the thrown exception', () {
      LocalAudioTrack.androidRecordingPrewarmErrorObserver = (_, __) => throw StateError('boom');
      final error = startLocalRecordingFailure(
        PlatformException(code: androidRecordingPrewarmSkipUnavailableCode, message: 'x'),
      );
      expect(error.message, 'prewarmSkipUnavailable: x');
    });

    test('stock codes map as before and never notify the observer', () {
      var calls = 0;
      LocalAudioTrack.androidRecordingPrewarmErrorObserver = (_, __) => calls++;
      final applyFailed = startLocalRecordingFailure(
        PlatformException(code: 'applyFailed', message: 'Expected condition to be true'),
      );
      expect(applyFailed.reason, AudioProcessingFailureReason.applyFailed);
      expect(applyFailed.message, 'Expected condition to be true');
      final unavailable = startLocalRecordingFailure(PlatformException(code: 'rejectedPlatformUnavailable'));
      expect(unavailable.reason, AudioProcessingFailureReason.platformUnavailable);
      expect(calls, 0);
    });
  });
}
