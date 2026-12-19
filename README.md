# claude-voice-remote

Talk to Claude Code on your VPS with your Mac microphone. 🎤

`/voice` needs a mic on the machine that runs `claude`, and a VPS has none. So the Mac sends its mic to the VPS over SSH.

You need: a Linux VPS, a Mac with Homebrew, SSH from the Mac to the VPS with a key, and Claude Code signed in with a claude.ai account.

## Step 1: VPS

```bash
git clone https://github.com/HakeemIshak/claude-voice-remote.git ~/claude-voice-remote
cd ~/claude-voice-remote
sudo apt install -y --no-install-recommends pipewire-pulse wireplumber pulseaudio-utils libasound2-plugins sox libsox-fmt-pulse alsa-utils
sudo loginctl enable-linger "$USER"
./vps/setup.sh
./vps/doctor.sh
```

## Step 2: Mac

```bash
brew install ffmpeg
mkdir -p ~/.local/bin ~/.config/claude-voice
scp you@your-vps:claude-voice-remote/mac/claude-voice ~/.local/bin/claude-voice
chmod +x ~/.local/bin/claude-voice
echo 'CLAUDE_VOICE_HOST=you@your-vps' > ~/.config/claude-voice/config
claude-voice on
```

Allow the microphone when macOS asks. Run `claude-voice off` to stop.

## Step 3: Talk

First time only: in Claude Code on the VPS, run `/voice tap`. Claude Code saves it, so you never type it again.

After that, just tap `Space`, talk, and tap `Space` again.
