# Release shrinking rules.

# ML Kit text recognition: the plugin can create readers for Chinese, Hindi
# (Devanagari), Japanese and Korean, but CamCopy only ships the reader models
# it uses. The others are missing on purpose.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# ML Kit starts its parts by looking up class names listed in the manifest
# and calling their no-argument constructor. R8 cannot see those calls and
# removes the constructors, so text reading fails in release builds only.
# Keep exactly those constructors.
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
}
