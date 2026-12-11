# SuvaMove R8 / ProGuard rules (no blanket -dontwarn)

# flutter_local_notifications: keep plugin classes, receivers, and Gson models used
# for serializing scheduled notifications across device reboots.
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keepclassmembers class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# flutter_tts: keep plugin classes invoked via platform channels and Android TTS callbacks.
-keep class com.tundralabs.fluttertts.** { *; }

# drift / sqlite3_flutter_libs: keep native JNI bindings and sqlite3 Java wrapper classes.
-keep class eu.simonbinder.sqlite3.** { *; }
-keep class org.sqlite.** { *; }
-keepclassmembers class * {
    native <methods>;
}

# firebase_auth & Google Play Services: keep Parcelables and auth credentials used via reflection.
-keep class com.google.firebase.auth.** { *; }
-keepnames class * implements android.os.Parcelable
-keepclassmembers class * implements android.os.Parcelable {
    public static final android.os.Parcelable$Creator *;
}

# OkHttp (pulled transitively by Play Services / Android transport): keep platform & suffix helpers if present.
-keepnames class okhttp3.internal.publicsuffix.PublicSuffixDatabase
