// Copyright 2026 LiveKit, Inc.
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

@Timeout(Duration(seconds: 5))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'package:livekit_client/src/core/transport.dart' show Transport;
import 'package:livekit_client/src/options.dart' show ConnectOptions;
import '../mock/peerconnection_mock.dart';

/// A peer connection whose remote description takes a while to read, the way
/// a platform call does when the native side is busy.
class _SlowRemoteDescriptionPeerConnection extends MockPeerConnection {
  @override
  Future<rtc.RTCSessionDescription?> getRemoteDescription() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return super.getRemoteDescription();
  }
}

void main() {
  group('Transport.negotiate', () {
    test('sends an offer that was requested while the answer to the previous one is applied', () async {
      final pc = _SlowRemoteDescriptionPeerConnection();
      final transport = await Transport.create(
        (Map<String, dynamic> configuration, [Map<String, dynamic>? constraints]) async => pc,
        connectOptions: const ConnectOptions(),
      );
      addTearDown(transport.dispose);
      final offers = <rtc.RTCSessionDescription>[];
      transport.onOffer = offers.add;

      // The first track is offered and waits for its answer.
      await transport.createAndSendOffer();
      expect(offers, hasLength(1));

      // A second track asks for an offer while the first one is still pending,
      // and the answer lands before that request has finished deciding to wait.
      final second = transport.createAndSendOffer();
      await transport.setRemoteDescription(rtc.RTCSessionDescription('v=0', 'answer'));
      await second;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(offers, hasLength(2), reason: 'the second track was never offered');
      expect(transport.renegotiate, isFalse);
    });
  });
}
