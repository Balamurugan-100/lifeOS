#!/usr/bin/env bash
# Run LifeOS on Linux desktop.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v flutter >/dev/null 2>&1; then
  echo "error: flutter not found on PATH" >&2
  exit 1
fi

if [ "${SKIP_CODEGEN:-0}" != "1" ]; then
  if [ ! -f "$ROOT/packages/domains/finance/lib/src/database/finance_database.g.dart" ] ||
     [ ! -f "$ROOT/packages/domains/tasks/lib/src/task_database.g.dart" ] ||
     [ ! -f "$ROOT/packages/domains/habits/lib/src/habit_database.g.dart" ]; then
    echo "==> Generated drift files missing; running bootstrap + finance codegen"
    "$ROOT/tool/bootstrap.sh"
    (cd "$ROOT/packages/domains/finance" && flutter pub get && dart run build_runner build --delete-conflicting-outputs)
  fi
fi

echo "==> Launching LifeOS on Linux desktop"
cd "$ROOT/app"
flutter pub get
exec flutter run -d linux "$@"
