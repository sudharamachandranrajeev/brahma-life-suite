#!/usr/bin/env bash
# Values saved through DeviceSecretStore survive a restart of a password-less
# GNOME Keyring, the setup that lost Udyoga's database key: such a keyring is
# a plain-text file that cannot read a backslash back, and the plugin keeps
# all of an app's values in one JSON text. Runs the plugin's own C++ against
# a throwaway keyring on its own session bus; the desktop's keyring is never
# touched.
#
#   core/test/linux_keyring/run.sh     (after flutter pub get in core/)
#
# Needs g++, pkg-config, libsecret-1-dev, gnome-keyring, dbus (dbus-run-session).
set -euo pipefail

if [ -z "${KEYRING_TEST_INNER:-}" ]; then
  # No display: a keyring prompt must fail the test, never open a window.
  exec env -u DISPLAY -u WAYLAND_DISPLAY KEYRING_TEST_INNER=1 dbus-run-session -- "$0" "$@"
fi

here="$(cd "$(dirname "$0")" && pwd)"
core="$(cd "$here/../.." && pwd)"
plugin="$(python3 - "$core/.dart_tool/package_config.json" <<'PY'
import json, sys
from urllib.parse import urlparse
for p in json.load(open(sys.argv[1]))['packages']:
    if p['name'] == 'flutter_secure_storage_linux':
        print(urlparse(p['rootUri']).path)
PY
)"
[ -f "$plugin/linux/include/Secret.hpp" ] || { echo "flutter_secure_storage_linux not found: run flutter pub get in core/" >&2; exit 1; }

work="$(mktemp -d)"
keyring_pid=""
cleanup() { [ -n "$keyring_pid" ] && kill "$keyring_pid" 2>/dev/null; rm -rf "$work"; }
trap cleanup EXIT
export XDG_DATA_HOME="$work/data" XDG_RUNTIME_DIR="$work/run"
mkdir -p "$XDG_DATA_HOME/keyrings" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR" "$XDG_DATA_HOME/keyrings"
# A password-less default keyring, as Omarchy and other autologin desktops
# have: GNOME Keyring keeps it as a plain-text file and opens it unprompted.
cat > "$XDG_DATA_HOME/keyrings/Default_keyring.keyring" <<'KEYRING'
[keyring]
display-name=Default keyring
ctime=0
mtime=0
lock-on-idle=false
lock-after=false
KEYRING
printf 'Default_keyring' > "$XDG_DATA_HOME/keyrings/default"

g++ -std=c++17 -I"$plugin/linux/include" "$here/harness.cc" -o "$work/harness" \
  $(pkg-config --cflags --libs libsecret-1 gio-2.0)

start_keyring() {
  gnome-keyring-daemon --foreground --components=secrets \
    --control-directory="$XDG_RUNTIME_DIR/keyring" >/dev/null 2>&1 &
  keyring_pid=$!
  for _ in $(seq 1 50); do
    busctl --user status org.freedesktop.secrets >/dev/null 2>&1 && return 0
    sleep 0.1
  done
  echo "gnome-keyring did not start" >&2
  exit 1
}

restart_keyring() {
  kill "$keyring_pid"
  wait "$keyring_pid" 2>/dev/null || true
  start_keyring
}

# What DeviceSecretStore.encode makes: "b64:" and base64 of the UTF-8 value.
encode() { printf 'b64:%s' "$(printf '%s' "$1" | base64 -w0)"; }

key=$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')
session='{"server":"https://sync.example","email":"me@example.com","userId":"u1","secret":"a\"b\\c"}'

start_keyring
timeout 20 "$work/harness" write keyringtest.db.key "$(encode "$key")"
timeout 20 "$work/harness" write keyringtest.sync.session "$(encode "$session")"
restart_keyring

fail=0
check() { # name, expected value
  local got
  if ! got="$(timeout 20 "$work/harness" read "$1")"; then
    echo "FAIL: $1 is gone after the keyring restarted" >&2
    fail=1
  elif [ "$got" != "$(encode "$2")" ]; then
    echo "FAIL: $1 changed after the keyring restarted" >&2
    fail=1
  else
    echo "ok: $1 survived the restart"
  fi
}
check keyringtest.db.key "$key"
check keyringtest.sync.session "$session"

# Control: the same session unencoded, as before the fix. Reported only, so
# a GNOME Keyring that fixes its side does not fail this test.
timeout 20 "$work/harness" write keyringtest.raw.session "$session"
restart_keyring
if timeout 20 "$work/harness" read keyringtest.db.key >/dev/null; then
  echo "note: this GNOME Keyring keeps raw JSON values too"
else
  echo "note: a raw JSON value still empties the whole entry on this GNOME Keyring (the bug encoding avoids)"
fi
exit "$fail"
