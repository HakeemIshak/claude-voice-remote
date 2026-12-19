#!/usr/bin/env bash
# Check the server side of claude-voice-remote.
set -uo pipefail

SOURCE_NAME="${CLAUDE_VOICE_SOURCE:-claude_voice_mic}"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
FIFO="$XDG_RUNTIME_DIR/claude-voice-mic.fifo"
fail=0

ok() { printf '  ok    %s\n' "$1"; }
bad() { printf '  FAIL  %s\n' "$1"; fail=1; }
info() { printf '  info  %s\n' "$1"; }

for s in pipewire pipewire-pulse wireplumber; do
  systemctl --user is-active -q "$s" && ok "$s running" || bad "$s not running"
done

pactl list short sources 2>/dev/null | grep -q "$SOURCE_NAME" && ok "source $SOURCE_NAME exists" || bad "source $SOURCE_NAME missing, run vps/setup.sh"
[[ "$(pactl get-default-source 2>/dev/null)" == "$SOURCE_NAME" ]] && ok "default source is $SOURCE_NAME" || bad "default source is $(pactl get-default-source 2>/dev/null)"
systemctl --user is-active -q claude-voice-drain && ok "claude-voice-drain running" || bad "claude-voice-drain not running, run vps/setup.sh"
state="$(pactl list short sources 2>/dev/null | awk -v n="$SOURCE_NAME" '$2==n{print $NF}')"
[[ "$state" != "SUSPENDED" ]] && ok "source not suspended ($state)" || bad "source suspended, old audio can pile up"
[[ -p "$FIFO" ]] && ok "fifo $FIFO" || bad "fifo $FIFO missing"
grep -q 'type pulse' "$HOME/.asoundrc" 2>/dev/null && ok "~/.asoundrc sends ALSA to pulse" || bad "~/.asoundrc does not use pulse"
[[ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" == "yes" ]] && ok "user linger on" || bad "user linger off"

if ss -ltnp 2>/dev/null | grep -qiE 'pipewire|pulse'; then
  bad "audio server listens on TCP"
else
  ok "no TCP listener for audio"
fi

if env | grep -qE '^(ANTHROPIC_API_KEY|ANTHROPIC_AUTH_TOKEN|CLAUDE_CODE_USE_)'; then
  bad "API key or third party provider set, /voice needs a claude.ai login"
else
  ok "no API key env vars"
fi

if command -v rec >/dev/null; then
  tmp="$(mktemp --suffix=.wav)"
  if timeout 5 rec -q -c 1 -r 16000 "$tmp" trim 0 1 2>/dev/null; then
    max="$(sox "$tmp" -n stat 2>&1 | awk '/Maximum amplitude/{print $3}')"
    if awk -v m="$max" 'BEGIN{exit !(m>0)}'; then
      ok "1 s test recording has sound (max $max)"
    else
      info "1 s test recording is silent, is the Mac sender on?"
    fi
  else
    info "test recording got no audio in 5 s, is the Mac sender on?"
  fi
  rm -f "$tmp"
fi

exit "$fail"
