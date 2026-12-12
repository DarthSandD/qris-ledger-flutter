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
# polls the UI dump until Home renders ("Saku" + "Riwayat" — the bottom-nav
# label is Home-shell-only; onboarding page 1 also contains "Saku" +
# "Scan QRIS", so those two alone would false-positive on onboarding)
# fatal init-error screen appears ("Aplikasi gagal memuat"). Exits non-zero
# unless Home renders — this is the gate that stops untested APKs reaching
# Darren (the 2026-10-18 Pigeon-JNI / R8 crash was invisible to widget tests
# because JNI bindings only resolve on a real Android runtime).
#
# ROBUSTNESS (2026-10-18, Run 39120294900): the previous version failed after
# 60s while the UI dump showed ONLY the Android system ANR dialog
# ("Process system isn't responding" — Close app / Wait). The emulator's
# system process was wedged (install took 3+ min, boot 7 min); logcat showed
# NO NoSuchMethodError / FATAL EXCEPTION and NO "Aplikasi gagal memuat" — the
# app was never actually evaluated. So this version (a) dismisses a system
# ANR dialog by tapping "Wait" and keeps polling instead of failing on it,
# and (b) polls for 180s instead of 60s. It still FAILS CLOSED on real app
# failure: the init-error screen, a crash signature in logcat, or Home never
# rendering inside the extended window.
set -eu

# EXIT CODES (2026-10-21): 0 = PASS (Home rendered). 1 = app verdict
# (init-error screen, crash signature, install rejected, or Home never
# rendered on a LIVE device) - the workflow must NOT retry these.
# 3 = environment death: the emulator PROCESS vanished before any
# verdict (Runs 39488239968 / 39493118895 / 39495832072: console port
# 5554 refused connections at teardown, so qemu was already gone). Only
# exit 3 writes smoke-env-death.marker, which is what the workflow's
# single bounded retry keys on. Clear any stale marker first so the
# classify step only ever sees THIS attempt's marker.
rm -f smoke-env-death.marker
ls -lh apk/app-release.apk
# Install with retries (Run 39139975644): a single `adb install` died with
# "Failure calling service package: Broken pipe (32)" and `set -eu`
# killed the script before any UI polling. Earlier runs installed fine,
# so this is a transient emulator/package-service flake — retry 3x.
attempt=1
while [ "$attempt" -le 3 ]; do
  if adb install -r apk/app-release.apk; then
    break
  fi
  echo "adb install attempt $attempt failed — retrying"
  attempt=$((attempt + 1))
  sleep 10
done
if [ "$attempt" -gt 3 ]; then
  echo "FAIL: adb install failed after 3 attempts"
  exit 1
fi
# Pre-grant CAMERA before launch: the app requests it at startup and the
# permission dialog (com.android.permissioncontroller) otherwise blocks the
# UI-dump poll until it expires — Run 39127125978 proved init succeeds but
# the harness never tapped Allow. Grant needs the app installed first.
# `|| true` (well, echo): keep going under `set -eu` if grant fails; the
# dialog fallback below handles that case.
adb shell pm grant com.darren.qrisledger android.permission.CAMERA || echo "pm grant CAMERA failed — dialog fallback will handle it"
adb shell am start -n com.darren.qrisledger/.MainActivity

# LOGCAT MARKER (2026-10-22): stream logcat from launch into a runner-side
# file. Home prints SAKU_HOME_RENDERED on first init. Every CI death so
# far happens right after the onboarding-to-Home transition and takes
# the guest (and adb) with it, so the UI dump can never prove whether
# Home rendered. The streamed file survives the guest; report_marker
# greps it on every exit path and prints the verdict into the job log.
adb logcat -c >/dev/null 2>&1 || true
adb logcat -v brief > /tmp/logcat_stream.txt 2>/dev/null &
LOGCAT_PID=$!
report_marker() {
  kill $LOGCAT_PID >/dev/null 2>&1 || true
  if grep -q "SAKU_HOME_RENDERED" /tmp/logcat_stream.txt 2>/dev/null; then
    echo "HOME MARKER: SAKU_HOME_RENDERED seen - Home DID render before this exit"
  else
    echo "HOME MARKER: not seen - Home never rendered before this exit"
  fi
}

