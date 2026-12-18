# Pi read aloud

Backend selection is by API key file: if `~/Gist/Vault/AI/volcengine/tts.txt` exists and is non-empty, replies are synthesized by Doubao Seed TTS 3.0 (`multi_female_tuanzi_v3_uranus_bigtts`, speed 1.2; both set in `synthesis/index.mjs`) over the JSONL HTTP stream `POST https://voice.cn-beijing.volces.com/api/v3/text-to-speech/{voice}/streaming`, with the reply text sent to Volcengine and billed per character. Otherwise it falls back to the previous local Kokoro v1.1 FP32 model: `af_maple` (speaker 0), speed 1, four CPU threads.
Removing the key file restores the local backend; no other setting changes.
The original model, English/Chinese lexicons and Chinese normalization FSTs are preserved.
No native pronunciation patches or runtime downloads are used.
Keep sherpa-onnx on 1.x for the built-in eSpeak fallback: 2.0.4 ignores `dataDir` and drops out-of-lexicon words such as `NixOS` and `tokenizer`.

`index.ts` and `web/server.mjs` share backend selection through `synthesis/index.mjs`.
The CLI uses the Pi agent directory for native diagnostics; the web plugin uses `~/.pi/agent/read-aloud.log`.

## PI WEB

The same package is also installed as a local PI WEB plugin at `~/.local/state/pi-web/plugins/pi-read-aloud`.
PI WEB discovers its `piWeb.plugins` declaration and shows a **Read aloud** action beside assistant replies.
Click the same reply's action to start, pause, or resume at the current position.
While playing or paused, **Pause/Resume reading** and **Stop reading** appear together beside **Auto read aloud**.
Stopping cancels the current audio request and discards the playback position without stopping the agent or changing auto-read.
Clicking the same reply again starts from the beginning and reuses cached audio.
Both controls disappear when playback ends. Choosing another reply discards the old position and starts the selected reply.
Audio is synthesized on the server and streamed through PI WEB's authenticated plugin resource endpoint as raw 24 kHz mono s16le PCM (`application/octet-stream`), then played with the browser's Web Audio API.
The Doubao key remains on the server. Manual playback sends the text in a bounded `speech.start` request.
Each `speech.read` request identifies a job and its next chunk index, never the reply text.
The browser prefetches at most one chunk ahead. Pausing suspends the audio clock and prevents further requests.
An in-flight chunk can still finish and incur charges; resuming reuses the buffered audio.
Tabs share one synthesizer, but each reply keeps its own playback position.
The server keeps the 16 most recently used unfinished reads separately from up to 16 unstarted jobs, so skipped notifications do not evict paused replies.
The web plugin reuses the same Markdown filtering, symbol filtering and chunking as the CLI.
The **Auto read aloud** speaker beside Send starts off. Click it to enable automatic playback in this tab.
The toggle follows the selected session on the same machine and resets on page reload.
Switching sessions stops playback. The auto-read toggle controls future replies without interrupting current playback.
Replies arriving while paused are skipped, not queued.
Only the final successful assistant reply is read when Pi settles after tools, retries and queued continuations.
Opening a session or reconnecting never replays history. Replies completed while disconnected are skipped.
With Doubao configured, automatic playback sends the filtered reply text to Volcengine at the same per-character rates as manual playback.

PI WEB v5 has no composer button slot. The plugin inserts the button into `prompt-editor` and invokes the registered **Toggle auto read aloud** action, also available in the Actions palette.
The Pi extension publishes the final reply on `pi-read-aloud:reply`. The server subscribes through `pi-session-events` and sends only the entry ID, job ID and chunk count over the browser channel.

After changing the web plugin, restart `pi-web-sessiond` and reload the browser. Ordinary CLI extension changes still use `/reload`.

## Controls

