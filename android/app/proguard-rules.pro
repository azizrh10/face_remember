# Keep ML Kit & GMS Vision classes for face detection in release builds
-keep class com.google.mlkit.** { *; }
-keep class com.google.mlkit.vision.face.** { *; }
-keep class com.google.mlkit.vision.common.** { *; }
-keep class com.google.android.gms.** { *; }
-keep interface com.google.android.gms.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**

# Keep TensorFlow Lite native bindings and TFLite Flutter
-keep class org.tensorflow.lite.** { *; }
-keep interface org.tensorflow.lite.** { *; }
-keep class org.tensorflow.tflite_flutter.** { *; }
-keep interface org.tensorflow.tflite_flutter.** { *; }
-dontwarn org.tensorflow.lite.**
-dontwarn org.tensorflow.tflite_flutter.**

# Keep CameraX native bindings & Image processing
-keep class androidx.camera.** { *; }
-keep interface androidx.camera.** { *; }
-dontwarn androidx.camera.**

# Keep SQLite native bindings
-keep class com.tekartik.sqflite.** { *; }
-dontwarn com.tekartik.sqflite.**

# Keep Firebase
-keep class com.google.firebase.** { *; }
-dontwarn com.google.firebase.**
