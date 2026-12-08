# Shaling AI fork patch: Android recording prewarm switch (see SHALING_PATCHES.md).
# LKRecordingPrewarmAccess must stay in package org.webrtc.audio to reach package-private
# WebRtcAudioRecord members; do not let R8 repackage, rename or inline it away.
-keep class org.webrtc.audio.LKRecordingPrewarmAccess { *; }
-keepclassmembers class org.webrtc.audio.WebRtcAudioRecord {
    void applyPlatformAudioProcessingOptions(org.webrtc.audio.AudioProcessingOptions);
    boolean initRecordingIfNeeded();
}
-keepclassmembers class org.webrtc.audio.JavaAudioDeviceModule {
    public final org.webrtc.audio.WebRtcAudioRecord audioInput;
}
