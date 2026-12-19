const DEFAULT_MAX_BYTES = 64 * 1024 * 1024; // ~11 min of 24 kHz mono float32 PCM.

/** Bounded in-memory LRU cache around a speech backend's synthesize/close contract. */
export class CachedBackend {
  #backend;
  #maxBytes;
  #entries = new Map();
  #bytes = 0;
  #closed = false;

  constructor(backend, { maxBytes = DEFAULT_MAX_BYTES } = {}) {
    this.#backend = backend;
    this.#maxBytes = maxBytes;
  }

  async synthesize(text, { signal } = {}) {
    signal?.throwIfAborted();
    const cached = this.#entries.get(text);
    if (cached !== undefined) {
      this.#entries.delete(text);
      this.#entries.set(text, cached);
      return cached;
    }
    const audio = await this.#backend.synthesize(text, { signal });
    const size = audio?.samples?.byteLength ?? 0;
    if (!this.#closed && size > 0 && size <= this.#maxBytes) {
      const existing = this.#entries.get(text);
      if (existing !== undefined) {
        this.#entries.delete(text);
        this.#bytes -= existing.samples.byteLength;
      }
      while (this.#bytes + size > this.#maxBytes && this.#entries.size > 0) {
        const [oldestKey, oldest] = this.#entries.entries().next().value;
        this.#entries.delete(oldestKey);
        this.#bytes -= oldest.samples.byteLength;
      }
      this.#entries.set(text, audio);
      this.#bytes += size;
    }
    return audio;
  }

  close() {
    this.#closed = true;
    this.#entries.clear();
    this.#bytes = 0;
    return this.#backend.close();
  }
}
