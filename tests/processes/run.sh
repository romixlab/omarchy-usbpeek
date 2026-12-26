#!/bin/sh
# Runs shell.qml once for each way in which the watch can behave, all at the same time.
set -eu
here=$(dirname "$(realpath "$0")")
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
cp "$here/shell.qml" "$here/../../Usb.qml" "$here/../../Model.js" "$work"

run() {
  # The limit on memory ends a run whose output is not limited.
  ( ulimit -v 8000000; FAKE_WATCH=$1 PATH="$here:$PATH" QT_QPA_PLATFORM=offscreen timeout 30 qs --no-color -p "$work" ) >"$work/log-$2" 2>&1 || true
}
run "" normal & run hang hang & run flood flood &
wait

failed=0
for log in "$work"/log-*; do
  grep -E 'PASS|FAIL|ERROR' "$log" || true
  grep -q 'ALL PASSED' "$log" || { cat "$log"; failed=1; }
done
exit $failed
