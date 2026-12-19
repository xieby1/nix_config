import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { Kokoro } from './kokoro/index.mjs';
import { Doubao } from './doubao.mjs';
import { CachedBackend } from './cache.mjs';

const DOUBAO_KEY_FILE = 'Gist/Vault/AI/volcengine/tts.txt';
const DOUBAO_VOICE = 'multi_female_tuanzi_v3_uranus_bigtts'; // 团子 3.0
const DOUBAO_SPEED = 1.2; // voice_settings.speed, 0.5-2.0

function readKey() {
  try { return readFileSync(join(homedir(), DOUBAO_KEY_FILE), 'utf8').trim(); } catch { return ''; }
}

export function createSpeechBackend({ logPath = join(homedir(), '.pi/agent/read-aloud.log') } = {}) {
  const doubaoKey = readKey();
  const backend = doubaoKey
    ? new Doubao({ apiKey: doubaoKey, voice: DOUBAO_VOICE, speed: DOUBAO_SPEED })
    : new Kokoro({
        modelDir: join(homedir(), '.pi/models/tts/kokoro-multi-lang-v1_1'),
        logPath,
      });
  return new CachedBackend(backend);
}
