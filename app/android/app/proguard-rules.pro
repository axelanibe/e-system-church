# OCR ML Kit, script latin seulement (ocr_recu_io.dart).
# Le plugin google_mlkit_text_recognition embarque le modèle latin
# (implementation) et déclare les autres scripts en compileOnly.
# R8 échoue donc sur leurs classes absentes, jamais appelées ici.
# Garder l'OCR latin intact, ignorer seulement les scripts absents.
-keep class com.google.mlkit.vision.text.latin.** { *; }
-keep class com.google.mlkit.vision.text.TextRecognition { *; }
-keep class com.google.mlkit.vision.text.TextRecognizer { *; }
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
