#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cd "$ROOT"
CC="${CC:-cc}"
"$CC" -std=c11 -Wall -Wextra -Werror ios/PEImage.c ios/PEImageTest.c -o "$TMP/pe"
"$TMP/pe"
"$CC" -std=gnu11 -Wall -Wextra -Iupstream/recomp/host ios/TouchInput.c ios/TouchInputTest.c upstream/recomp/host/input.c -pthread -lm -o "$TMP/touch"
"$TMP/touch"
"$CC" -std=c11 -Wall -Wextra -Werror ios/BCDecode.c ios/BCDecodeTest.c -o "$TMP/bc"
"$TMP/bc"
"$CC" -std=c11 -Wall -Wextra -Werror -Iupstream/recomp ios/CompactIndexTest.c -o "$TMP/dispatch"
"$TMP/dispatch"
"$CC" -std=c11 -Wall -Wextra -Werror ios/PerformancePolicy.c ios/PerformancePolicyTest.c -o "$TMP/policy"
"$TMP/policy"
"$CC" -std=gnu11 -Wall -Wextra -Werror ios/CrashJournal.c ios/CrashJournalTest.c -o "$TMP/journal"
"$TMP/journal"
bash -n ios/build-probe.sh
python3 -c 'import ast,pathlib; ast.parse(pathlib.Path("ios/build-aot.py").read_text())'
echo "Portable host checks passed (no iOS SDK or original game required)"
