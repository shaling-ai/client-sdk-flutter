/*
 * Copyright 2026 Shaling AI
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package org.webrtc.audio;

import androidx.annotation.Nullable;

/**
 * Shaling AI fork patch: Android recording prewarm switch (see SHALING_PATCHES.md).
 *
 * <p>Does the first two steps of {@link JavaAudioDeviceModule#prewarmRecording(AudioProcessingOptions)}
 * and not the third: apply the platform audio processing options and create the
 * {@code AudioRecord}, but do not start recording or the Java record thread. WebRTC then starts
 * both from native {@code StartRecording}, after native {@code InitRecording} has stored its buffer
 * size, so a record thread can no longer deliver a 0-frame buffer before that
 * (livekit/libwebrtc#358).
 *
 * <p>It lives in package {@code org.webrtc.audio} because {@code WebRtcAudioRecord} and
 * {@code applyPlatformAudioProcessingOptions} are package-private. The consumer R8 rules of this
 * plugin keep it in this package.
 */
public final class LKRecordingPrewarmAccess {
  private LKRecordingPrewarmAccess() {}

  /**
   * @throws IllegalStateException when the {@code AudioRecord} cannot be created, the same failure
   *     that {@code prewarmRecording} reports today (there through an {@code AssertionError}).
   */
  public static void prepareWithoutStartingRecording(
      JavaAudioDeviceModule audioDeviceModule, @Nullable AudioProcessingOptions options) {
    WebRtcAudioRecord audioInput = audioDeviceModule.audioInput;
    audioInput.applyPlatformAudioProcessingOptions(options);
    if (!audioInput.initRecordingIfNeeded()) {
      throw new IllegalStateException("AudioRecord could not be created");
    }
  }
}
