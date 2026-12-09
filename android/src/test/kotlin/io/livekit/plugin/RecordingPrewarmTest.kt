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

import kotlin.test.Test
import kotlin.test.assertEquals

// Shaling AI fork patch: Android recording prewarm switch (see SHALING_PATCHES.md).
class RecordingPrewarmTest {
  private class FakeTarget(
    private val prewarmError: Throwable? = null,
    private val prepareError: Throwable? = null,
  ) : RecordingPrewarm.Target {
    val calls = mutableListOf<String>()

    override fun prewarm() {
      calls += "prewarm"
      prewarmError?.let { throw it }
    }

    override fun prepareWithoutStartingRecording() {
      calls += "prepare"
      prepareError?.let { throw it }
    }
  }

  @Test
  fun stockPrewarmsAndNeverPrepares() {
    val target = FakeTarget()
    assertEquals(RecordingPrewarm.Outcome.Prewarmed, RecordingPrewarm.run(false, target))
    assertEquals(listOf("prewarm"), target.calls)
  }

  @Test
  fun stockFailureKeepsApplyFailed() {
    val target = FakeTarget(prewarmError = AssertionError("Expected condition to be true"))
    assertEquals(
      RecordingPrewarm.Outcome.Failed("applyFailed", "Expected condition to be true"),
      RecordingPrewarm.run(false, target),
    )
  }

  @Test
  fun skipPreparesAndNeverPrewarms() {
    val target = FakeTarget()
    assertEquals(RecordingPrewarm.Outcome.Skipped, RecordingPrewarm.run(true, target))
    assertEquals(listOf("prepare"), target.calls)
  }

  @Test
  fun skipAudioRecordFailureUsesTheStockCode() {
    val target = FakeTarget(prepareError = IllegalStateException("AudioRecord could not be created"))
    assertEquals(
      RecordingPrewarm.Outcome.Failed("applyFailed", "AudioRecord could not be created"),
      RecordingPrewarm.run(true, target),
    )
  }

  @Test
  fun skipPermissionFailureUsesTheStockCode() {
    val target = FakeTarget(prepareError = SecurityException("RECORD_AUDIO"))
    assertEquals(
      RecordingPrewarm.Outcome.Failed("applyFailed", "RECORD_AUDIO"),
      RecordingPrewarm.run(true, target),
    )
  }

  @Test
  fun skipLinkageErrorIsReportedApart() {
    val target = FakeTarget(prepareError = IllegalAccessError("inaccessible"))
    assertEquals(
      RecordingPrewarm.Outcome.Failed("prewarmSkipUnavailable", "inaccessible"),
      RecordingPrewarm.run(true, target),
    )
    // A missing method after an AAR change is a LinkageError too.
    assertEquals(
      RecordingPrewarm.Outcome.Failed("prewarmSkipUnavailable", "gone"),
      RecordingPrewarm.run(true, FakeTarget(prepareError = NoSuchMethodError("gone"))),
    )
  }
}
