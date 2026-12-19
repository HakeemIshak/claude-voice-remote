# Voice input for Claude Code on a VPS, through Rex

Research date: 2026-12-19. Research only. Nothing is installed.

## Summary

1. The built-in `/voice` can work on the VPS. It needs a virtual microphone on the VPS that gets the Mac audio. A PulseAudio "pipe source" plus the ALSA pulse plugin does this. The project `mictunnel` shows this method with `/voice` on a headless box.
2. Rex itself now builds this. Rex 1.1 (preview channel, 18 Dec 2026) adds "Rex Microphone": a client device streams its mic into a virtual mic on the server. On Linux it uses the same PulseAudio pipe method.
3. `mbailey/voicemode` is a strong, active MCP tool for two-way voice. It has a documented remote mode: run `voicemode serve` on the Mac, and point Claude Code on the VPS at it. It is a conversation tool, not prompt dictation.
4. Spike (1 hour): stream raw 16 kHz PCM from the Mac over SSH into a pipe source on the VPS, then use `/voice tap`. No new open port.
5. Published tool: a small "VPS voice kit" (VPS setup, doctor, Mac sender with push-to-talk). It must also support Rex Microphone. Ask in the Rex Discord first, because Rex may make part of the tool redundant.

## 1. Network audio for the built-in `/voice`

### What `/voice` needs

