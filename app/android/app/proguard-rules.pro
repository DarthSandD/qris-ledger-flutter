# QRIS Ledger — ProGuard / R8 keep rules.
#
# WHY THIS FILE EXISTS (2026-10-18, proven by dex inspection of the CI APK):
# shared_preferences_android 2.5.0 uses Pigeon with useJni:true. Its Dart code
# (messages.g.jni.dart) resolves Java methods via JNI GetMethodID with
# LITERAL signatures, e.g.
#   getAll(Ljava/lang/String;Ljava/util/List;Lkotlin/coroutines/Continuation;)Ljava/lang/Object;
# The plugin ships NO consumer ProGuard rules, so R8 renamed
# kotlin.coroutines.Continuation -> Z2/d in the release dex. At runtime the
# JNI lookup for the original signature failed with NoSuchMethodError and
# the app showed "Aplikasi gagal memuat" on first launch. Widget tests never
# catch this: they mock the old MethodChannel and JNI bindings only resolve
# on a real Android runtime (hence the CI emulator smoke test job).
#
# These keeps preserve exactly the JNI-visible surface: the Pigeon
# registrar/API class + method names in the plugin package, and the binary
# name of kotlin.coroutines.Continuation, which appears in JNI signatures.

# Pigeon JNI entry points (registrars, APIs, Pigeon options/results).
-keep class io.flutter.plugins.sharedpreferences.** { *; }

# JNI signatures reference this type by its binary name
# (kotlin/coroutines/Continuation). Keep the name; shrinking is still allowed.
-keepnames class kotlin.coroutines.Continuation
