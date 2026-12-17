import { getAgentDir, type ExtensionAPI, type ExtensionContext } from '@earendil-works/pi-coding-agent';
import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { Kokoro } from './backend.mjs';
import { Doubao } from './doubao.mjs';
import { Player } from './player.mjs';
import { Reader } from './reader.mjs';
import { latestReply, speechText } from './text.mjs';

const DOUBAO_KEY_FILE = 'Gist/Vault/AI/volcengine/tts.txt';
const DOUBAO_VOICE = 'multi_female_tuanzi_v3_uranus_bigtts'; // 团子 3.0
const DOUBAO_SPEED = 1.2; // voice_settings.speed, 0.5-2.0

function readKey() {
  try { return readFileSync(join(homedir(), DOUBAO_KEY_FILE), 'utf8').trim(); } catch { return ''; }
}

export default function (pi: ExtensionAPI) {
  let context: ExtensionContext | undefined;
  let version = 0;
  let disposed = false;
  // The key file decides the cloud backend, so machines without it stay on local Kokoro.
  const doubaoKey = readKey();
  const backend = doubaoKey
    ? new Doubao({ apiKey: doubaoKey, voice: DOUBAO_VOICE, speed: DOUBAO_SPEED })
    : new Kokoro({
        modelDir: join(homedir(), '.pi/models/tts/kokoro-multi-lang-v1_1'),
        logPath: join(getAgentDir(), 'read-aloud.log'),
      });
  const notify = (text: string, level: 'info' | 'error' = 'info') => {
    if (context?.hasUI) context.ui.notify(text, level);
  };
  const reader = new Reader({
    backend,
    createPlayer: options => new Player(options),
    onError: error => notify(`Read aloud: ${error.message}`, 'error'),
  });
  const stop = () => { version++; return reader.stop(); };
  let review: { id: string; text: string } | undefined;
  const unsubscribeReview = pi.events.on('language-tutor:review', data => {
    if (disposed) return;
    const { id, text } = data as { id?: string; text?: string };
    const spoken = text ? speechText(text) : '';
    review = spoken ? { id: id ?? spoken, text: spoken } : undefined;
  });

  pi.registerShortcut('alt+r', {
    description: 'Read latest reply, pause, or resume / switch to a newer reply',
    handler: async ctx => {
      if (disposed) return;
      version++; context = ctx;
      const reply = reader.state === 'reading' ? undefined : latestReply(ctx.sessionManager.getBranch());
      if (!reply && reader.state === 'idle') notify('No assistant reply with speakable text.');
      else reader.toggle(reply);
    },
  });
  pi.registerShortcut('alt+c', {
    description: 'Read the latest language tutor correction',
    handler: async ctx => {
      if (disposed) return;
      version++; context = ctx;
      if (!review) notify('No language tutor correction with speakable text.');
      else reader.start(review);
    },
  });
  pi.registerCommand('voice-speak', {
    description: 'Read the latest completed assistant reply, or the supplied text',
    handler: async (args, ctx) => {
      if (disposed) return;
      const request = ++version;
      if (!args.trim()) await ctx.waitForIdle();
      if (disposed || request !== version) return;
      context = ctx;
      const latest = latestReply(ctx.sessionManager.getBranch());
      const reply = args.trim() ? { id: latest?.id, text: speechText(args) } : latest;
      if (!reply?.text) notify('No assistant reply with speakable text.');
      else reader.start(reply);
    },
  });
  pi.registerCommand('voice-speak-stop', {
    description: 'Stop speech and cancel a pending read request',
    handler: async () => { if (!disposed) await stop(); },
  });
  pi.on('session_tree', () => { review = undefined; return stop(); });
  pi.on('session_shutdown', async () => {
    disposed = true;
    context = undefined;
    unsubscribeReview();
    await reader.close();
  });
}
