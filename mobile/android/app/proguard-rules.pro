# Flutter engine & wrapper keep rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**
-keep class androidx.window.java.** { *; }
-keep class androidx.window.** { *; }

# Keep MainActivity and native security bridge
-keep class edu.saic.campus.saic_campus.MainActivity { *; }

# Flutter Secure Storage & Tink / Android Keystore
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.crypto.tink.**

# Biometric / local_auth
-keep class androidx.biometric.** { *; }
-keep class io.flutter.plugins.localauth.** { *; }

# SQLite / Drift native bindings
-keep class eu.simonbinder.sqlite3_flutter_libs.** { *; }

# Firebase Messaging & Core
-keep class com.google.firebase.** { *; }
-keepattributes *Annotation*

# Strip verbose and debug Android logs in release builds
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
}
