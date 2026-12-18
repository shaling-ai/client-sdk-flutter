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

// Modified by Shaling AI in 2026: record the messages the SDK sends
// (see SHALING_PATCHES.md). Not part of upstream livekit/client-sdk-flutter.

import 'package:livekit_client/src/options.dart';
import 'package:livekit_client/src/support/websocket.dart';

class MockWebSocket extends LiveKitWebSocket {
  // Shaling AI fork patch: upstream's mock records what the SDK sends.
  MockWebSocket(this._connector);

  final MockWebSocketConnector _connector;

  @override
  void send(List<int> data) => _connector.sentData.add(data);
}

class MockWebSocketConnector {
  WebSocketEventHandlers? handlers;
  Uri? uri;
  Map<String, String>? headers;
  NetworkOptions? networkOptions;
  Object? connectError;

  // Shaling AI fork patch: upstream's mock records what the SDK sends.
  /// Every message the SDK sent, over any socket this connector opened.
  final List<List<int>> sentData = [];

  WebSocketOnData get onData => handlers!.onData!;

  WebSocketOnDispose get onDispose => handlers!.onDispose!;

  WebSocketOnError get onError => handlers!.onError!;

  Future<LiveKitWebSocket> connect(
    Uri uri, {
    WebSocketEventHandlers? options,
    Map<String, String>? headers,
    NetworkOptions? networkOptions = const NetworkOptions(),
  }) async {
    this.uri = uri;
    this.headers = headers;
    this.networkOptions = networkOptions;

    final error = connectError;
    if (error != null) {
      throw error;
    }

    handlers = options;
    // Shaling AI fork patch: the socket reports what it sends to this connector.
    return MockWebSocket(this);
  }
}
