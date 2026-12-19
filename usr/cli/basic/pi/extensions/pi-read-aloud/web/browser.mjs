const SAMPLE_RATE = 24000;

class BrowserReader {
  context;
  abort;
  entryId;
  generation = 0;
  nextTime = 0;
  sources = new Set();
  wake;
  paused = false;
  changed = () => {};

  async toggle() {
    if (this.entryId === undefined) return;
    const generation = this.generation;
    this.paused = !this.paused;
    this.changed();
    try {
      if (this.paused) await this.context.suspend();
      else {
        await this.resume();
        if (generation === this.generation) this.wake?.();
      }
    } catch (error) {
      if (generation === this.generation) this.stop();
      throw error;
    }
  }

  resume() {
    const AudioContext = globalThis.AudioContext ?? globalThis.webkitAudioContext;
    if (AudioContext === undefined) throw new Error('This browser does not support audio playback');
    this.context ??= new AudioContext();
    return this.context.resume();
  }

  async start(entryId, peer, { id, count }, subscription) {
    if (typeof id !== 'string' || !Number.isSafeInteger(count) || count < 1) throw new Error('Invalid read-aloud job');
    this.stop();
    const generation = this.generation;
    await this.resume();
    if (this.generation !== generation || subscription?.aborted) return;

    const abort = new AbortController();
    this.abort = abort;
    this.entryId = entryId;
    this.nextTime = this.context.currentTime;
    this.changed();

    const fetchChunk = async index => {
      const url = peer.resourceUrl('speech.read', { id, index });
      const response = await fetch(url, { signal: abort.signal });
      if (!response.ok || response.body === null) throw new Error(`Read aloud failed: HTTP ${response.status}`);
      return response;
    };
    try {
      const first = await fetchChunk(0);
      void this.consume(first, fetchChunk, count, abort.signal).catch(error => {
        if (!abort.signal.aborted) console.error('PI WEB read aloud:', error);
        if (this.generation === generation) this.stop();
      });
    } catch (error) {
      if (abort.signal.aborted) return;
      this.stop();
      throw error;
    }
  }

  async consume(first, fetchChunk, count, signal) {
    for (let index = 0; index < count; index++) {
      // At most one chunk ahead of the playing source, including requests in flight.
      while (!signal.aborted && (this.paused || this.sources.size >= 2)) {
        await new Promise(resolve => { this.wake = resolve; });
      }
      signal.throwIfAborted();
      const response = index === 0 ? first : await fetchChunk(index);
      const bytes = new Uint8Array(await response.arrayBuffer());
      signal.throwIfAborted();
      if (!bytes.length || bytes.length % 2) throw new Error('Truncated read-aloud audio stream');
      this.schedule(bytes, index === count - 1);
    }
  }

  schedule(bytes, last) {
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
      if (!this.sources.delete(source)) return;
      this.wake?.();
      if (last) {
        this.entryId = undefined;
        this.paused = false;
        this.changed();
      }
    }, { once: true });
    source.start(start);
  }

  stop() {
    this.generation++;
    this.abort?.abort();
    this.abort = undefined;
    this.wake?.();
    this.wake = undefined;
    for (const source of this.sources) {
      try { source.stop(); } catch {}
    }
    this.sources.clear();
    this.entryId = undefined;
    this.paused = false;
    this.nextTime = 0;
    this.changed();
  }

  close() {
    this.stop();
    return this.context?.close();
  }
}

const speaker = 'M3 9v6h4l5 4V5L7 9H3Zm13.5 3a4.5 4.5 0 0 0-2.1-3.8v7.6a4.5 4.5 0 0 0 2.1-3.8Zm0-8.5v2.1a8 8 0 0 1 0 12.8v2.1a10 10 0 0 0 0-17Z';
const speakerIcon = svg => svg`<svg width="16" height="16" viewBox="0 0 24 24" aria-hidden="true" focusable="false" data-read-aloud>
  <path fill="currentColor" d=${speaker}/>
</svg>`;

function renderPlayback(button, reader, active) {
  button.title = !active ? 'Read aloud' : reader.paused ? 'Resume reading' : 'Pause reading';
  button.setAttribute('aria-label', button.title);
  const path = !active ? speaker : reader.paused ? 'M6 4v16l14-8Z' : 'M5 4h5v16H5ZM14 4h5v16h-5Z';
  button.querySelector('path').setAttribute('d', path);
}

// PI WEB caches message actions. Refresh the visible menu using the same source index as its action.
function renderMenu(menu, reader) {
  const button = menu?.querySelector?.('svg[data-read-aloud]')?.closest('button');
  if (!button) return;
  const chat = menu.getRootNode().host;
  const index = Number(menu.closest('[data-index]')?.dataset.index) - chat.messageStart;
  const entryId = chat.messages?.[index]?.entryId;
  renderPlayback(button, reader, entryId !== undefined && entryId === reader.entryId);
}

