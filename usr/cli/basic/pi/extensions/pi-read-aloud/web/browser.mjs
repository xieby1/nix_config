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

  resume() {
    const AudioContext = globalThis.AudioContext ?? globalThis.webkitAudioContext;
    if (AudioContext === undefined) throw new Error('This browser does not support audio playback');
    this.context ??= new AudioContext();
    return this.context.resume();
  }

  async start(entryId, url) {
    this.stop();
    const generation = this.generation;
    await this.resume();
    if (this.generation !== generation) return;

    const abort = new AbortController();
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
        signal.throwIfAborted();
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

// PI WEB v5 has no composer slot. Invoke the registered action to get a fresh, machine-bound backend.
function mountToggle(actionId, signal) {
  const app = globalThis.document?.querySelector?.('pi-web-app');
  if (!app?.addController || !app.getDefaultActions || !app.runAction) return () => {};
  const action = () => app.getDefaultActions().find(item => item.id === actionId);
  const button = document.createElement('button');
  button.type = 'button';
  button.className = 'ui-button ui-button--icon icon-button';
  button.setAttribute('aria-label', 'Auto read aloud');
  button.onclick = () => {
    const toggle = action();
    if (toggle) app.runAction(toggle);
  };
  let editor, machine;
  const controller = {
    hostUpdated() {
      const current = app.shadowRoot.querySelector('prompt-editor');
      if (current === editor && current?.machineId === machine && button.isConnected) return;
      editor = current;
      machine = current?.machineId;
      if (!current || !action()) return button.remove();
      current.updateComplete.then(() => {
        if (!signal.aborted && current === editor && current.isConnected) {
          current.shadowRoot.querySelector('.ui-composer-actions')?.prepend(button);
        }
      });
    },
  };
  app.addController(controller);
  controller.hostUpdated();
  signal.addEventListener('abort', () => {
    app.removeController(controller);
    button.remove();
  }, { once: true });
  return enabled => {
    button.title = enabled ? 'Disable auto read aloud' : 'Enable auto read aloud';
    button.setAttribute('aria-pressed', String(enabled));
    button.style.color = enabled ? 'var(--pi-accent)' : '';
    button.style.background = enabled ? 'var(--pi-selection-bg)' : '';
    const sound = enabled ? 'M16 8q4 4 0 8M19 5q7 7 0 14' : 'M16 9l6 6m0-6-6 6';
    button.innerHTML = `<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true">
      <path fill="currentColor" d="M2 9v6h5l6 5V4L7 9Z"/>
      <path fill="none" stroke="currentColor" stroke-width="2" d="${sound}"/>
    </svg>`;
  };
}

function subscribe(backend, workspace, sessionId, reader, signal) {
  const peer = backend.forScope({ kind: 'workspace', projectId: workspace.projectId, workspaceId: workspace.id });
  let lastEntry, retry;
  const onData = frame => {
    if (signal.aborted || typeof frame?.entryId !== 'string' || typeof frame.id !== 'string' || frame.entryId === lastEntry) return;
    lastEntry = frame.entryId;
    const url = peer.resourceUrl('speech.read', { id: frame.id });
    void reader.start(frame.entryId, url).catch(error => {
      if (!signal.aborted && error.name !== 'AbortError') console.error('PI WEB auto read aloud:', error);
    });
  };
  // The selected session may still be starting. Channels also expire or close on runtime replacement.
  let delay = 500;
  async function connect() {
    try {
      const channel = await peer.openChannel('speech.subscribe', { sessionId }, { signal, onData });
      delay = 500;
      await channel.closed;
    } catch (error) {
      if (!signal.aborted && delay === 500) console.warn('PI WEB auto read aloud reconnecting:', error);
    }
    if (!signal.aborted) {
      retry = setTimeout(connect, delay);
      delay = Math.min(30000, delay * 2);
    }
  }
  signal.addEventListener('abort', () => clearTimeout(retry), { once: true });
  void connect();
}

export function createPlugin() {
  return {
    apiVersion: 5,
    name: 'Read aloud',
    activate: ({ svg, selection, lifetimeSignal, runtimePluginId }) => {
      const reader = new BrowserReader();
      const showEnabled = mountToggle(`${runtimePluginId}:auto`, lifetimeSignal);
      showEnabled(false);
      let autoBackend, subscription, selected;
      function follow(snapshot) {
        const { selectedSession: session, selectedWorkspace: workspace, selectedMachine } = snapshot;
        const machineId = selectedMachine?.id ?? 'local';
        const key = JSON.stringify([machineId, workspace?.projectId, workspace?.id, session?.id, session?.archived, session?.pending]);
        if (selected === key) return;
        selected = key;
        subscription?.abort();
        reader.stop();
        if (!autoBackend || autoBackend.machineId !== machineId || !workspace || !session || session.archived || session.pending) return;
        subscription = new AbortController();
        subscribe(autoBackend, workspace, session.id, reader, subscription.signal);
      }
      if (selection) follow(selection.getSnapshot());
      const unsubscribe = selection?.subscribe(follow);
      lifetimeSignal.addEventListener('abort', () => {
        unsubscribe?.();
        subscription?.abort();
        void reader.close();
      }, { once: true });
      return {
        contributions: {
          actions: [{
            id: 'auto', title: 'Toggle auto read aloud',
            async run({ backend }) {
              if (!autoBackend) {
                if (!backend || !selection) throw new Error('Auto read aloud is unavailable on this PI WEB host');
                await reader.resume();
                if (lifetimeSignal.aborted) return;
                autoBackend = backend;
              } else autoBackend = undefined;
              showEnabled(!!autoBackend);
              selected = undefined;
              follow(selection.getSnapshot());
            },
          }],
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
              const generation = reader.generation;
              const result = await peer.request('speech.start', { text: context.message.text });
              if (reader.generation !== generation) return;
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