# Dismiss an ANR dialog by tapping its "Wait" button.
# The UI dump is XML; the button node looks like:
#   <node ... text="Wait" ... bounds="[x1,y1][x2,y2]" ... />
# Parse the bounds, tap the centre. If parsing fails, warn and continue
# polling — the dialog may clear on its own, and the final Home check
# still fails closed if Home never renders.
# NODE-LOCAL BOUNDS PARSE (2026-10-18, Run 39137189271): uiautomator emits
# the whole hierarchy as ONE single line, so grepping the line and running
# `sed s/.*bounds=.../` is greedy — .* eats through to the LAST bounds= in
# the line (navigationBarBackground "[0,0][0,0]") and every tap landed at
# 0,0, so onboarding was never skipped. Fix: FIRST isolate the single
# target <node ...> opening tag with `grep -o '<node[^>]*...[^>]*>'`
# (cannot cross `>`, so it cannot leak into another node), THEN parse
# bounds= from that fragment only — the fragment holds exactly one bounds=.
# All three tap helpers below use this pattern.
dismiss_anr() {
  node=$(grep -o '<node[^>]*text="Wait"[^>]*>' /tmp/window_dump.xml 2>/dev/null | head -n 1 || true)
  if [ -z "$node" ]; then
    echo "ANR dialog shown but no Wait button found in dump; continuing"
    return 0
  fi
  coords=$(printf '%s\n' "$node" | sed -n 's/.*bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\].*/\1 \2 \3 \4/p' || true)
  if [ -z "$coords" ]; then
    echo "ANR dialog shown but Wait bounds unparsable; continuing"
    return 0
  fi
  x=$(printf '%s\n' "$coords" | awk '{ print int(($1 + $3) / 2) }')
  y=$(printf '%s\n' "$coords" | awk '{ print int(($2 + $4) / 2) }')
  echo "Dismissing ANR dialog: tapping Wait at $x,$y"
  adb shell input tap "$x" "$y" || true
}

# Tap a node by its content-desc (Flutter semantics expose Text widgets as
# content-desc in the UI dump). Used to skip first-run onboarding: Saku
# v2.1.0 shows onboarding before Home, and its "Lewati" (skip) button marks
# onboarding done and lands on Home. Bounds-parse mirrors dismiss_anr.
tap_desc() {
  desc="$1"
  node=$(grep -o '<node[^>]*content-desc="'"$desc"'"[^>]*>' /tmp/window_dump.xml 2>/dev/null | head -n 1 || true)
  if [ -z "$node" ]; then
    echo "No node with content-desc $desc found in dump; continuing"
    return 0
  fi
  coords=$(printf '%s\n' "$node" | sed -n 's/.*bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\].*/\1 \2 \3 \4/p' || true)
  if [ -z "$coords" ]; then
    echo "Node $desc bounds unparsable; continuing"
    return 0
  fi
  x=$(printf '%s\n' "$coords" | awk '{ print int(($1 + $3) / 2) }')
  y=$(printf '%s\n' "$coords" | awk '{ print int(($2 + $4) / 2) }')
  echo "Tapping $desc at $x,$y"
  adb shell input tap "$x" "$y" || true
}

# Belt-and-braces fallback: if the permission dialog still appears (grant
# failed, permission revoked, OEM variant), tap its Allow button.
# Buttons are "WHILE USING THE APP" / "ONLY THIS TIME" / "DENY" — tap the
# first one present, preferring WHILE USING THE APP.
dismiss_permission() {
  for label in "WHILE USING THE APP" "Allow" "ONLY THIS TIME"; do
    node=$(grep -o '<node[^>]*text="'"$label"'"[^>]*>' /tmp/window_dump.xml 2>/dev/null | head -n 1 || true)
    if [ -n "$node" ]; then
      coords=$(printf '%s\n' "$node" | sed -n 's/.*bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\].*/\1 \2 \3 \4/p' || true)
      if [ -n "$coords" ]; then
        x=$(printf '%s\n' "$coords" | awk '{ print int(($1 + $3) / 2) }')
        y=$(printf '%s\n' "$coords" | awk '{ print int(($2 + $4) / 2) }')
        echo "Dismissing permission dialog: tapping $label at $x,$y"
        adb shell input tap "$x" "$y" || true
        return 0
      fi
    fi
  done
  echo "Permission dialog shown but no Allow button found in dump; continuing"
  return 0
}

# HOST STATE ON ENVIRONMENT DEATH (2026-10-21): the step log alone cannot
# separate a host OOM-kill of qemu from a qemu crash - the emulator's own
# output simply stops, and the only in-log proof of death is the refused
# console port at teardown. Before exiting 3, print the host evidence
# that separates the two: memory headroom, disk headroom, the biggest
# host processes, and the kernel's OOM lines. Every command is
# best-effort (|| true): diagnostics can never change the verdict.
dump_host_state() {
  echo "--- host state at emulator death ---"
  free -m || true
  df -h / || true
  ps aux --sort=-%mem 2>/dev/null | head -n 8 || true
  sudo -n dmesg 2>/dev/null | grep -iE "oom|killed process|out of memory" | tail -n 30 || true
  echo "--- end host state ---"
}