- **Alt+R:** idle → read the latest completed, speakable assistant reply; reading → pause the current reply, even if a newer reply exists; paused → resume the same reply, or replace it if a newer reply exists.
- **Alt+C:** read the latest language-tutor correction (the corrected sentence from `pi-language-tutor`'s review: `rephrase` in check mode, `sentence` in tutor mode). It starts speech even while another reply is being read; pause/resume/stop with Alt+R or `/voice-speak-stop`. The correction arrives over the extension event bus (`language-tutor:review`, `{ id, text }`), published by the `report-review-events.patch` patch in the pi-language-tutor module; an empty text or a session-tree jump clears it.
- **`/voice-speak`:** wait for the agent to settle, then read its latest reply.
- **`/voice-speak text`:** read supplied text immediately.
- **`/voice-speak-stop`:** stop playback and cancel any read command still waiting for the agent.

Reply identity is the session entry ID, not text equality.
Only persisted assistant text from the current branch is selected; thinking, tool output, failed/aborted messages and code blocks are excluded.
Markdown is tokenized with `marked`: nested lists and link labels are read, inline names are preserved, and table cells are separated by pauses.
Symbols `_` and `/` in prose and inline names become spaces, so `foo_bar` and `usr/cli` are read as words by both backends.
The first chunk is capped at 40 UTF-16 code units to start playback sooner, subsequent chunks at 100.
Long sentences split preferentially at clause boundaries, then spaces, without splitting surrogate pairs.
Pause during synthesis holds the completed audio until resume and prevents further synthesis while paused.

Playback does not display a footer status; failures use Pi notifications, never direct terminal output.
Session shutdown/reload/switch closes both processes; tree navigation stops the current read.
CLI narration remains manual. Loading the extension and completing an agent run start no local audio processes.
Fcitx5 vinput is unaffected.
The model remains at `~/.pi/models/tts/kokoro-multi-lang-v1_1`; native diagnostics go to `<Pi agent directory>/read-aloud.log` (normally `~/.pi/agent/read-aloud.log`).

## Synthesis

`synthesis/doubao.mjs` exposes `Doubao({ apiKey, voice, speed?, endpoint?, fetch? })` with the same `synthesize(text, { signal })` contract.
It requests mono 24 kHz PCM, decodes base64 `audio` events until `final`, and converts s16le to float samples; `error` events and HTTP failures reject with the server message.
Aborting cancels the stream.

`synthesis/cache.mjs` wraps the selected backend in `synthesis/index.mjs` with an in-memory 64 MiB LRU cache keyed by chunk text (~11 minutes of 24 kHz mono float32 PCM).
Replaying recent replies in the CLI or PI WEB avoids re-synthesizing or re-billing; failed/aborted chunks are never cached, nothing is written to disk, and `close()` clears the cache.

`synthesis/kokoro/index.mjs` exposes `Kokoro({ modelDir, logPath })`, `synthesize(text, { signal })` and `close()`.
A request accepts at most 600 UTF-16 code units; only one request may be active.
The caller splits longer replies instead of retaining an entire reply's audio.

`synthesis/kokoro/worker.mjs` is the only process that loads sherpa-onnx.
It keeps the model warm across requests and returns mono 24 kHz float samples over IPC.
After five minutes without synthesis the backend releases the worker, even if playback is paused.
This does not discard buffered audio or change the playback position; the next synthesis reloads the model.
Its stdout/stderr go directly to the specified append-only log, created with mode 0600.
The log may contain text/phonemes from the reply; it is not a general Pi stderr log.
Known native pronunciation diagnostics remain in the log without modifying the model.

Cancellation terminates the private worker and discards the current chunk; the next request reloads the model.
`close()` rejects active work and waits for children to exit; a worker also exits when its parent disconnects.
Synthesis failures and unexpected worker exits reject normally instead of crashing Pi.

## Playback

`cli/player.mjs` owns one mpv process per reply.
Mono float PCM arrives through stdin; JSON commands and acknowledgements use inherited fd 3, with no public socket.
`write()` applies backpressure, `setPaused()` waits for mpv's acknowledgement, and `end()` waits until the last audio finishes.
`stop()` rejects pending work and reaps the process.
A player can start paused, so a pause during synthesis never leaks the first audio.
mpv configuration files and terminal input are disabled; read-ahead is capped at 256 KiB.
Player diagnostics are captured and bounded, not printed into Pi.

## Home Manager

`default.nix` installs the local npm package, the unchanged model symlink and mpv on x86-64/AArch64 Linux.
It replaces the old voicekit module/pin and does not change Pi settings or the Pi launcher.
No manual stderr redirection is needed.
The Kokoro model stays installed so the key-file fallback keeps working.
After a Home Manager activation, restart Pi or run `/reload` to unload the old extension.
Building and testing this module does not activate it.

## Verification

```sh
nix eval -f usr/cli/basic/pi/extensions/pi-read-aloud/test.nix
nix-build usr/cli/basic/pi/extensions/pi-read-aloud/check.nix --no-out-link
```

The check builds the native npm dependency with Nix ELF fixups and runs under a disposable HOME.
It exercises actual Chinese, English and mixed-language synthesis, checks finite audible samples, proves native diagnostics stay out of the parent terminal and native libraries stay out of the parent process, verifies model reuse, and tests cancellation, shutdown, worker crashes and recovery.
Playback tests use actual mpv with `--ao=null`: its real playback clock must freeze/resume, a paused write must apply backpressure, EOF must finish cleanly, and cancellation must reap the process without uncaught socket errors.
Control tests cover newer replies (including identical text with different IDs), pause during synthesis, rapid controls, cleanup and failures.
The installed Pi loader also runs the registered commands/shortcut through actual native synthesis and mpv, checking empty startup, cancelled idle waits, branch changes, explicit speech, stop and shutdown with clean parent output.
A separate real Pi RPC process verifies slash-command dispatch without starting an LLM run, session replacement, active-playback shutdown on stdin EOF, child-process reaping, valid JSONL output and empty stderr.
