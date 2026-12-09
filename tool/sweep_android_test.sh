#!/bin/sh
# The camera-roll sweep's device tests on an ANDROID emulator (F-125 S5,
# F-138): the iOS scripts' counterpart, over MediaStore, ML Kit and WorkManager.
#
#   tool/sweep_android_test.sh bridge    # integration_test/sweep_bridge_test.dart:
#                                        # granted, then limited, then denied
#   eval "$(tool/emu_alt.sh env)"        # after `tool/emu_alt.sh up`
#   tool/sweep_android_test.sh service   # integration_test/sweep_service_test.dart
#   tool/sweep_android_test.sh tray      # integration_test/sweep_tray_test.dart
#   tool/sweep_android_test.sh away      # integration_test/sweep_android_away_test.dart
#
# Needs one booted emulator (`adb devices`; ANDROID_SERIAL picks among
# several). It
#   1. pushes the four test photos (tool/sweep_test_photos.py) into Pictures/;
#      MediaStore indexes them and reads DATE_TAKEN from their EXIF; for
#      `bridge` the blank one again, into Pictures/Screenshots/, which the
#      channel takes as a candidate unread;
#   2. installs the debug app with every runtime permission granted (`-g`), so
#      `flutter test`'s own install is an UPDATE and keeps READ_MEDIA_IMAGES
#      (the iOS scripts' reason for installing first, in Android's terms);
#   3. runs the test, and acts on what it prints:
#      bridge   after the full-access run, Android 14's partial access
#               (READ_MEDIA_VISUAL_USER_SELECTED alone: the bridge's
#               `limited`) and no access (`denied`) are set with `pm`, and the
#               refusal half runs under each, as tool/sweep_bridge_test.sh
#               does on iOS;
#      service  when the test asks for a photo (a file in the app's cache/),
#               pushes sweep-dense.jpg again into DCIM/Camera/: a new
#               MediaStore row under the same DISPLAY_NAME, so the same key
#               (INV-14), as a re-import is on iOS;
#      tray     on SWEEP:ADD-PHOTO pushes sweep-live.jpg into DCIM/Camera/,
#               the photo the change observer must bring in; the fresh filing
#               must LAND (a refusal passes the test, not this script);
#      away     clears the app's data, runs the hold proxy
#               (tool/sweep_hold_proxy.py), then the test four times with
#               --no-uninstall, so the ledger and WorkManager carry over:
#               `kill` — on SWEEP:KILL the app goes home and is SIGKILLed
#               mid-upload, and WorkManager must run the upload again with the
#               app dead (the proxy's second arrival); `after` — the next
#               launch; `background` — on SWEEP:AWAY-READY the same, then the
#               periodic work is forced (`cmd jobscheduler run -f`), so a pass
#               runs in an engine the JOB started (the test makes the work
#               due now and the emulator is unplugged until then, so it
#               cannot run early); `check` — the next launch
#               reads what it did. Before each kill the test's runner is ended
#               first: `flutter test` force-stops the app as it exits, which
#               would take its jobs out of JobScheduler;
#   4. removes the extra photos on exit.
set -e
. "$(dirname "$0")/_emu_defines.sh"

what="${1:?usage: tool/sweep_android_test.sh bridge|service|tray|away}"
case "$what" in
  bridge) test=integration_test/sweep_bridge_test.dart; defines="--dart-define=SWEEP_BRIDGE_PHASE=granted" ;;
  service) emu_assert_ours; test=integration_test/sweep_service_test.dart; defines="$EMU_DEFINES" ;;
  tray) emu_assert_ours; test=integration_test/sweep_tray_test.dart; defines="$EMU_DEFINES" ;;
  away) emu_assert_ours; test=integration_test/sweep_android_away_test.dart; defines="$EMU_DEFINES" ;;
  *) echo "tool: bridge, service, tray or away, not '$what'" >&2; exit 1 ;;
esac
# adb is in the SDK that local.properties names, which is seldom on PATH.
command -v adb >/dev/null ||
  PATH="$(sed -n 's/^sdk.dir=//p' "$REPO/android/local.properties")/platform-tools:$PATH"
serial="${ANDROID_SERIAL:-$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')}"
[ -n "$serial" ] || { echo "tool: no Android device is booted" >&2; exit 1; }
export ANDROID_SERIAL="$serial"
pkg=xp.NoteLetter.Flutter
again=/sdcard/DCIM/Camera/sweep-dense.jpg
live=/sdcard/DCIM/Camera/sweep-live.jpg
shot=/sdcard/Pictures/Screenshots/Screenshot_sweep-blank.jpg

