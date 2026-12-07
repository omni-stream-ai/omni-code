#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${DISPLAY:-}" ]]; then
  exec xvfb-run -a "$0" "$@"
fi
smoke_state="$(mktemp -d)"
export XDG_CONFIG_HOME="$smoke_state/config"
export XDG_DATA_HOME="$smoke_state/data"
export XDG_CACHE_HOME="$smoke_state/cache"
export LIBGL_ALWAYS_SOFTWARE=1
export APPIMAGE_EXTRACT_AND_RUN=1
export NO_AT_BRIDGE=1
export LC_ALL=C.UTF-8
export GDK_SCALE=1
export GTK_USE_PORTAL=0

"$@" >"$smoke_state/launch.log" 2>&1 &
app_pid=$!
# Cleanup is invoked indirectly by the EXIT trap.
# shellcheck disable=SC2329
cleanup() {
  kill "$app_pid" 2>/dev/null || true
  wait "$app_pid" 2>/dev/null || true
  rm -rf -- "$smoke_state"
}
trap cleanup EXIT

check_folder_picker() {
  local window_id="$1"
  local chooser_id
  # GTK loads the GSettings schemas when the File → Open Folder chooser opens.
  xdotool sleep 0.5 windowfocus "$window_id" mousemove --window "$window_id" 80 26 click 1
  xdotool sleep 0.4 mousemove --window "$window_id" 120 62 click 1
  if ! chooser_id="$(timeout 10 xdotool search --sync --onlyvisible --limit 1 --name '^Choose Directory$')"; then
    cat "$smoke_state/launch.log" >&2
    printf 'File → Open Folder did not display the GTK chooser.\n' >&2
    return 1
  fi
  xdotool windowfocus "$chooser_id" key Escape
  xdotool sleep 0.25 getwindowname "$window_id" >/dev/null
  printf 'File → Open Folder opened the GTK chooser and returned to the client.\n'
}

# The GTK runner maps its window only after Flutter renders its first frame.
for ((attempt = 0; attempt < 120; attempt++)); do
  if ! kill -0 "$app_pid" 2>/dev/null; then
    cat "$smoke_state/launch.log" >&2
    printf 'The Linux client exited before rendering its first frame.\n' >&2
    exit 1
  fi
  if window_id="$(xdotool search --onlyvisible --limit 1 --class 'omni_code|com[.]omnistreamai[.]code')"; then
    check_folder_picker "$window_id"
    exit 0
  fi
  sleep 0.25
done
cat "$smoke_state/launch.log" >&2
printf 'The Linux client did not render a visible window within 30 seconds.\n' >&2
exit 1
