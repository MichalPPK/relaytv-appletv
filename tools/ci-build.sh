#!/bin/bash
# Builds or tests one scheme without signing. Compile errors and failed tests are shown on the GitHub run's summary page.
#   tools/ci-build.sh SCHEME DESTINATION [build|test]
cd "$(dirname "$0")/.."
CONFIG=Release; SIGN=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=)
# Tests run in the simulator with a local signature ("-"): Apple's test store and the Keychain need one. No account is used.
[ "$3" = test ] && CONFIG=Debug && SIGN=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=)
xcodebuild -workspace PRXRelayTV.xcworkspace -scheme "$1" -configuration $CONFIG -destination "$2" -derivedDataPath "build/ci-$1" \
  "${SIGN[@]}" ${3:-build} > /tmp/xc.log 2>&1
R=$?
grep -E "error:|Executed [0-9]+ tests" /tmp/xc.log | sort -u | head -40
if [ $R -ne 0 ]; then
  grep -E "error:" /tmp/xc.log | sort -u | head -9 | sed -E "s#$PWD/##" | while IFS= read -r l; do
    f=$(echo "$l" | cut -d: -f1); n=$(echo "$l" | cut -d: -f2)
    case "$n" in ''|*[!0-9]*) echo "::error::$1: $l";; *) echo "::error file=$f,line=$n::$(echo "$l" | cut -d: -f4-)";; esac
  done
  tail -30 /tmp/xc.log
else
  T=$(grep -E "Executed [0-9]+ tests" /tmp/xc.log | tail -1); echo "::notice::$1 ${3:-build} passed. $T"
fi
exit $R
