#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
swift build -c release --product MinesweeperChecks
binary_dir="$(swift build -c release --show-bin-path)"
check_dir="$(mktemp -d /tmp/minesweeper-session-checks.XXXXXX)"
swiftc -parse-as-library -I "$binary_dir/Modules" Sources/MinesweeperApp/Session.swift Sources/MinesweeperApp/SettingsPage.swift Sources/MinesweeperApp/Theme.swift Tests/SessionChecks/main.swift "$binary_dir/MinesweeperCore.build/Game.swift.o" -o "$check_dir/checks"
"$check_dir/checks" --verification --verification-directory "$check_dir/data"