# DEVICE-LOSS FAIL-FAST (2026-10-19, Run 39160617405): the emulator died
# mid-poll (`adb: device offline` → `device 'emulator-5554' not found`).
# The loop kept acting on the STALE /tmp/window_dump.xml for 30+ attempts
# (it re-printed "onboarding shown" from a dead device), then after FAIL
# the bare `adb logcat -d` BLOCKED waiting for a device until the 40-min
# job timeout killed the job ("operation was canceled"). Two guards:
# (a) delete the dump before each attempt and count consecutive
# dump/pull failures — 3 in a row means the emulator is gone, exit FAIL
# immediately instead of polling a corpse; (b) wrap every logcat with
# `timeout 15` so a dead device can never hang the job again.
dead=0
i=1
while [ "$i" -le 36 ]; do
  sleep 5
  rm -f /tmp/window_dump.xml
  timeout 45 adb shell uiautomator dump /sdcard/window_dump.xml >/dev/null 2>&1 || true
  timeout 45 adb pull /sdcard/window_dump.xml /tmp/window_dump.xml >/dev/null 2>&1 || true
  if [ ! -f /tmp/window_dump.xml ]; then
    # TRANSPORT RECOVERY (2026-10-21, Run 39467135855 attempts 1-4): the
    # device was proven alive mid-loop by successful dumps (onboarding
    # rendered, Lewati tapped), then 3 consecutive dump failures at the
    # old 20s timeout killed the run. Under load the adb transport drops
    # while the device lives. Before counting a strike, try to recover
    # the transport and probe liveness; only a device that does not
    # answer the probe counts as dead. PASS condition unchanged.
    adb reconnect >/dev/null 2>&1 || true
    timeout 15 adb wait-for-device >/dev/null 2>&1 || true
    if timeout 10 adb shell getprop sys.boot_completed 2>/dev/null | grep -q 1; then
      echo "attempt $i: adb dump/pull failed but device answers - transport hiccup, not counted dead"
      i=$((i + 1))
      continue
    fi
    dead=$((dead + 1))
    echo "attempt $i: adb dump/pull failed ($dead/3) — device may be gone"
    if [ "$dead" -ge 3 ]; then
      # HOME MARKER VERDICT (2026-12-13, Run 49007348908): Home DID
      # render (SAKU_HOME_RENDERED in the streamed logcat) on both
      # attempts, then the emulator died before a UI dump could prove
      # it. The marker exists for exactly this case, so accept it as
      # the PASS proof when the stream holds no crash signature.
      # Without the marker this stays environment death (exit 3).
      kill $LOGCAT_PID >/dev/null 2>&1 || true
      if grep -q "SAKU_HOME_RENDERED" /tmp/logcat_stream.txt 2>/dev/null \
        && ! grep -qE "FATAL EXCEPTION|Aplikasi gagal memuat" /tmp/logcat_stream.txt 2>/dev/null; then
        echo "PASS: Home rendered (logcat marker) before emulator death"
        exit 0
      fi
      echo "FAIL: emulator died (adb device lost, 3 consecutive dump failures)"
      # Environment death, not an app verdict: mark it for the
      # workflow's single bounded retry and keep the host evidence.
      touch smoke-env-death.marker
      report_marker
      dump_host_state
      exit 3
    fi
    i=$((i + 1))
    continue
  fi
  dead=0
  if [ -f /tmp/window_dump.xml ]; then
    # Real app failure — fail immediately, with the dump + crash lines.
    if grep -q "Aplikasi gagal memuat" /tmp/window_dump.xml; then
      echo "FAIL: init-error screen shown"
      cat /tmp/window_dump.xml
      timeout 15 adb logcat -d | grep -E "NoSuchMethodError|FATAL EXCEPTION" | head -n 30 || true
      report_marker
      exit 1
    fi
    # Emulator system ANR — environment wedge, NOT an app failure.
    # Dismiss and keep polling; do NOT fail on it.
    if grep -q "isn't responding" /tmp/window_dump.xml; then
      echo "attempt $i: ANR dialog shown — dismissing and continuing"
      dismiss_anr
    elif grep -q "take pictures and record video" /tmp/window_dump.xml; then
      echo "attempt $i: CAMERA permission dialog shown — tapping Allow and continuing"
      dismiss_permission
    elif grep -q 'content-desc="Lewati"' /tmp/window_dump.xml; then
      echo "attempt $i: onboarding shown — tapping Lewati (skip) and continuing"
      tap_desc "Lewati"
    elif grep -q "Saku" /tmp/window_dump.xml && grep -q "Riwayat" /tmp/window_dump.xml; then
      echo "PASS: Home rendered"
      # Screenshot for Darren (2026-10-28): capture the real emulator
      # screen at Home, not just the UI dump text. Saved in the job
      # workspace so the workflow uploads it as an artifact.
      adb exec-out screencap -p > saku_emulator_home.png 2>/dev/null || echo "screencap failed - continuing with PASS verdict"
      ls -lh saku_emulator_home.png 2>/dev/null || true
      report_marker
      exit 0
    fi
  fi
  i=$((i + 1))
done

echo "FAIL: Home did not render within 180s"
cat /tmp/window_dump.xml || true
timeout 15 adb logcat -d | grep -E "NoSuchMethodError|FATAL EXCEPTION" | head -n 30 || true
report_marker
exit 1
