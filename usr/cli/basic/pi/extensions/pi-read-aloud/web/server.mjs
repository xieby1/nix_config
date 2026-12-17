import { randomUUID } from 'node:crypto';
import { createSpeechBackend } from '../synthesis/index.mjs';
import { speechChunks, speechText } from '../text.mjs';

const MAX_TEXT_LENGTH = 200_000;
const MAX_PENDING_JOBS = 16;

function parseText(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) throw new Error('Invalid read-aloud input');
  const { text } = input;
  if (typeof text !== 'string' || !text.length || text.length > MAX_TEXT_LENGTH) {
    throw new Error('Read-aloud text is empty or too long');
  }
  const spoken = speechText(text);
  if (!spoken) throw new Error('Read-aloud text has no speakable content');
  return spoken;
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
    activate: () => {
      const jobs = new Map();
      let active;

      return {
        peer: {
          request({ operation, input }) {
            if (operation !== 'speech.start') throw new Error(`Unknown read-aloud operation: ${operation}`);
            const text = parseText(input);
            if (jobs.size >= MAX_PENDING_JOBS) jobs.delete(jobs.keys().next().value);
            const id = randomUUID();
            jobs.set(id, text);
            return { id };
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
