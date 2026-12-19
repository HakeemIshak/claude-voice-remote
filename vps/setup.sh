#!/usr/bin/env bash
# Set up a virtual microphone on a headless Linux server for Claude Code /voice.
set -euo pipefail

SOURCE_NAME="${CLAUDE_VOICE_SOURCE:-claude_voice_mic}"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
FIFO="$RUNTIME_DIR/claude-voice-mic.fifo"
CONF_DIR="$HOME/.config/pipewire/pipewire-pulse.conf.d"
CONF_FILE="$CONF_DIR/claude-voice-mic.conf"
PACKAGES=(pipewire-pulse wireplumber pulseaudio-utils libasound2-plugins sox libsox-fmt-pulse alsa-utils)

export XDG_RUNTIME_DIR="$RUNTIME_DIR"

missing=()
for p in "${PACKAGES[@]}"; do
  dpkg -s "$p" >/dev/null 2>&1 || missing+=("$p")
done
if ((${#missing[@]})); then
  echo "Missing packages: ${missing[*]}"
  echo "Run: sudo apt install -y --no-install-recommends ${missing[*]}"
  exit 1
fi

if [[ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != "yes" ]]; then
  echo "User linger is off. Audio services stop when you log out."
  echo "Run: sudo loginctl enable-linger $USER"
fi

mkdir -p "$CONF_DIR"
cat >"$CONF_FILE" <<EOF
# claude-voice-remote: virtual microphone fed by a FIFO
pulse.cmd = [
  { cmd = "load-module" args = "module-pipe-source source_name=$SOURCE_NAME file=$FIFO format=s16le rate=16000 channels=1 source_properties=device.description=Claude-Voice-Mic" flags = [ ] }
]
EOF
echo "Wrote $CONF_FILE"

ASOUNDRC="$HOME/.asoundrc"
WANT=$'pcm.!default { type pulse }\nctl.!default { type pulse }'
if [[ ! -e "$ASOUNDRC" ]]; then
  printf '%s\n' "$WANT" >"$ASOUNDRC"
  echo "Wrote $ASOUNDRC"
elif ! grep -q 'type pulse' "$ASOUNDRC"; then
  cp "$ASOUNDRC" "$ASOUNDRC.bak.$(date +%s)"
  printf '%s\n' "$WANT" >"$ASOUNDRC"
  echo "Wrote $ASOUNDRC (old file backed up)"
fi

# unload modules loaded by hand earlier, config file owns it now
for id in $(pactl list short modules 2>/dev/null | awk '$2=="module-pipe-source"{print $1}'); do
  pactl unload-module "$id" || true
done

systemctl --user enable pipewire pipewire-pulse wireplumber >/dev/null 2>&1
systemctl --user restart pipewire pipewire-pulse wireplumber

for _ in $(seq 1 20); do
  pactl list short sources 2>/dev/null | grep -q "$SOURCE_NAME" && break
  sleep 0.5
done
pactl set-default-source "$SOURCE_NAME"
chmod 600 "$FIFO"

echo "Ready. Default source: $(pactl get-default-source)"
echo "FIFO: $FIFO"
