#!/bin/zsh
# Builds and runs both test programs at the same time. They only use a temporary folder, never your saved data.
cd "${0:A:h}"; export DEVELOPER_DIR=/Library/Developer/CommandLineTools; t=$(mktemp -d); bad=0
( swiftc Shared/{Core,Care,Tally,Store}.swift Tests/main.swift -o $t/engine && $t/engine Resources/plan.json Tests/skincare.json $t ) & a=$!
( swiftc -O Shared/{Store,SyncData,SyncLink}.swift Tests/sync/main.swift -o $t/sync && $t/sync $t ) & b=$!
wait $a || bad=1; wait $b || bad=1; rm -rf $t; exit $bad
