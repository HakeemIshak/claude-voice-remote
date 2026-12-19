# claude-voice-remote

Use Claude Code `/voice` on a remote Linux server, with the microphone of your Mac.

`/voice` needs a microphone on the machine that runs Claude Code. A VPS has none. This tool gives the server a virtual microphone and fills it with audio from your Mac over SSH.

```
Mac mic → ffmpeg → SSH → FIFO → claude_voice_mic (PipeWire) → rec / arecord → Claude Code /voice
```

Tested with Claude Code 2.1.353 on Debian 13, a MacBook Pro and the Rex terminal app over Tailscale.

## Requirements

- Claude Code signed in with a claude.ai account. `/voice` does not work with an API key.
- Server: Debian or Ubuntu with systemd user services.
- Mac: Homebrew `ffmpeg`, and SSH to the server without a password.

## Server setup

```bash
sudo apt install -y --no-install-recommends pipewire-pulse wireplumber pulseaudio-utils libasound2-plugins sox libsox-fmt-pulse alsa-utils
sudo loginctl enable-linger "$USER"
./vps/setup.sh
./vps/doctor.sh
```

`setup.sh` does these things:
- Adds a PipeWire config file that makes the `claude_voice_mic` source from `$XDG_RUNTIME_DIR/claude-voice-mic.fifo`. The source comes back after a reboot.
- Makes `claude_voice_mic` the default input.
- Writes `~/.asoundrc` so that ALSA programs record from PipeWire.

The audio server listens only on a local unix socket. It opens no network port.

## Mac setup

See [mac/MAC-SETUP.md](mac/MAC-SETUP.md). You can give that file to Claude Code on your Mac.

```bash
claude-voice on      # start the stream
claude-voice off     # stop it
claude-voice toggle  # for a keyboard shortcut
```

## Use

1. Turn the mic on with `claude-voice on` or your hotkey.
2. In Claude Code on the server, run `/voice tap` one time.
3. Tap `Space`, speak, then tap `Space` again.

## Limits

- The FIFO holds about 2 s of audio when no program records. The start of a recording can have a little old audio.
- The stream turns off after 30 minutes. Change `CLAUDE_VOICE_MAX_MINUTES` to change this.
- Audio goes to Anthropic for transcription, the same as local `/voice`.

## Rex Microphone

Rex 1.1 (preview) adds Rex Microphone, which uses the same PipeWire pipe-source method. When it is stable, Rex can send the mic for you. The server part of this repo stays useful. See [RESEARCH.md](RESEARCH.md).
