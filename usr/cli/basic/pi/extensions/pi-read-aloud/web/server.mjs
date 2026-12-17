import { randomUUID } from 'node:crypto';
import { createSpeechBackend } from '../synthesis/index.mjs';
import { speechChunks, speechText } from '../text.mjs';

const MAX_TEXT_LENGTH = 200_000;
const MAX_PENDING_JOBS = 16;

// Declare the public v5 capability locally so the standalone package needs no PI WEB dependency.
const sessionEvents = {
  pluginId: 'pi-web.host', id: 'pi-session-events', version: 1,
  parse(value) {
    if (value?.version !== 1 || typeof value.connect !== 'function') throw new Error('Invalid PI session events capability');
    return value;
  },
};

function parseText(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) throw new Error('Invalid read-aloud input');
  const { text } = input;
  if (typeof text !== 'string' || !text.length || text.length > MAX_TEXT_LENGTH) {
    throw new Error('Read-aloud text is empty or too long');
  }
  return speechText(text);
}

function pcmBytes({ samples, sampleRate }) {
  if (!(samples instanceof Float32Array) || !samples.length || sampleRate !== 24000) {
    throw new Error('Speech backend returned invalid audio');
  }
  const pcm = Buffer.allocUnsafe(samples.length * 2);
  for (let index = 0; index < samples.length; index++) {
    const sample = Math.max(-1, Math.min(1, samples[index]));
    pcm.writeInt16LE(Math.round(sample * (sample < 0 ? 32768 : 32767)), index * 2);
  }
  return pcm;
}

export function createPlugin({ backend = createSpeechBackend() } = {}) {
  return {
    apiVersion: 5,
    name: 'Read aloud',
    requires: [sessionEvents],
    activate: () => {
      const jobs = new Map();
      let active, events;

      function createJob(text) {
        if (jobs.size >= MAX_PENDING_JOBS) jobs.delete(jobs.keys().next().value);
        const id = randomUUID();
        jobs.set(id, text);
        return id;
      }

      return {
        start({ capabilities }) { events = capabilities.resolve(sessionEvents); },
        peer: {
          async openChannel({ operation, scope, input, signal, send }) {
            if (operation !== 'speech.subscribe' || scope.kind !== 'workspace' || typeof input?.sessionId !== 'string') {
              throw new Error('Expected a workspace speech subscription with a session id');
            }
            const { projectId, id: workspaceId } = scope.workspace;
            const connection = await events.connect({ projectId, workspaceId, sessionId: input.sessionId });
            if (signal.aborted) connection.close();
            signal.throwIfAborted();
            signal.addEventListener('abort', connection.close, { once: true });
            const closed = new Promise(resolve => {
              if (connection.signal.aborted) resolve();
              else connection.signal.addEventListener('abort', () => resolve(), { once: true });
            });
            connection.on('pi-read-aloud:reply', reply => {
              if (signal.aborted || typeof reply?.entryId !== 'string') return;
              const text = parseText(reply);
              if (text) send({ entryId: reply.entryId, id: createJob(text) });
            });
            return { receive() {}, closed, close: connection.close };
          },
          request({ operation, input }) {
            if (operation !== 'speech.start') throw new Error(`Unknown read-aloud operation: ${operation}`);
            const text = parseText(input);
            if (!text) throw new Error('Read-aloud text has no speakable content');
            return { id: createJob(text) };
          },
          resource({ operation, input, signal }) {
            if (operation !== 'speech.read') throw new Error(`Unknown read-aloud operation: ${operation}`);
            const id = input && typeof input === 'object' && !Array.isArray(input) ? input.id : undefined;
            const text = typeof id === 'string' ? jobs.get(id) : undefined;
            if (text === undefined) throw new Error('Unknown read-aloud request');
            jobs.delete(id);

            active?.abort();
            const controller = new AbortController();
            active = controller;
            const streamSignal = AbortSignal.any([signal, controller.signal]);

            const body = (async function* () {
              try {
                for (const chunk of speechChunks(text)) {
                  streamSignal.throwIfAborted();
                  yield pcmBytes(await backend.synthesize(chunk, { signal: streamSignal }));
                }
              } finally {
                if (active === controller) active = undefined;
              }
            })();

            return { body, contentType: 'application/octet-stream' };
          },
        },
        async dispose() {
          active?.abort();
          active = undefined;
          jobs.clear();
          await backend.close();
        },
      };
    },
  };
}

export default createPlugin();
