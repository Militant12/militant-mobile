# Flutter Rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
# Les composants différés du Play Store (non utilisés) tireraient des références à
# Google Play Core, refusées par F-Droid : on ne les force pas à rester.
-keep class !io.flutter.embedding.android.FlutterPlayStoreSplitApplication,!io.flutter.embedding.engine.deferredcomponents.PlayStoreDeferredComponentManager**,io.flutter.embedding.** { *; }
-keep class io.flutter.provider.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep Flutter methods
-dontwarn io.flutter.embedding.**

# Keep OneSignal
-keep class com.onesignal.** { *; }

# Keep LiveKit / WebRTC
-keep class io.livekit.** { *; }
-keep class org.webrtc.** { *; }
