# Flutter and the plugins bring their own rules. These are the exceptions.

# flutter_secure_storage encrypts with Tink, which reads its messages by reflection.
-keepclassmembers class * extends com.google.crypto.tink.shaded.protobuf.GeneratedMessageLite {
  <fields>;
}

# ML Kit mentions scripts that AURA does not include. It reads Latin letters.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
