import { lexer } from 'marked';

/** Select persisted assistant text only; never thinking, tool results or failed replies. */
export function latestReply(entries) {
  for (let i = entries.length - 1; i >= 0; i--) {
    const { id, type, message } = entries[i];
    if (type !== 'message' || message.role !== 'assistant' || ['error', 'aborted'].includes(message.stopReason)) continue;
    const text = speechText(message.content.filter(block => block.type === 'text').map(block => block.text).join('\n'));
    if (text) return { id, text };
  }
}

function prose(token) {
  switch (token.type) {
    case 'list': return token.items.map(prose).join('\n');
    case 'list_item':
    case 'blockquote': return token.tokens.map(prose).join('\n');
    case 'table': return [token.header, ...token.rows]
      .map(row => row.map(prose).filter(Boolean).join('，')).join('\n');
    case 'br': return '\n';
    case 'image': return '';
    case 'escape':
    case 'codespan': return token.text;
    case 'text': return token.tokens ? token.tokens.map(prose).join('') : token.text;
    default: return token.tokens?.map(prose).join('') ?? '';
  }
}

export function speechText(text) {
  return lexer(text).map(prose).join('\n').split('\n')
    .filter(line => !/^( {4}|\t)/.test(line))
    // Both backends read `_` and `/` aloud; space keeps snake_case and paths as words.
    .map(line => line.replace(/[_/]/g, ' ').replace(/\s+/g, ' ').trim()).filter(Boolean).join('\n');
}

/** Yield sentences lazily; bound exceptional long sentences without splitting surrogate pairs. */
export function* speechChunks(text) {
  let limit = 40; // Playback waits for the first synthesis; later chunks can overlap playback.
  for (const { segment } of new Intl.Segmenter(undefined, { granularity: 'sentence' }).segment(text)) {
    let remaining = segment.trim();
    while (remaining) {
      let end = Math.min(limit, remaining.length);
      if (end < remaining.length) {
        const clause = [...remaining.slice(0, end + 1).matchAll(/[，；;、]|,(?=\s)/g)].findLast(m => m.index < end);
        const space = remaining.lastIndexOf(' ', end);
        if (clause) end = clause.index + 1;
        else if (space > 0) end = space;
        if (/[\uD800-\uDBFF]/.test(remaining[end - 1])) end--;
      }
      yield remaining.slice(0, end).trim();
      limit = 100;
      remaining = remaining.slice(end).trimStart();
    }
  }
}
