# Keep Flutter embedding and plugin entry points reachable by Android.
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.plugins.** { *; }
-keepattributes *Annotation*
