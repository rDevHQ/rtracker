#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APPLICATIONS_DIR="$HOME/Applications"
INSTALLED_APP="$APPLICATIONS_DIR/rTracker.app"
STAGING_DIR="$APPLICATIONS_DIR/.rTracker-install"
STAGED_APP="$STAGING_DIR/rTracker.app"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
if [[ ! -d "$DEVELOPER_DIR" ]]; then
    printf 'Xcode developer directory not found: %s\n' "$DEVELOPER_DIR" >&2
    exit 1
fi

mkdir -p "$APPLICATIONS_DIR"
if ! mkdir "$STAGING_DIR"; then
    printf 'Could not start installation. Check %s for an active or interrupted install.\n' "$STAGING_DIR" >&2
    exit 1
fi
trap 'rm -rf -- "$STAGING_DIR"' EXIT

"$ROOT_DIR/scripts/build-app.sh"
ditto "$ROOT_DIR/build/rTracker.app" "$STAGED_APP"
plutil -lint "$STAGED_APP/Contents/Info.plist"
test -x "$STAGED_APP/Contents/MacOS/rTracker"

if pgrep -u "$UID" -x rTracker >/dev/null; then
    printf 'Quit rTracker and run this command again to install the new build.\n' >&2
    exit 1
fi

BACKUP_APP=""
if [[ -e "$INSTALLED_APP" || -L "$INSTALLED_APP" ]]; then
    BACKUP_DIR="$(mktemp -d "$APPLICATIONS_DIR/.rTracker-backup.XXXXXX")"
    BACKUP_APP="$BACKUP_DIR/rTracker.app"
    mv "$INSTALLED_APP" "$BACKUP_APP"
    printf 'Previous version saved at %s\n' "$BACKUP_APP"
fi

if ! mv "$STAGED_APP" "$INSTALLED_APP"; then
    if [[ -n "$BACKUP_APP" && ! -e "$INSTALLED_APP" && ! -L "$INSTALLED_APP" ]]; then
        mv "$BACKUP_APP" "$INSTALLED_APP"
        rmdir "$BACKUP_DIR"
    fi
    exit 1
fi

printf 'Installed %s\n' "$INSTALLED_APP"
open "$INSTALLED_APP"
