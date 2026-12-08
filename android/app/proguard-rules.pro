# Jitsi Meet SDK / WebRTC.
-keep class org.jitsi.meet.** { *; }
-keep class org.jitsi.meet.sdk.** { *; }
-keep class org.webrtc.** { *; }
-dontwarn org.webrtc.**
-dontwarn org.jitsi.**

# flutter_callkit_incoming keeps its model keys via reflection.
-keep class com.hiennv.flutter_callkit_incoming.** { *; }

# Custom WebRTC call screen (flutter_webrtc).
-keep class com.cloudwebrtc.webrtc.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn com.cloudwebrtc.webrtc.**

# Tika mimetypes pulled by open_filex/file_picker.
-dontwarn org.apache.tika.**