- A claude.ai login. API key, Bedrock and other providers do not work. Audio streams to Anthropic for transcription. ([docs](https://code.claude.com/docs/en/voice-dictation))
- A recorder. On Linux, Claude Code uses a native module. If the native module cannot load, it uses `arecord` (ALSA) or `rec` (SoX). ([docs](https://code.claude.com/docs/en/voice-dictation))
- The docs say: "voice dictation does not work in cloud sessions or SSH sessions". The reason is the missing local mic. I found no hard SSH block in the binary (v2.1.353). The error text there is "Remote servers usually have no microphone". (Strings in the local binary. Not verified at runtime.)

### What the Linux native module does

- The module is `audio-capture.node` (`audio-capture-napi`). ([issue #38685](https://github.com/anthropics/claude-code/issues/38685))
- Since v2.1.83 it reads `/proc/asound/cards`. With no ALSA hardware card, it skips the native module and falls back to `arecord`, then `rec`. ([issue #38979](https://github.com/anthropics/claude-code/issues/38979)) The v2.1.353 binary still has `linuxAlsaCardsProbe` and `/proc/asound/cards`.
- The VPS has no `/proc/asound/cards` file. So on the VPS, `/voice` will use `arecord` or `rec`. Both can read PulseAudio through ALSA. (Expected from the code path. Not verified.)
- Claude Code checks SoX with `rec --version`. This fails when no capture device exists. ([issue #69257](https://github.com/anthropics/claude-code/issues/69257)) A working default pulse source fixes this.
- The v2.1.353 binary also has an undocumented `/voice call` (two-way voice). It says: "Voice calls need the ALSA sound library" and for WSL "ALSA's PulseAudio plugin, libasound2-plugins". So a pulse virtual mic and speaker can maybe also serve `/voice call`. (Not documented for the CLI. Not verified.) The Desktop app documents voice calls as public beta. ([docs](https://code.claude.com/docs/en/desktop#talk-to-claude-in-a-voice-call))

### Proof that the method works

[`YosefDM/mictunnel`](https://github.com/YosefDM/mictunnel) (MIT, 3 stars, last push Jul 2026) does exactly this for Codespaces, Docker and SSH:

- A browser page sends 16 kHz mono PCM over a WebSocket.
- A server writes it to a FIFO. PulseAudio `module-pipe-source` reads the FIFO.
- `~/.asoundrc` sends the ALSA default to pulse. `rec`, `arecord` and `/voice` then record it.
- Its README says `/voice` works after this. (Claim of the author. Not verified by me.)

### Option list for the audio path

| Path | How | Notes |
|---|---|---|
| A. Raw PCM over SSH into a pipe source | Mac: `ffmpeg` mic to stdout, pipe into `ssh vps 'cat > fifo'`. VPS: `module-pipe-source` | Simplest. Uses the existing SSH auth. No new port. |
| B. Rex Microphone | Rex client streams the mic to the Rex server. Server adds a pulse pipe source | Official. Rex 1.1 preview only. See section 4. |
| C. PulseAudio network server on the Mac | Mac: `brew install pulseaudio`, load `module-native-protocol-tcp` with `auth-ip-acl`. VPS: `PULSE_SERVER=tcp:<mac>:4713` | Also gives a speaker. Homebrew has pulseaudio 17.0 with a service ([formula](https://formulae.brew.sh/formula/pulseaudio)). Risks below. |
| D. SSH remote forward of pulse | `ssh -R 4713:127.0.0.1:4713` and `PULSE_SERVER=tcp:127.0.0.1:4713` on the VPS | Like C, but no listener on the Tailscale IP. |
| E. roc-toolkit, JACK, RTP | Real-time audio over UDP | More parts. No benefit for one mono mic stream. |

Risks for C and D:

- The pulse TCP module is off by default because it "might open PulseAudio for remote attackers". ([PulseAudio network docs](https://www.freedesktop.org/wiki/Software/PulseAudio/Documentation/User/Network/))
- macOS asks for mic permission per app. A Homebrew pulseaudio that `launchd` starts may not get the prompt. Start it from a terminal that has mic permission. (Not verified.)
- Every program on the VPS must get `PULSE_SERVER`. That includes the `claude` process that Rex starts.

Latency and bandwidth: 16 kHz mono 16-bit PCM is 256 kbit/s (32 KB/s). This is small for Tailscale. Delay is about the Tailscale round trip plus the buffers. (Estimate. Not measured.)

Known trap for path A: PulseAudio does not read the FIFO while no program records. The FIFO buffer (64 KB, about 2 s) then fills, and `ffmpeg` blocks. The next recording can start with up to 2 s of old audio. mictunnel solves this with a relay that drops audio when the pipe is full. (From the mictunnel README "dropped" counter. Not tested.)

Use `/voice tap` over SSH. Hold mode depends on key-repeat events from the terminal. Network delay can break that. ([docs](https://code.claude.com/docs/en/voice-dictation#hold-to-record))

## 2. mbailey/voicemode

Facts (GitHub API, 2026-12-19):

- MIT license. 1,528 stars, 222 forks. Last push 2026-12-14. Release v9.2.1 on 2026-12-01. ([repo](https://github.com/mbailey/voicemode))
- An MCP server for "natural voice conversations with Claude Code". Main tool: `converse`. Also a Claude Code plugin (`claude plugin install voicemode@voicemode`).
- STT: local Whisper.cpp, or OpenAI. Apple Silicon can use Parakeet through mlx-audio. TTS: local Kokoro, or OpenAI. Local services use the OpenAI API format, so VoiceMode can switch between them. ([README](https://github.com/mbailey/voicemode), [CHANGELOG](https://github.com/mbailey/voicemode/blob/master/CHANGELOG.md))
- Cost: free with local Whisper and Kokoro. OpenAI usage costs money per minute and per character. No claude.ai login needed.

Remote support (the important part):

- `voicemode serve` runs VoiceMode as a Streamable HTTP MCP server. The CLI help says "Audio capture and playback happens on the host machine". ([serve guide](https://github.com/mbailey/voicemode/blob/master/docs/guides/serve-configuration.md))
- Options: `--host`, `--allow-tailscale` (100.64.0.0/10), `--allow-ip`, `--no-allow-local`, `--secret` (secret in URL path), `--token` (Bearer).
- "Plugin-only install": install only the plugin on a VM. Set `VOICEMODE_MCP_URL` to the serve URL on "a machine with audio devices". ([plugin guide](https://github.com/mbailey/voicemode/blob/master/docs/guides/claude-code-plugin.md))
- Or on the VPS: `claude mcp add --transport http voicemode http://<mac>:8765/mcp/<secret>`.
- LiveKit: only a topic tag. Its docs are in `docs/.archive`. I found no current LiveKit transport.
- Security history: an allowlist bypass with `X-Forwarded-For` (GHSA-2qvv-vjq9-g5r4, fixed after 8.6.2). A command injection in config (GHSA-h97v-r3jw-cf6f, fixed). The maintainer fixes and documents these. ([CHANGELOG](https://github.com/mbailey/voicemode/blob/master/CHANGELOG.md))

Fit for this setup:

| Pros | Cons |
|---|---|
| Works now, no Rex preview needed | Not dictation into the prompt. Claude must call `converse`. You start with typed text (`/voicemode:converse`). |
| Voice output (TTS) too | Each turn goes through a tool call. Slower than `/voice`. |
| Local STT and TTS: private, no claude.ai login | Mac needs Python, uv, Whisper, Kokoro models. Big setup for end users. |
| Official remote mode fits Mac + VPS | Does not cover iPhone Rex. The mic must be on the Mac. |

Verdict: good for hands-free "talk with Claude" on the Mac. Not a good base for "dictate into the Rex prompt". Do not fork it. Document it as the two-way option.

## 3. Other prior art

| Project | What | Status |
|---|---|---|
| [mictunnel](https://github.com/YosefDM/mictunnel) | Browser mic to pulse pipe source on a remote box. Built for `/voice` in Codespaces. | MIT, 3 stars, Jul 2026. Closest prior art. |
| [cc-deck Voice Relay](https://cc-deck.github.io/docs/cc-deck/0.1/using/voice.html) | Local mic and local whisper.cpp. Sends text to a Zellij pane, also on SSH remotes. Says "send" to submit. | Apache-2.0, 6 stars. |
| [pipecat-mcp-server](https://github.com/pipecat-ai/pipecat-mcp-server) | Talk to Claude Code from anywhere over WebRTC or a phone call. | 157 stars, last push Feb 2026. |
| [stt-mcp-server-linux](https://github.com/marcindulak/stt-mcp-server-linux) | Whisper STT, text into Claude with `tmux send-keys`. Local mic only. | Small. |
| [claude-code-voice-skill](https://github.com/abracadabra50/claude-code-voice-skill) | Phone calls about your projects (Vapi). | 173 stars. |

Simple baseline (works today, no VPS change):

- macOS Dictation, Superwhisper or Wispr Flow type text into the focused app. In Rex for Mac, that is the remote `claude` prompt. Text goes as normal keystrokes or paste over SSH.
- Known problem: Claude Code's fullscreen TUI dropped injected dictation text in some versions. A user reported that `/tui default` helped for a time. ([issue #96343](https://github.com/anthropics/claude-code/issues/96343))
- On iPhone, Rex has a "Compose Input" sheet for long prompts. The iOS keyboard mic can probably dictate into it. (Not verified.)

## 4. Rex by Superlogical

Facts from the official docs ([llms-full.txt](https://www.superlogical.com/rex/docs/llms-full.txt)), the App Store and the package repo:

- Rex is a terminal and multiplexer built on libghostty. Clients: macOS and iOS. Servers: Linux, FreeBSD, Windows. ([docs](https://www.superlogical.com/rex/docs/what-is-rex))
- iOS app: free, iOS 26+, "does not collect any data". Latest seen: 1.0.3. The listing does not mention voice. ([App Store](https://apps.apple.com/app/id6813649254))
- Port forwarding: `rex forward new -L/-R`, `rex forward open`, `rex forward share` (server port to a target on the client side). ([CLI reference](https://www.superlogical.com/rex/docs/reference/cli#rex-forward))
- API and extension points: `rex send --submit` (types text and Enter into a terminal), a server API (`rex api`), Lua config and scripts, events, and an agent skill. ([CLI](https://www.superlogical.com/rex/docs/reference/cli), [Server API](https://www.superlogical.com/rex/docs/automate/server-api))

Voice (new, and the key finding):

- `rex microphone`: "Send audio to Rex Microphone, a microphone of the server's machine ... where any program on the machine can record it." Format: 16 kHz mono 16-bit PCM, WAV or raw on stdin. ([CLI](https://www.superlogical.com/rex/docs/reference/cli#rex-microphone))
- `rex speaker`: hear what plays on the server. "On Linux, Rex Speaker becomes the default output only while its owner listens."
- iOS setting (Developer Mode): "Automatically use the phone as the host's microphone when a program requests it." Its hidden search words include "claude" and "push to talk". ([iOS settings](https://www.superlogical.com/rex/docs/reference/ios-settings#setting-developer-mode-microphone))
- Mac setting (Experimental): "Use your phone or other Rex devices as this Mac's microphone and speaker." ([Mac settings](https://www.superlogical.com/rex/docs/reference/mac-settings#setting-experimental-features-rex-microphone))
- Server API: block flavor `microphone`, subprotocol `rex.data.audio.microphone.pcm16k.v1`. Any client can stream to it. One stream at a time. (Text in the 1.1.0 preview binary.)
- Linux back end: the 1.1.0 preview package "Suggests: pipewire-pulse, wireplumber, pulseaudio-utils". The binary calls `pactl load-module module-pipe-source source_name=rex_microphone` and `set-default-source`. Its error text: "No PipeWire or PulseAudio server is running for this account ... enable lingering". ([preview Packages index](https://pkgs.superlogical.com/rex/apt/dists/preview/main/binary-amd64/Packages); binary strings)
- Release state: the VPS runs Rex 1.0.1 (stable). It has no `rex microphone`. The preview channel has 1.1.0~preview.1 (18 Dec 2026). I do not know which iOS or Mac build has the setting. (Not verified.)
- I found no doc that says Rex for Mac can be the mic for a remote Linux host. The docs only name "your phone or other Rex devices". `rex -S <host> microphone send -` on the Mac can maybe do it. (Not verified.)

## 5. Recommendation

### Comparison

| Option | End-user setup | Quality | Cost | Privacy | claude.ai login | iPhone Rex | Novelty for OSS |
|---|---|---|---|---|---|---|---|
| Mac dictation app (Wispr, Superwhisper, macOS) | Very low | Good, depends on app and TUI | Free to paid | Depends on app | No | iOS keyboard only | None |
| A. PCM over SSH + `/voice` | Medium (one VPS script, one Mac command) | Same as `/voice` (Deepgram, coding terms) | Free with plan | Audio to Anthropic | Yes | No | Medium |
| B. Rex Microphone + `/voice` | Low after Rex 1.1 ships | Same as `/voice` | Free | Audio to Anthropic | Yes | Yes | Low (Rex owns it) |
| C/D. PulseAudio server on Mac | High (brew pulse, ACL, env vars, TCC) | Good. Gives a speaker too. | Free | Audio to Anthropic | Yes | No | Low |
| VoiceMode remote (`serve` on Mac) | High (Python, models) | Good, two-way, slower turns | Free local, or OpenAI fees | Local option is fully private | No | No | Low (exists) |
| Own tool: VPS kit + Mac sender + Rex support | Low to medium | Same as `/voice` | Free | Audio to Anthropic | Yes | Yes, through Rex Microphone | Medium |

### Spike (1 hour): path A

Reasons: no Rex preview, no new port, and SSH auth only. The VPS part is the same pulse setup that Rex Microphone uses. So the work stays useful.

VPS side (run as `muiko`; `sox` and linger are already present):

```bash
sudo apt install --no-install-recommends pulseaudio pulseaudio-utils libasound2-plugins alsa-utils libsox-fmt-pulse

# start a user pulse daemon, unix socket only (no TCP module)
pulseaudio --daemonize=yes --exit-idle-time=-1

# virtual mic fed by a FIFO, owner-only
pactl load-module module-pipe-source source_name=mac_mic \
  file=/run/user/1000/mac-mic.fifo format=s16le rate=16000 channels=1
pactl set-default-source mac_mic
chmod 600 /run/user/1000/mac-mic.fifo

# send ALSA default (arecord, native fallback) to pulse
cat > ~/.asoundrc <<'EOF'
pcm.!default { type pulse }
ctl.!default { type pulse }
EOF

pactl list sources short    # must show mac_mic
```

Mac side:

```bash
brew install ffmpeg
ffmpeg -f avfoundation -list_devices true -i ""     # find the mic index, e.g. :0

ffmpeg -loglevel error -f avfoundation -i ":0" -ac 1 -ar 16000 -f s16le - \
  | ssh muiko@100.74.152.111 'cat > /run/user/1000/mac-mic.fifo'
```

Test on the VPS (a second Rex tab), while the Mac sender runs:

```bash
rec -c 1 -r 16000 /tmp/t.wav trim 0 3 && sox /tmp/t.wav -n stat   # max amplitude above 0
```

Then in `claude`: run `/voice tap`. Tap Space, speak, tap Space.

Notes:

- macOS asks for mic permission for the app that runs `ffmpeg`. In a Rex for Mac terminal, Rex Server asks. ([Rex docs](https://www.superlogical.com/rex/docs/reference/cli#rex-microphone-access))
- Start the sender just before you speak, and stop it after. This avoids the 2 s stale-buffer problem.
- To stop: Ctrl+C the sender. On the VPS, run `pactl unload-module module-pipe-source` and `pulseaudio --kill`.
- If `/voice` says no microphone, check `rec --version` and `pactl info` in the same shell as `claude`.

Security notes:

- Do not load `module-native-protocol-tcp` on the VPS. Pulse then listens only on a unix socket.
- The audio goes inside SSH over Tailscale. ufw already allows only Tailscale.
- Keep the FIFO in `/run/user/1000` with mode 600.
- If you test VoiceMode or option C later, bind only to the Mac Tailscale IP and allow only the VPS:
  - `voicemode serve --host <MAC_TS_IP> --no-allow-local --allow-ip 100.74.152.111/32 --secret <uuid>`
  - Pulse on Mac: `load-module module-native-protocol-tcp listen=<MAC_TS_IP> auth-ip-acl=100.74.152.111`
  - Better: keep the Mac server on `127.0.0.1` and use `ssh -R` or `rex forward share`. Then nothing listens on the network.

### Published tool

Recommended scope, working name `claude-voice-remote`:

1. `vps setup` and `vps doctor`: install the pulse packages, load the pipe source, write `~/.asoundrc`, check linger, check `rec --version`, check the claude.ai login. This part helps all users, also Rex Microphone users.
2. `mac send`: a push-to-talk sender (hotkey), with a VPS relay that drops audio when nobody records. Transport: SSH first. Option: `rex microphone send -` when the server has Rex 1.1.
3. Docs: one page for each route (Rex Microphone, plain SSH, VoiceMode for two-way talk).

Before you build part 2, ask in the Rex Discord whether Rex for Mac will be a mic for remote hosts. If yes, the tool becomes mainly part 1 plus docs. That is still a useful post: "Voice mode for Claude Code on your VPS, with Rex".

Open questions (not verified):

- Does `/voice` accept the pulse pipe source on Debian 13 with Claude Code v2.1.353? The spike answers this.
- Does `/voice call` work with a pulse virtual mic and speaker on a headless VPS?
- Which Rex client builds have Rex Microphone, and when does it reach stable?
