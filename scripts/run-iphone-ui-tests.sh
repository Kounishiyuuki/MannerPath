#!/usr/bin/env bash
# iPhone UI tests (MannerPathUITests) against a local Worker with the published Taito fixture.
#
# Everything the app cannot do for itself is prepared here with simctl, never in app code:
# a fresh simulator, Japanese locale, a fixed location in Taito, location permission,
# appearance, text size, a stopped Worker, and a reinstalled app. Each phase runs the test
# class that expects that state. Needs no signing team, no device, no network beyond localhost.
#
# Result bundles (with screenshots) go to $MANNERPATH_UI_RESULTS (default: a temp directory).
set -euo pipefail
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$script_dir/.."

project=apps/apple/MannerPath/MannerPath.xcodeproj
bundle_id=com.kounishiyuuki.MannerPath
ui_port="${MANNERPATH_UI_PORT:-8787}"
if [[ ! "$ui_port" =~ ^[0-9]{4,5}$ ]] || (( 10#$ui_port < 1024 || 10#$ui_port > 65535 )); then
  echo "MANNERPATH_UI_PORT must be an unprivileged local TCP port" >&2
  exit 2
fi
ui_origin="http://127.0.0.1:$ui_port"
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  exec python3 "$script_dir/apple-workload-lock.py" --script "$script_dir/run-iphone-ui-tests.sh" "$@"
fi
results="${MANNERPATH_UI_RESULTS:-$(mktemp -d -t mannerpath-ui)}"
derived="$results/DerivedData"
worker_log="$results/worker.log"
failed_phases=()
worker_pid=""
mkdir -p "$results"
# Wrangler's metrics/update checks reach the internet and have hung setup indefinitely.
export WRANGLER_SEND_METRICS=false

kill_tree() {
  local child
  for child in $(pgrep -P "$1"); do kill_tree "$child"; done
  kill -TERM "$1" 2>/dev/null || true
}

# Runs a command with a hard time limit (macOS has no timeout(1)); returns 124 when exceeded.
bounded() {
  local seconds=$1 label=$2 pid waited=0
  shift 2
  "$@" &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if (( waited >= seconds )); then
      echo "$label exceeded ${seconds}s; stopping it" >&2
      kill_tree "$pid"
      wait "$pid" 2>/dev/null || true
      return 124
    fi
    sleep 1
    waited=$((waited + 1))
  done
  wait "$pid"
}

# The shared gate checked xcodebuild under the lock, before any setup or Simulator creation.
if lsof -nP -iTCP:"$ui_port" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "UI-test port is already in use; leave its owner running and select MANNERPATH_UI_PORT" >&2
  exit 3
fi

sim=$(xcrun simctl create mannerpath-ui-tests "iPhone 17")
cleanup() {
  [[ -n "$worker_pid" ]] && kill_tree "$worker_pid"
  xcrun simctl delete "$sim" 2>/dev/null || true
}
trap cleanup EXIT

xcrun simctl boot "$sim"
xcrun simctl spawn "$sim" defaults write -g AppleLanguages -array ja-JP
xcrun simctl spawn "$sim" defaults write -g AppleLocale ja_JP
xcrun simctl location "$sim" set 35.7118,139.7775

start_worker() {
  (cd services/api && npm run --silent dev -- --port "$ui_port" "$@" >>"$worker_log" 2>&1) &
  worker_pid=$!
  for _ in $(seq 60); do
    curl -fsS "$ui_origin/v1/config" >/dev/null 2>&1 && return 0
    sleep 1
  done
  echo "Local Worker did not start; see $worker_log" >&2
  exit 1
}

stop_worker() {
  [[ -n "$worker_pid" ]] && kill_tree "$worker_pid"
  worker_pid=""
  sleep 2
}

setup_data() {
  cd services/api
  npm run --silent local:migrate && npm run --silent local:registry && npm run --silent local:pipeline
}
bounded 300 "Local data setup" setup_data >"$results/setup.log" 2>&1 </dev/null


bounded 1200 "build-for-testing" xcodebuild build-for-testing -quiet \
  -project "$project" -scheme MannerPathUITests \
  -destination "id=$sim" -derivedDataPath "$derived" \
  MANNERPATH_API_BASE_URL="$ui_origin"

app_path=$(find "$derived/Build/Products" -maxdepth 2 -name MannerPath.app -path "*iphonesimulator*" | head -1)

fresh_install() {
  xcrun simctl uninstall "$sim" "$bundle_id" 2>/dev/null || true
  xcrun simctl install "$sim" "$app_path"
}

run_phase() {
  local phase=$1; shift
  # MP_UI_PHASES="primary-flows visual-audit" reruns only those phases after a failure has been isolated.
  if [ -n "${MP_UI_PHASES:-}" ] && [[ " $MP_UI_PHASES " != *" $phase "* ]]; then echo "==> UI tests: $phase (skipped)"; return 0; fi
  echo "==> UI tests: $phase"
  # Re-apply the fixed location: a long-booted simulator can stop delivering it.
  xcrun simctl location "$sim" set 35.7118,139.7775
  TEST_RUNNER_MP_PHASE="$phase" bounded 1800 "UI phase $phase" xcodebuild test-without-building \
    -project "$project" -scheme MannerPathUITests \
    -destination "id=$sim" -derivedDataPath "${phase_derived:-$derived}" \
    -resultBundlePath "$results/$phase.xcresult" \
    -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 300 \
    "$@" || failed_phases+=("$phase")
}

start_worker

fresh_install
run_phase first-launch -only-testing:MannerPathUITests/A_FirstLaunchUITests
run_phase not-determined -only-testing:MannerPathUITests/F_LocationNotDeterminedUITests

xcrun simctl privacy "$sim" grant location "$bundle_id"
run_phase light -only-testing:MannerPathUITests/B_OnlineUITests
# Photo-report form flow against the DEBUG-only report stack (-uiTestPhotoReport): no report or photo is sent anywhere.
# Two phases: together the 27 tests took 1790 s when all passed (RC run 2026-11-14), so the 1800 s phase bound killed
# the last test and left an unreadable result bundle.
run_phase photo-report -only-testing:MannerPathUITests/I_PhotoReportFlowUITests
run_phase report-submission -only-testing:MannerPathUITests/J_ReportSubmissionUXUITests
run_phase destination-search -only-testing:MannerPathUITests/DestinationSearchUITests
run_phase primary-flows -only-testing:MannerPathUITests/N_PrimaryFlowUITests

# v1.0 Release layout: the same app built with reports compiled off (ReportFeature), against the same Worker.
if [ -z "${MP_UI_PHASES:-}" ] || [[ " $MP_UI_PHASES " == *" reports-off "* ]]; then
  bounded 1200 "build-for-testing (reports off)" xcodebuild build-for-testing -quiet \
    -project "$project" -scheme MannerPathUITests \
    -destination "id=$sim" -derivedDataPath "$derived-reports-off" \
    MANNERPATH_API_BASE_URL="$ui_origin" MANNERPATH_REPORTS_ENABLED=NO || failed_phases+=("reports-off-build")
  phase_derived="$derived-reports-off" run_phase reports-off -only-testing:MannerPathUITests/K_ReportsOffUITests
  xcrun simctl uninstall "$sim" "$bundle_id" 2>/dev/null || true
  xcrun simctl install "$sim" "$app_path"
  # A reinstall drops the location grant that the later phases (dark, large text) depend on.
  xcrun simctl privacy "$sim" grant location "$bundle_id"
fi

xcrun simctl ui "$sim" appearance dark
run_phase dark \
  -only-testing:MannerPathUITests/B_OnlineUITests/testNearbyLoadedShowsMapAndFirstResultWithoutScrolling \
  -only-testing:MannerPathUITests/B_OnlineUITests/testListRowOpensDetailWithKeySections \
  -only-testing:MannerPathUITests/B_OnlineUITests/testDataAndPrivacyFullPage \
  -only-testing:MannerPathUITests/J_ReportSubmissionUXUITests/testNewApplicantSeesRequirementsThenOneReceiptPendingReview
xcrun simctl ui "$sim" appearance light

xcrun simctl ui "$sim" content_size accessibility-extra-extra-extra-large
run_phase large-text \
  -only-testing:MannerPathUITests/B_OnlineUITests/testNearbyLoadedShowsMapAndFirstResultWithoutScrolling \
  -only-testing:MannerPathUITests/B_OnlineUITests/testSelectedSummaryIsCompleteAtLargeText \
  -only-testing:MannerPathUITests/B_OnlineUITests/testListRowOpensDetailWithKeySections \
  -only-testing:MannerPathUITests/B_OnlineUITests/testDataAndPrivacyFullPage
xcrun simctl ui "$sim" content_size large

stop_worker
run_phase offline-cached -only-testing:MannerPathUITests/C_OfflineWithCacheUITests

fresh_install
xcrun simctl privacy "$sim" grant location "$bundle_id"
run_phase clean-offline -only-testing:MannerPathUITests/D_CleanOfflineUITests

xcrun simctl privacy "$sim" revoke location "$bundle_id"
run_phase denied -only-testing:MannerPathUITests/E_LocationDeniedUITests

# Visual audit: states the Taito fixture never produces (areaApproximate, communityReported), added by
# services/api/scripts/local-ui-fixture.ts to a disposable copy of the local state, never the default one.
fixture_state=services/api/.wrangler/state.ui-fixture
rm -rf "$fixture_state"
cp -R services/api/.wrangler/state "$fixture_state"
# The copied Workers cache still holds tiles the earlier phases read (max-age=60, stale-while-revalidate=300), so the
# fixture Worker would serve them without the fixture spots for minutes. Only D1 is the fixture's input.
rm -rf "$fixture_state/v3/cache"
fixture_db=""
for f in "$fixture_state"/v3/d1/miniflare-D1DatabaseObject/*.sqlite; do
  sqlite3 "$f" "SELECT 1 FROM spots LIMIT 1" >/dev/null 2>&1 && fixture_db=$f && break
done
(cd services/api && node --experimental-strip-types --experimental-sqlite --no-warnings \
  scripts/local-ui-fixture.ts "${fixture_db#services/api/}") >>"$results/setup.log" 2>&1
start_worker --persist-to .wrangler/state.ui-fixture
if ! curl -fsS "$ui_origin/v1/tiles/14/14553/6449" | grep -q '"locationPrecision":"areaApproximate"'; then
  echo "Fixture Worker does not serve the areaApproximate fixture spot; see $results/setup.log" >&2
  exit 1
fi
fresh_install
xcrun simctl privacy "$sim" grant location "$bundle_id"
# The directions test hands off to Apple Maps. Maps has never run on this new Simulator, and its first-run location
# prompt kept Maps out of the foreground (and covered MannerPath's rows); granting location here avoids the prompt.
xcrun simctl privacy "$sim" grant location com.apple.Maps
run_phase visual-audit -only-testing:MannerPathUITests/G_VisualAuditUITests
stop_worker

echo "Result bundles: $results"
if (( ${#failed_phases[@]} )); then
  echo "Failed phases: ${failed_phases[*]}" >&2
  exit 1
fi
echo "All iPhone UI test phases passed."