scan() {  # Ask MediaStore to index what was pushed; FUSE usually has already.
  adb shell content call --uri content://media --method scan_volume --arg external_primary \
    >/dev/null 2>&1 || true
}

photos="$(mktemp -d)"
logs="$(mktemp -d -t nl-sweep-android)"
watcher=""
proxy=""
cleanup() {
  # Under set -e a failing command here ends the trap early: the watcher has
  # usually exited already, so its kill fails.
  if [ -n "$watcher" ]; then kill "$watcher" 2>/dev/null || true; fi
  if [ -n "$proxy" ]; then kill "$proxy" 2>/dev/null || true; fi
  rm -rf "$photos"
  adb shell rm -f "$again" "$live" "$shot" >/dev/null 2>&1 || true
  adb shell dumpsys battery reset >/dev/null 2>&1 || true
  scan
}
trap cleanup EXIT

python3 "$REPO/tool/sweep_test_photos.py" "$photos" >/dev/null
python3 "$REPO/tool/sweep_test_photos.py" "$photos/live" --live >/dev/null
adb shell mkdir -p /sdcard/Pictures /sdcard/DCIM/Camera
adb shell rm -f "$again" "$live"
for f in "$photos"/*.jpg; do adb push "$f" "/sdcard/Pictures/$(basename "$f")" >/dev/null; done
if [ "$what" = bridge ]; then
  adb shell mkdir -p /sdcard/Pictures/Screenshots
  adb push "$photos/sweep-blank.jpg" "$shot" >/dev/null
fi
scan
echo "tool: pushed $(ls "$photos"/*.jpg | wc -l | tr -d ' ') photos to $serial"

cd "$REPO"
build_and_install() {  # <extra define>…
  # shellcheck disable=SC2086
  flutter build apk --debug -t "$test" $defines "$@"
  adb install -r -g build/app/outputs/flutter-apk/app-debug.apk >/dev/null
  echo "tool: installed with every runtime permission granted"
}

# The test in the background, its output in "$logs/$1.log"; `$!` is its pid.
start_test() {  # <name> <flutter test argument>…
  name="$1"; shift
  # shellcheck disable=SC2086
  flutter test "$test" -d "$serial" --timeout none $defines "$@" >"$logs/$name.log" 2>&1 &
}

# Waits for the test to print <marker>; 0 when it did, 1 when the test ended first.
await_marker() {  # <log> <pid> <marker>
  while ! grep -qF "$3" "$1"; do
    kill -0 "$2" 2>/dev/null || return 1
    sleep 1
  done
}

show() {  # <log>
  grep -E 'sweep [a-z]+:|SWEEP|DEVICE-RUN|tests? passed|Some tests failed|EXCEPTION|Expected|Actual|reason|timed out' "$1" | cut -c1-300 || true
}

# Ends a test's runner where it stands, before the app. `flutter test`
# FORCE-STOPS the app as it exits, and a force-stop takes the app's jobs out
# of JobScheduler and leaves the package stopped until it is launched again —
# which the system's own reclaiming of a process never does.
end_runner() {  # <runner pid>
  pkill -9 -P "$1" 2>/dev/null || true
  kill -9 "$1" 2>/dev/null || true
}

# Home, then SIGKILL, as the low-memory killer ends a process in the
# background: WorkManager's jobs stay with JobScheduler.
kill_app() {
  adb shell input keyevent KEYCODE_HOME
  sleep 2
  app_pid="$(adb shell pidof "$pkg" | tr -d '\r')"
  [ -n "$app_pid" ] || { echo "tool: $pkg is not running" >&2; return 1; }
  adb shell run-as "$pkg" kill -9 "$app_pid"
  for _ in $(seq 1 20); do
    [ "$(adb shell pidof "$pkg" | tr -d '\r')" != "$app_pid" ] && break
    sleep 0.5
  done
  if adb shell dumpsys package "$pkg" | grep -q 'stopped=true'; then
    echo "tool: $pkg was force-stopped: its jobs are gone" >&2
    return 1
  fi
  echo "tool: killed $pkg (pid $app_pid) at $(date +%s), not stopped"
}

# How often WorkManager has started the sweep's periodic work (attempts plus
# finished periods), read from its own database; empty when it holds none.
periodic_starts() {
  d="$(mktemp -d)"
  for f in androidx.work.workdb androidx.work.workdb-wal androidx.work.workdb-shm; do
    adb exec-out run-as "$pkg" cat "no_backup/$f" >"$d/$f" 2>/dev/null || true
  done
  sqlite3 "$d/androidx.work.workdb" "select w.run_attempt_count + w.period_count
    from workspec w join workname n on n.work_spec_id = w.id
    where n.name = 'xp.NoteLetter.Flutter.camerasweep.refresh' and w.state = 0;" 2>/dev/null
  rm -rf "$d"
}

activity_state() {
  if adb shell dumpsys activity activities | grep -E 'ResumedActivity|mFocusedApp' | grep -q "$pkg"; then
    echo "an activity in front"
  else
    echo "no activity in front"
  fi
}

case "$what" in
bridge)
  build_and_install
  # shellcheck disable=SC2086
  flutter test "$test" -d "$serial" --timeout none $defines
  # `flutter test` uninstalls the app when it ends, so each refusal phase
  # installs its own build with every permission, takes away what the phase
  # names, and lets the test's own install — an update — keep that state.
  refusal() {  # <phase> <permission to keep, or none>
    flutter build apk --debug -t "$test" --dart-define=SWEEP_BRIDGE_PHASE="$1"
    adb install -r -g build/app/outputs/flutter-apk/app-debug.apk >/dev/null
    adb shell pm revoke "$pkg" android.permission.READ_MEDIA_IMAGES
    if [ "$2" = none ]; then
      adb shell pm revoke "$pkg" android.permission.READ_MEDIA_VISUAL_USER_SELECTED
    fi
    echo "tool: $1 access (kept: $2)"
    flutter test "$test" -d "$serial" --timeout none --dart-define=SWEEP_BRIDGE_PHASE="$1"
  }
  refusal limited android.permission.READ_MEDIA_VISUAL_USER_SELECTED
  refusal denied none
  ;;

service)
  build_and_install
  (
    for _ in $(seq 1 900); do
      # Dart's systemTemp is cache/ or code_cache/, by engine version.
      if adb shell run-as "$pkg" ls cache/sweep-take-a-photo >/dev/null 2>&1 ||
         adb shell run-as "$pkg" ls code_cache/sweep-take-a-photo >/dev/null 2>&1; then
        adb shell run-as "$pkg" rm -f cache/sweep-take-a-photo code_cache/sweep-take-a-photo
        adb push "$photos/sweep-dense.jpg" "$again" >/dev/null
        scan
        echo "tool: took a photo ($again) for the change-token pass"
        exit 0
      fi
      sleep 1
    done
  ) &
  watcher=$!
  # shellcheck disable=SC2086
  flutter test "$test" -d "$serial" --timeout none $defines
  ;;

tray)
  build_and_install
  start_test tray
  pid=$!
  if await_marker "$logs/tray.log" "$pid" 'SWEEP:ADD-PHOTO'; then
    adb push "$photos/live/sweep-live.jpg" "$live" >/dev/null
    scan
    echo "tool: added sweep-live.jpg while the app runs"
  fi
  set +e; wait "$pid"; rc=$?; set -e
  show "$logs/tray.log"
  echo "tool: log kept at $logs/tray.log (exit $rc)"
  [ "$rc" = 0 ] || exit "$rc"
  grep -q 'a fresh photo filed: its upload LANDED' "$logs/tray.log" ||
    { echo "tool: the fresh filing did not land" >&2; exit 1; }
  ;;

away)
  port="${NL_SWEEP_PROXY_PORT:-8697}"
  python3 "$REPO/tool/sweep_hold_proxy.py" "$port" "$logs/proxy.log" &
  proxy=$!
  sleep 1
  # The emulator reaches the Mac's loopback at 10.0.2.2.
  defines="$defines --dart-define=SWEEP_HOLD_PROXY=http://10.0.2.2:$port"
  # The phase is a file in the app's files/, not a define, so one build serves
  # all four runs: each later `flutter test` finds it built and installed.
  # (`adb shell` joins its arguments into one remote line: the quotes are the device shell's.)
  phase() { adb shell "run-as $pkg sh -c 'mkdir -p files && echo $1 > files/sweep-away-phase'"; }
  arrivals() { curl -s "localhost:$port/arrivals" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))'; }

  # ── kill: SIGKILL mid-upload ────────────────────────────────────────────
  # From cleared data: no earlier run's ledger, notes or WorkManager rows.
  adb shell pm clear "$pkg" >/dev/null 2>&1 || true
  build_and_install
  phase kill
  start_test kill --no-uninstall
  runner=$!
  if ! await_marker "$logs/kill.log" "$runner" 'SWEEP:KILL'; then
    show "$logs/kill.log"; echo "tool: the kill phase ended before SWEEP:KILL" >&2; exit 1
  fi
  end_runner "$runner"
  kill_app
  show "$logs/kill.log"
  echo "tool: waiting for WorkManager to run the upload again, the app dead"
  for _ in $(seq 1 300); do
    [ "$(arrivals)" -ge 2 ] && break
    sleep 1
  done
  n="$(arrivals)"
  [ "$n" -ge 2 ] || { echo "tool: the upload never ran again ($n arrival(s))" >&2; exit 1; }
  echo "tool: the upload ran again with the app dead ($(activity_state)); waiting for it to land"
  for _ in $(seq 1 120); do
    [ "$(wc -l <"$logs/proxy.log" | tr -d ' ')" -ge 2 ] && break
    sleep 1
  done
  cat "$logs/proxy.log"
  sleep 5  # the worker writes its result down

  # ── after: the next launch ──────────────────────────────────────────────
  phase after
  start_test after --no-uninstall
  pid=$!
  set +e; wait "$pid"; rc=$?; set -e
  show "$logs/after.log"
  [ "$rc" = 0 ] || { echo "tool: log kept at $logs/after.log" >&2; exit "$rc"; }

  # ── background: the periodic work, forced, with the app dead ────────────
  # Unplugged and discharging, the work the test makes due cannot run while
  # the app is alive: it asks for a charger. (Unplugged alone, the emulator
  # still reports status 2, charging, and JobScheduler ran it at once.) A
  # forced job runs whatever its constraints say.
  adb shell dumpsys battery unplug
  adb shell dumpsys battery set status 3
  phase background
  start_test background --no-uninstall
  runner=$!
  if ! await_marker "$logs/background.log" "$runner" 'SWEEP:AWAY-READY'; then
    show "$logs/background.log"; echo "tool: the background phase ended before SWEEP:AWAY-READY" >&2; exit 1
  fi
  end_runner "$runner"
  kill_app
  show "$logs/background.log"
  # The periodic work is the one job of ours that asks for a charger.
  job="$(adb shell dumpsys jobscheduler | awk -v p="$pkg/" '
    /^ *JOB #/ { id = ""; if (index($0, p)) { split($2, a, "/"); id = a[2]; sub(":", "", id) } }
    id != "" && /Required constraints:/ && /CHARGING/ { print id; exit }')"
  [ -n "$job" ] || { echo "tool: no periodic job of $pkg in JobScheduler" >&2; exit 1; }
  before="$(periodic_starts)"
  [ "$before" = 0 ] ||
    { echo "tool: the periodic work had started ('$before') before the app was killed" >&2; exit 1; }
  adb logcat -c
  echo "tool: forcing job $job ($(activity_state); pid '$(adb shell pidof "$pkg" | tr -d '\r')')"
  adb shell cmd jobscheduler run -f "$pkg" "$job"
  ran=""
  for _ in $(seq 1 300); do
    # One spec per tag: a second (`NoteLetter:W`) would replace the first.
    ran="$(adb logcat -d -s NoteLetter:I | grep -E 'camera sweep background' | tail -1)"
    [ -n "$ran" ] && break
    sleep 1
  done
  [ -n "$ran" ] || { echo "tool: no background pass in 300 s" >&2; exit 1; }
  echo "tool: $ran"
  # The pass ran in the process JobScheduler started for the job, and in no other.
  for_job="$(adb logcat -d -s ActivityManager:I | grep -F "for service {$pkg/androidx.work.impl.background.systemjob.SystemJobService}" |
    sed -n 's/.*Start proc \([0-9]*\):.*/\1/p' | head -1)"
  passed_in="$(printf '%s\n' "$ran" | awk '{print $3}')"  # threadtime: date time pid tid
  echo "tool: JobScheduler started process $for_job for the job; the pass ran in $passed_in"
  [ -n "$for_job" ] && [ "$for_job" = "$passed_in" ] ||
    { echo "tool: the pass did not run in the process the job started" >&2; exit 1; }
  echo "tool: during the pass: $(activity_state); pid '$(adb shell pidof "$pkg" | tr -d '\r')'"
  # The pass's own answer, not a word in it: every summary counts "failed 0".
  case "$ran" in *"ran=true"*) ;; *) echo "tool: the pass did not run" >&2; exit 1 ;; esac
  sleep 10  # its uploads land and are written down

  # ── check: the next launch reads what the pass did ──────────────────────
  phase check
  start_test check --no-uninstall
  pid=$!
  set +e; wait "$pid"; rc=$?; set -e
  show "$logs/check.log"
  echo "tool: logs kept in $logs (exit $rc)"
  exit "$rc"
  ;;
esac
