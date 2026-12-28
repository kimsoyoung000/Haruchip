# ==============================================================================
# HaruChip Android Release R8 / ProGuard Rules
# - Flutter Engine / Plugins
# - ML Kit Korean Text Recognition (영수증 OCR)
# - Social Login SDKs (Google / Kakao / Naver)
# - Home Widget & Secure Storage
# ==============================================================================

# --- 1. 공통 애노테이션 / 제네릭 / 직렬화 보존 ---
-keepattributes *Annotation*
-keepattributes Signature
-keepattributes InnerClasses
-keepattributes EnclosingMethod
-keepattributes Exceptions
-keepattributes SourceFile,LineNumberTable

-keep class androidx.annotation.Keep
-keep @androidx.annotation.Keep class * { *; }
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}

# --- 2. Flutter 기본 보존 규칙 ---
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# --- 3. HaruChip 네이티브 엔트리 / 홈 위젯 / OCR MethodChannel ---
-keep class com.haruchip.app.MainActivity { *; }
-keep class com.haruchip.app.**Widget* { *; }
-keep class com.haruchip.app.**ConfigureActivity { *; }
-keep class es.antonborri.home_widget.** { *; }

# --- 4. ML Kit Korean OCR (com.google.mlkit:text-recognition-korean) ---
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_bundled_common.** { *; }
-keep class com.google.android.libraries.vision.visionkit.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.internal.mlkit_**
-dontwarn com.google.android.libraries.vision.visionkit.**

# --- 5. 소셜 로그인 SDK (Kakao / Naver / Google Sign-In) ---
# Kakao Flutter SDK
-keep class com.kakao.sdk.** { *; }
-keep class com.kakao.sdk.flutter.** { *; }
-dontwarn com.kakao.sdk.**

# Naver Login SDK (flutter_naver_login)
-keep class com.navercorp.nid.** { *; }
-keep class com.nhn.android.** { *; }
-keep class com.yoonjaepark.flutter_naver_login.** { *; }
-dontwarn com.navercorp.nid.**
-dontwarn com.nhn.android.**

# Google Sign-In & Android Credential Manager
-keep class com.google.android.gms.auth.** { *; }
-keep class com.google.android.gms.common.** { *; }
-keep class androidx.credentials.** { *; }
-keep class com.google.android.libraries.identity.googleid.** { *; }
-dontwarn com.google.android.gms.**
-dontwarn androidx.credentials.**

# --- 6. Secure Storage (Tink) / Gson / Retrofit / OkHttp ---
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class com.google.crypto.tink.** { *; }
-keep class com.google.gson.** { *; }
-keepclassmembers class * {
    @com.google.gson.annotations.SerializedName <fields>;
}
-dontwarn retrofit2.**
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn javax.annotation.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
-dontwarn java.lang.invoke.StringConcatFactory

# --- 7. Kotlin / Parcelable / Serializable ---
-keep class kotlin.Metadata { *; }
-keepclassmembers class * implements android.os.Parcelable {
    public static final ** CREATOR;
}
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}
