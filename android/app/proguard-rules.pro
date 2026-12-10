# Release shrinking rules.

# ML Kit starts its parts by looking up class names listed in the manifest
# and calling their no-argument constructor. R8 cannot see those calls and
# removes the constructors, so text reading fails in release builds only.
# Keep exactly those constructors.
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
}
