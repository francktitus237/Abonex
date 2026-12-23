# ── google_mlkit_text_recognition ──────────────────────────────
# Le plugin référence les options des scripts non latin
# (chinois, devanagari, japonais, coréen) en compileOnly —
# leurs classes sont absentes en release et font échouer R8.
# On ne garde que le modèle latin embarqué.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# Classes ML Kit communes utilisées via réflexion/platform channel.
-keep class com.google.mlkit.** { *; }
-keep class com.google.mlkit_nl.** { *; }

# ── flutter_local_notifications ────────────────────────────────
-keep class com.dexterous.** { *; }
