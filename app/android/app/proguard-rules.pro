# Flutter wrapper
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }

# local_auth / AndroidX biometric
-keep class androidx.biometric.** { *; }

# printing / pdf plugin
-keep class net.nfet.flutter.printing.** { *; }

# Suppress warnings for optional Play Core split-install APIs referenced by Flutter
-dontwarn com.google.android.play.core.**
