const SAMPLE_RATE = 24000;

class BrowserReader {
  context;
  abort;
  entryId;
  generation = 0;
  nextTime = 0;
  sources = new Set();
  streamDone = false;

  isReading(entryId) {
    return this.entryId === entryId;
  }

  async start(entryId, url) {
    this.stop();
    const AudioContext = globalThis.AudioContext ?? globalThis.webkitAudioContext;
    if (AudioContext === undefined) throw new Error('This browser does not support audio playback');
    this.context ??= new AudioContext();
    await this.context.resume();

    const abort = new AbortController();
    const generation = ++this.generation;
    this.abort = abort;
    this.entryId = entryId;
    this.nextTime = this.context.currentTime;

    let response;
    try {
      response = await fetch(url, { signal: abort.signal });
      if (!response.ok || response.body === null) throw new Error(`Read aloud failed: HTTP ${response.status}`);
    } catch (error) {
      if (this.generation === generation) this.stop();
      throw error;
    }

    void this.consume(response.body, abort.signal, generation).catch(error => {
      if (!abort.signal.aborted) console.error('PI WEB read aloud:', error);
      if (this.generation === generation) this.stop();
    });
  }

  async consume(body, signal, generation) {
    const reader = body.getReader();
    let carry;
    try {
      while (true) {
        signal.throwIfAborted();
        const { done, value } = await reader.read();
        if (done) break;
        if (!value.length) continue;
        let bytes = value;
        if (carry !== undefined) {
          bytes = new Uint8Array(1 + value.length);
          bytes[0] = carry;
          bytes.set(value, 1);
          carry = undefined;
        }
        if (bytes.length % 2 === 1) {
          carry = bytes[bytes.length - 1];
          bytes = bytes.subarray(0, bytes.length - 1);
        }
        if (bytes.length) this.schedule(bytes, generation);
      }
      if (carry !== undefined) throw new Error('Truncated read-aloud audio stream');
      this.streamDone = true;
      this.finishIfDone(generation);
    } finally {
      reader.releaseLock();
    }
  }

  schedule(bytes, generation) {
    if (this.generation !== generation || this.context === undefined) return;
    const audio = this.context.createBuffer(1, bytes.length / 2, SAMPLE_RATE);
    const samples = audio.getChannelData(0);
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    for (let index = 0; index < samples.length; index++) samples[index] = view.getInt16(index * 2, true) / 32768;
    const source = this.context.createBufferSource();
    source.buffer = audio;
    source.connect(this.context.destination);
    const start = Math.max(this.nextTime, this.context.currentTime + 0.01);
    this.nextTime = start + audio.duration;
    this.sources.add(source);
    source.addEventListener('ended', () => {
      this.sources.delete(source);
      this.finishIfDone(generation);
    }, { once: true });
    source.start(start);
  }

  finishIfDone(generation) {
    if (this.generation === generation && this.streamDone && this.sources.size === 0) this.entryId = undefined;
  }

  stop() {
    this.generation++;
    this.abort?.abort();
    this.abort = undefined;
    for (const source of this.sources) {
      try { source.stop(); } catch {}
    }
    this.sources.clear();
    this.entryId = undefined;
    this.streamDone = false;
    this.nextTime = 0;
  }

  close() {
    this.stop();
    return this.context?.close();
  }
}

const speakerIcon = svg => svg`<svg width="16" height="16" viewBox="0 0 24 24" aria-hidden="true" focusable="false">
  <path fill="currentColor" d="M3 9v6h4l5 4V5L7 9H3Zm13.5 3a4.5 4.5 0 0 0-2.1-3.8v7.6a4.5 4.5 0 0 0 2.1-3.8Zm0-8.5v2.1a8 8 0 0 1 0 12.8v2.1a10 10 0 0 0 0-17Z"/>
</svg>`;

// PI WEB has no message-action closeMenu API; close only the owning menu on success so errors stay visible.
function findOpenActionsMenu() {
  let active = globalThis.document?.activeElement;
  while (active?.shadowRoot?.activeElement) active = active.shadowRoot.activeElement;
  const fromActive = active?.closest?.('pi-message-actions-menu');
  if (fromActive) return fromActive;
  const stack = [globalThis.document?.body].filter(Boolean);
  while (stack.length) {
    const root = stack.pop();
    const open = root.querySelector?.('pi-message-actions-menu[open]');
    if (open) return open;
    for (const element of root.querySelectorAll?.('*') ?? []) {
      if (element.shadowRoot) stack.push(element.shadowRoot);
    }
  }
}

export function createPlugin() {
  return {
    apiVersion: 5,
    name: 'Read aloud',
    activate: ({ svg, selection, lifetimeSignal }) => {
      const reader = new BrowserReader();
      let selectedSession;
      const unsubscribe = selection?.subscribe(snapshot => {
        const session = snapshot.selectedSession?.id;
        if (selectedSession !== undefined && session !== selectedSession) reader.stop();
        selectedSession = session;
      });
      lifetimeSignal.addEventListener('abort', () => {
        unsubscribe?.();
        void reader.close();
      }, { once: true });
      return {
        contributions: {
          messageActions: [{
            id: 'read-aloud',
            target: 'entry',
            title: 'Read aloud',
            icon: speakerIcon(svg),
            ariaLabel: ({ message }) => `Read aloud ${message.role} message`,
            visible: ({ message }) => message.role === 'assistant' && message.text.trim().length > 0,
            enabled: ({ session }) => !session.archived,
            run: async context => {
              const menu = findOpenActionsMenu();
              if (reader.isReading(context.message.entryId)) {
                reader.stop();
                menu?.close?.();
                return { title: 'Stopped', ariaLabel: 'Stopped' };
              }
              const peer = context.backend?.forScope({ kind: 'machine' }) ?? context.peer;
              if (peer?.request === undefined || peer.resourceUrl === undefined) {
                throw new Error('Read aloud is unavailable on this PI WEB host');
              }
              const result = await peer.request('speech.start', { text: context.message.text });
              if (!result || typeof result !== 'object' || typeof result.id !== 'string') {
                throw new Error('Read aloud did not return a request id');
              }
              await reader.start(context.message.entryId, peer.resourceUrl('speech.read', { id: result.id }));
              menu?.close?.();
              return { title: 'Reading', ariaLabel: 'Reading' };
            },
          }],
        },
      };
    },
  };
}

export default createPlugin();
