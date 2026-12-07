# Vosk (offline wake word) talks to its native library through JNA, which
# looks classes and members up by name at runtime: keep them from R8.
-keep class com.sun.jna.** { *; }
-keepclassmembers class * extends com.sun.jna.** { public *; }
-keep class org.vosk.** { *; }
-dontwarn java.awt.**
-dontwarn com.sun.jna.**

# Step 5 face recognition: TensorFlow Lite (tflite_flutter) refers to the
# optional GPU delegate classes; R8 must not fail on them nor strip the
# JNI-bound classes. ML Kit ships its own consumer rules.
-keep class org.tensorflow.lite.** { *; }
-dontwarn org.tensorflow.lite.gpu.**
-dontwarn org.tensorflow.lite.**