// PI WEB v5 has no composer slot. Invoke the registered action to get a fresh, machine-bound backend.
function mountControls(actionId, reader, signal) {
  const app = globalThis.document?.querySelector?.('pi-web-app');
  if (!app?.addController || !app.getDefaultActions || !app.runAction) return {};
  const action = () => app.getDefaultActions().find(item => item.id === actionId);
  const button = document.createElement('button');
  button.type = 'button';
  button.className = 'ui-button ui-button--icon icon-button';
  const group = document.createElement('div');
  group.className = 'ui-toolbar-group';
  group.setAttribute('role', 'group');
  group.setAttribute('aria-label', 'Read aloud playback');
  group.style.cssText = '--ui-control-size: 36px; background: var(--pi-selection-bg)';
  const playback = button.cloneNode();
  playback.innerHTML = '<svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor"/></svg>';
  playback.onclick = () => reader.toggle().catch(error => console.error('PI WEB read aloud:', error));
  const stop = button.cloneNode();
  stop.title = 'Stop reading';
  stop.setAttribute('aria-label', stop.title);
  stop.innerHTML = '<svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="5" width="14" height="14" rx="2" fill="currentColor"/></svg>';
  stop.onclick = () => reader.stop();
  group.append(playback, stop);
  const showPlayback = () => {
    const active = reader.entryId !== undefined;
    group.style.display = active ? '' : 'none';
    if (active) renderPlayback(playback, reader, true);
  };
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
      if (!current || !action()) {
        button.remove();
        group.remove();
        return;
      }
      current.updateComplete.then(() => {
        if (!signal.aborted && current === editor && current.isConnected) {
          current.shadowRoot.querySelector('.ui-composer-actions')?.prepend(button, group);
        }
      });
    },
  };
  app.addController(controller);
  controller.hostUpdated();
  signal.addEventListener('abort', () => {
    app.removeController(controller);
    button.remove();
    group.remove();
  }, { once: true });
  const showEnabled = enabled => {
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
  return { showEnabled, showPlayback };
}

function subscribe(backend, workspace, sessionId, reader, signal) {
  const peer = backend.forScope({ kind: 'workspace', projectId: workspace.projectId, workspaceId: workspace.id });
  let lastEntry, retry;
  const onData = frame => {
    if (signal.aborted || typeof frame?.entryId !== 'string' || typeof frame.id !== 'string' || frame.entryId === lastEntry) return;
    lastEntry = frame.entryId;
    if (reader.paused) return;
    void reader.start(frame.entryId, peer, frame, signal).catch(error => {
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
      const controls = mountControls(`${runtimePluginId}:auto`, reader, lifetimeSignal);
      controls.showEnabled?.(false);
      let openMenu;
      globalThis.document?.addEventListener('click', event => {
        openMenu = event.composedPath().find(node => node.localName === 'pi-message-actions-menu');
        if (openMenu) renderMenu(openMenu, reader);
      }, { capture: true, signal: lifetimeSignal });
      reader.changed = () => {
        controls.showPlayback?.();
        if (openMenu?.isConnected) renderMenu(openMenu, reader);
      };
      reader.changed();
      let autoBackend, subscription, selected;
      function follow(snapshot) {
        const { selectedSession: session, selectedWorkspace: workspace, selectedMachine } = snapshot;
        const machineId = selectedMachine?.id ?? 'local';
        const key = JSON.stringify([machineId, workspace?.projectId, workspace?.id, session?.id, session?.archived, session?.pending]);
        if (selected === key) return;
        selected = key;
        reader.stop();
        updateSubscription(snapshot);
      }
      function updateSubscription({ selectedSession: session, selectedWorkspace: workspace, selectedMachine }) {
        subscription?.abort();
        const machineId = selectedMachine?.id ?? 'local';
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
                if (!reader.paused) await reader.resume();
                if (lifetimeSignal.aborted) return;
                autoBackend = backend;
              } else autoBackend = undefined;
              controls.showEnabled?.(!!autoBackend);
              updateSubscription(selection.getSnapshot());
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
              const menu = openMenu;
              if (reader.entryId === context.message.entryId) {
                await reader.toggle();
                menu?.close?.();
                return;
              }
              const peer = context.backend?.forScope({ kind: 'machine' }) ?? context.peer;
              if (peer?.request === undefined || peer.resourceUrl === undefined) {
                throw new Error('Read aloud is unavailable on this PI WEB host');
              }
              const generation = reader.generation;
              const result = await peer.request('speech.start', { text: context.message.text });
              if (reader.generation !== generation) return;
              await reader.start(context.message.entryId, peer, result ?? {});
              menu?.close?.();
            },
          }],
        },
      };
    },
  };
}

export default createPlugin();
