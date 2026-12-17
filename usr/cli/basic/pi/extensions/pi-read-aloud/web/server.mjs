import { randomUUID } from 'node:crypto';
import { createSpeechBackend } from '../synthesis/index.mjs';
import { speechChunks, speechText } from '../text.mjs';

const MAX_TEXT_LENGTH = 200_000;
const MAX_JOBS_PER_POOL = 16;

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
      const pending = new Map();
      const playing = new Map();
      const lifetime = new AbortController();
      let events, ready = Promise.resolve();

      function remember(pool, id, job) {
        if (pool.size >= MAX_JOBS_PER_POOL) pool.delete(pool.keys().next().value);
        pool.set(id, job);
      }

      function createJob(text) {
        const id = randomUUID();
        const chunks = [...speechChunks(text)];
        remember(pending, id, { chunks, next: 0 });
        return { id, count: chunks.length };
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
              if (text) send({ entryId: reply.entryId, ...createJob(text) });
            });
            return { receive() {}, closed, close: connection.close };
          },
          request({ operation, input }) {
            if (operation !== 'speech.start') throw new Error(`Unknown read-aloud operation: ${operation}`);
            const text = parseText(input);
            if (!text) throw new Error('Read-aloud text has no speakable content');
            return createJob(text);
          },
          resource({ operation, input, signal }) {
            if (operation !== 'speech.read') throw new Error(`Unknown read-aloud operation: ${operation}`);
            const { id, index = 0 } = input ?? {};
            // Skipped auto-read notifications must not evict paused replies.
            const pool = index === 0 ? pending : playing;
            const job = pool.get(id);
            if (!job || job.next !== index) throw new Error('Unknown read-aloud request');
            pool.delete(id);
            const chunk = job.chunks[job.next++];
            if (job.next < job.chunks.length) remember(playing, id, job);

            const body = (async function* () {
              // Kokoro accepts one synthesis at a time. A different tab must wait, not cancel it.
              const request = AbortSignal.any([signal, lifetime.signal]);
              const audio = ready.then(() => {
                request.throwIfAborted();
                return backend.synthesize(chunk, { signal: request });
              });
              ready = audio.then(() => {}, () => {});
              yield pcmBytes(await audio);
            })();

            return { body, contentType: 'application/octet-stream' };
          },
        },
        async dispose() {
          lifetime.abort();
          pending.clear();
          playing.clear();
          await backend.close();
        },
      };
    },
  };
}

export default createPlugin();
