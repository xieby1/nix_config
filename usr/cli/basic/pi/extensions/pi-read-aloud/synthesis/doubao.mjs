import { randomUUID } from 'node:crypto';

const ENDPOINT = 'https://voice.cn-beijing.volces.com/api/v3/text-to-speech';

/** Doubao Seed TTS 3.0: one JSONL HTTP stream per phrase, PCM s16le in, float samples out. */
export class Doubao {
  constructor({ apiKey, voice, speed = 1.0, endpoint = ENDPOINT, fetch = globalThis.fetch }) {
    Object.assign(this, { apiKey, voice, speed, endpoint, fetch });
  }

  async close() {}

  async synthesize(text, { signal } = {}) {
    signal?.throwIfAborted();
    if (typeof text !== 'string' || !text.trim()) throw new Error('Speech text is empty');
    const response = await this.fetch(`${this.endpoint}/${encodeURIComponent(this.voice)}/streaming`, {
      method: 'POST',
      signal,
      headers: {
        'X-Api-Key': this.apiKey,
        'Content-Type': 'application/json',
        'X-Request-Id': randomUUID(),
      },
      body: JSON.stringify({
        text,
        output_format: { format: 'pcm', sample_rate: 24000 },
        voice_settings: { speed: this.speed },
        enable_inline_tag: false,
      }),
    });
    if (!response.ok) {
      const body = await response.text().catch(() => '');
      throw new Error(`Doubao HTTP ${response.status}: ${errorText(body) ?? body.slice(0, 200)}`);
    }
    const chunks = [];
    const decoder = new TextDecoder();
    let rest = '';
    let finished = false;
    const handle = line => {
      if (!line.trim()) return;
      let message;
      try { message = JSON.parse(line); } catch { throw new Error('Doubao returned invalid JSON'); }
      if (message.event === 'audio' && message.audio) {
        chunks.push(Buffer.from(message.audio, 'base64'));
      } else if (message.event === 'error') {
        throw new Error(`Doubao: ${message.error?.message ?? message.error?.code ?? 'error'}`);
      } else if (message.event === 'final') {
        finished = true;
      }
    };
    for await (const chunk of response.body) {
      rest += decoder.decode(chunk, { stream: true });
      for (let index; (index = rest.indexOf('\n')) >= 0;) {
        const line = rest.slice(0, index);
        rest = rest.slice(index + 1);
        handle(line);
        if (finished) break;
      }
      if (finished) break;
    }
    signal?.throwIfAborted();
    if (!finished) handle(rest + decoder.decode());
    const pcm = Buffer.concat(chunks);
    if (!pcm.length) throw new Error('Doubao returned no audio');
    const samples = new Float32Array(pcm.length >> 1);
    for (let index = 0; index < samples.length; index++) samples[index] = pcm.readInt16LE(index * 2) / 32768;
    return { samples, sampleRate: 24000 };
  }
}

function errorText(body) {
  for (const line of body.split('\n')) {
    try {
      const message = JSON.parse(line);
      if (message.event === 'error') return message.error?.message;
    } catch {}
  }
}
