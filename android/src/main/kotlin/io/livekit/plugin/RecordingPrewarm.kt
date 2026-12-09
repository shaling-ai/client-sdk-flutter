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

package io.livekit.plugin

/**
 * Shaling AI fork patch: Android recording prewarm switch (see SHALING_PATCHES.md).
 *
 * Decides what `startLocalRecording` does and how a failure is reported. Kept free of Android
 * framework types so the decision is covered by JVM unit tests.
 */
internal object RecordingPrewarm {
  const val SKIP_ARGUMENT = "skipRecordingPrewarm"
  const val UNAVAILABLE_CODE = "prewarmSkipUnavailable"
  const val APPLY_FAILED_CODE = "applyFailed"

  /** The two native actions; the real implementation calls the audio device module. */
  interface Target {
    /** Stock: `JavaAudioDeviceModule.prewarmRecording(options)`. */
    fun prewarm()

    /** Switch ON: apply options + create the `AudioRecord`, no recording, no record thread. */
    fun prepareWithoutStartingRecording()
  }

  sealed class Outcome {
    object Prewarmed : Outcome()
    object Skipped : Outcome()
    data class Failed(val code: String, val message: String?) : Outcome()
  }

  fun run(skip: Boolean, target: Target): Outcome {
    if (!skip) {
      return try {
        target.prewarm()
        Outcome.Prewarmed
      } catch (error: Throwable) {
        Outcome.Failed(APPLY_FAILED_CODE, error.message)
      }
    }
    return try {
      target.prepareWithoutStartingRecording()
      Outcome.Skipped
    } catch (error: LinkageError) {
      // The same-package bridge is unusable (R8, ROM or AAR change): report it apart.
      Outcome.Failed(UNAVAILABLE_CODE, error.message)
    } catch (error: Throwable) {
      // AudioRecord creation failed (busy microphone, missing permission): same code as stock.
      Outcome.Failed(APPLY_FAILED_CODE, error.message)
    }
  }
}
