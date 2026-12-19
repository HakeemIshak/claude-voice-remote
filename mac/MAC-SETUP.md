# Mac setup for claude-voice (context for Claude Code on the Mac)

Give this file to Claude Code on the Mac. Claude Code then does the steps below.

## Goal

The user runs Claude Code on a Linux VPS through the Rex app. The VPS has no microphone. The VPS already has a virtual microphone that reads raw audio from a FIFO. This Mac must send its microphone audio to that FIFO over SSH. Then `/voice` in Claude Code on the VPS works.

- VPS SSH target: `muiko@100.74.152.111` (Tailscale). SSH works without a password.
- VPS repo: `~/Developer/muiko.dev/claude-voice-remote`
- Mac microphone: avfoundation audio device `0` ("MacBook Pro Microphone").
- ffmpeg is installed with Homebrew.

## Steps

1. Copy the script from the VPS and install it:
   ```bash
   mkdir -p ~/.local/bin ~/.config/claude-voice
   scp muiko@100.74.152.111:Developer/muiko.dev/claude-voice-remote/mac/claude-voice ~/.local/bin/claude-voice
   chmod +x ~/.local/bin/claude-voice
   ```
2. Make sure `~/.local/bin` is on the PATH in `~/.zshrc`. Add it only if it is missing.
3. Write the config file `~/.config/claude-voice/config`:
   ```bash
   CLAUDE_VOICE_HOST=muiko@100.74.152.111
   CLAUDE_VOICE_MIC=:0
   CLAUDE_VOICE_MAX_MINUTES=30
   ```
4. Test it:
   ```bash
   claude-voice on
   claude-voice status
   ssh muiko@100.74.152.111 '~/Developer/muiko.dev/claude-voice-remote/vps/doctor.sh'
   claude-voice off
   ```
   The doctor must show "1 s test recording has sound". If macOS asks for microphone permission, the user must click Allow.
5. Add a keyboard shortcut with the Shortcuts app:
   - Create a new shortcut named "Claude Voice".
   - Add the action "Run Shell Script". Shell: zsh. Script: `$HOME/.local/bin/claude-voice toggle`
   - In the shortcut details, add a keyboard shortcut, for example `⌃⌥V`.
   - The first run asks for microphone permission for Shortcuts. The user must click Allow.
   - Ask the user before you change system settings. Give clear steps when the user must click in the UI.

## Commands

| Command | What it does |
|---|---|
| `claude-voice on` | Start the mic stream (auto off after 30 min) |
| `claude-voice off` | Stop the mic stream |
| `claude-voice toggle` | On if off, off if on. Use this for the hotkey |
| `claude-voice status` | Show on or off |
| `claude-voice log` | Show the last log lines |

## Daily use

1. Press the hotkey. A notification says "Mic on".
2. In Rex, in Claude Code on the VPS, tap `Space`, speak, and tap `Space` again (`/voice tap` mode).
3. Press the hotkey again when done. A notification says "Mic off".

## Troubleshooting

- "no fifo": on the VPS, run `vps/setup.sh`.
- No sound: check System Settings > Privacy & Security > Microphone. Allow Rex Server, Terminal or Shortcuts.
- The stream stops: `claude-voice log`. The script connects again after 2 s when SSH drops.
