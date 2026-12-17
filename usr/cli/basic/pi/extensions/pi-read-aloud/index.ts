import { getAgentDir, type ExtensionAPI, type ExtensionContext } from '@earendil-works/pi-coding-agent';
import { join } from 'node:path';
import { createSpeechBackend } from './synthesis/index.mjs';
import { Player } from './cli/player.mjs';
import { Reader } from './cli/reader.mjs';
import { latestReply, speechText } from './text.mjs';

export default function (pi: ExtensionAPI) {
  let context: ExtensionContext | undefined;
  let version = 0;
  let disposed = false;
  const backend = createSpeechBackend({ logPath: join(getAgentDir(), 'read-aloud.log') });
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

  // Only the last persisted turn can be a reply. Retries and continuations can replace it.
  let pendingReply: string | undefined;
  pi.on('agent_start', () => { pendingReply = undefined; });
  pi.on('turn_end', event => {
    pendingReply = event.outcome === 'completed' && event.toolResults.length === 0 ? event.messageEntryId : undefined;
  });
  pi.on('agent_settled', (event, ctx) => {
    const entryId = pendingReply;
    pendingReply = undefined;
    if (disposed || event.aborted || !entryId) return;
    const entry = ctx.sessionManager.getEntry(entryId);
    if (entry?.type !== 'message' || entry.message.role !== 'assistant' || entry.message.stopReason !== 'stop') return;
    const text = entry.message.content.filter(block => block.type === 'text').map(block => block.text).join('\n\n');
    if (text.trim()) pi.events.emit('pi-read-aloud:reply', { entryId, text });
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
