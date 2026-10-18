#!/bin/sh
# QRIS Ledger — emulator smoke test (POSIX sh, runs under dash).
#
# WHY THIS LIVES IN ITS OWN FILE: reactivecircus/android-emulator-runner
# executes the workflow `script:` block LINE BY LINE, each line as its own
# `sh -c '<line>'`. A multi-line `for` loop therefore dies with
# "Syntax error: end of file unexpected (expecting done") because the `for`
# line is executed without its `done`. Invoking this file as ONE line
# (`sh .github/workflows/smoke-test.sh`) keeps the loop in a single shell.
#
# What it checks: installs the APK the build job produced, launches the app,
# polls the UI dump until Home renders ("QRIS Ledger" + "Scan QRIS") or the
# fatal init-error screen appears ("Aplikasi gagal memuat"). Exits non-zero
# unless Home renders — this is the gate that stops untested APKs reaching
# Darren (the 2026-10-18 Pigeon-JNI / R8 crash was invisible to widget tests
# because JNI bindings only resolve on a real Android runtime).
set -eu

ls -lh apk/app-release.apk
adb install -r apk/app-release.apk
adb shell am start -n com.darren.qrisledger/.MainActivity

i=1
while [ "$i" -le 12 ]; do
  sleep 5
  adb shell uiautomator dump /sdcard/window_dump.xml >/dev/null 2>&1 || true
  adb pull /sdcard/window_dump.xml /tmp/window_dump.xml >/dev/null 2>&1 || true
  if [ -f /tmp/window_dump.xml ]; then
    if grep -q "Aplikasi gagal memuat" /tmp/window_dump.xml; then
      echo "FAIL: init-error screen shown"
      cat /tmp/window_dump.xml
      adb logcat -d | grep -E "NoSuchMethodError|FATAL EXCEPTION" | head -n 30 || true
      exit 1
    fi
    if grep -q "QRIS Ledger" /tmp/window_dump.xml && grep -q "Scan QRIS" /tmp/window_dump.xml; then
      echo "PASS: Home rendered"
      exit 0
    fi
  fi
  i=$((i + 1))
done

echo "FAIL: Home did not render within 60s"
cat /tmp/window_dump.xml || true
adb logcat -d | grep -E "NoSuchMethodError|FATAL EXCEPTION" | head -n 30 || true
exit 1
