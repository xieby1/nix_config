function cleanCheck(details) {
  const items = Array.isArray(details.items) ? details.items.filter((i) => i && i.wrong && i.right) : []
  const rephrase = typeof details.rephrase === 'string' && details.rephrase.trim() ? details.rephrase : ''
  return items.length || rephrase ? { items, rephrase } : undefined
}

function cleanTutor(details) {
  const t = details.tutor
  if (!t || typeof t !== 'object') return undefined
  const sentence = typeof t.sentence === 'string' ? t.sentence : ''
  const words = (Array.isArray(t.words) ? t.words : []).filter((w) => w && w.word)
  const grammar = (Array.isArray(t.grammar) ? t.grammar : []).filter((g) => g && g.structure)
  return sentence || words.length || grammar.length ? { sentence, words, grammar } : undefined
}

const STYLES = `
  :host { display: block; }
  .card {
    margin-block: 4px 8px;
    border-radius: 10px;
    overflow: hidden;
    background: var(--pi-surface);
    font-family: var(--pi-font, system-ui, sans-serif);
    color: var(--pi-text);
    box-shadow: 0 1px 3px var(--pi-shadow, transparent);
  }
  .card.check { --card-accent: var(--pi-accent); }
  .card.tutor { --card-accent: var(--pi-purple, var(--pi-accent)); }
  .card {
    border: 1px solid color-mix(in srgb, var(--card-accent) 42%, var(--pi-border));
  }
  header {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    padding: 8px 14px;
    font-size: 13px;
    font-weight: 700;
    letter-spacing: 0.01em;
    color: var(--card-accent);
    background: color-mix(in srgb, var(--card-accent) 13%, var(--pi-surface));
    border-inline-start: 4px solid var(--card-accent);
    border-block-end: 1px solid color-mix(in srgb, var(--card-accent) 22%, var(--pi-border));
  }
  .meta {
    font-size: 11px;
    font-weight: 500;
    opacity: 0.8;
  }
  .body { padding: 12px 14px; }
  ul.fixes { list-style: none; margin: 0; padding: 0; }
  .fix { padding-block: 8px; border-block-end: 1px solid var(--pi-border-muted); }
  .fix:first-child { padding-block-start: 2px; }
  .pair { display: flex; flex-wrap: wrap; align-items: baseline; gap: 8px; font-size: 14px; line-height: 1.45; }
  .wrong {
    color: var(--pi-danger);
    background: color-mix(in srgb, var(--pi-danger) 11%, transparent);
    border-radius: 5px;
    padding: 1px 7px;
  }
  .arrow { color: var(--pi-muted); font-weight: 600; }
  .right {
    color: var(--pi-success);
    background: color-mix(in srgb, var(--pi-success) 12%, transparent);
    border-radius: 5px;
    padding: 1px 7px;
    font-weight: 600;
  }
  .reason { margin-block-start: 4px; font-size: 12.5px; line-height: 1.5; color: var(--pi-muted); }
  .rephrase {
    margin-block-start: 10px;
    padding: 9px 12px;
    border-radius: 8px;
    background: var(--pi-success-surface, color-mix(in srgb, var(--pi-success) 11%, var(--pi-surface)));
    border: 1px solid var(--pi-success-border, transparent);
    line-height: 1.5;
    font-size: 14px;
  }
  .label { font-size: 11px; font-weight: 600; color: var(--pi-muted); margin-block-end: 4px; letter-spacing: 0.03em; }
  .sentence {
    padding: 10px 12px;
    border-radius: 8px;
    background: var(--pi-surface-hover);
    border-inline-start: 3px solid var(--pi-success);
    font-size: 15px;
    font-weight: 600;
    line-height: 1.5;
    overflow-wrap: anywhere;
  }
  h3 { margin: 12px 0 6px; font-size: 11px; font-weight: 700; letter-spacing: 0.06em; color: var(--pi-muted); text-transform: uppercase; }
  ul.items { list-style: none; margin: 0; padding: 0; }
  .item { display: grid; grid-template-columns: minmax(90px, max-content) 1fr; gap: 10px; padding-block: 5px; font-size: 13.5px; line-height: 1.5; align-items: baseline; }
  .term { font-weight: 600; color: var(--pi-purple, var(--pi-accent)); overflow-wrap: anywhere; }
  .note { color: var(--pi-text); overflow-wrap: anywhere; }
  .header-side { display: inline-flex; align-items: center; gap: 10px; }
  .speak {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 26px;
    height: 26px;
    padding: 0;
    border-radius: 6px;
    border: 1px solid color-mix(in srgb, var(--card-accent) 35%, transparent);
    background: transparent;
    color: var(--card-accent);
    cursor: pointer;
  }
  .speak:hover { background: color-mix(in srgb, var(--card-accent) 15%, transparent); }
  .speak svg { width: 15px; height: 15px; }
  @media (max-width: 480px) { .item { grid-template-columns: 1fr; gap: 2px; } }
`

const SPEAKER_PATH = 'M3 9v6h4l5 4V5L7 9H3Zm13.5 3a4.5 4.5 0 0 0-2.1-3.8v7.6a4.5 4.5 0 0 0 2.1-3.8Zm0-8.5v2.1a8 8 0 0 1 0 12.8v2.1a10 10 0 0 0 0-17Z'

function speakButton(html, id, text) {
  if (!text) return null
  const speak = (event) => {
    event.stopPropagation()
    window.dispatchEvent(new CustomEvent('pi-read-aloud:speak', { detail: { id, text } }))
  }
  return html`<button type="button" class="speak" title="朗读英文目标句" aria-label="朗读英文目标句" @click=${speak}>
    <svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d=${SPEAKER_PATH}></path></svg>
  </button>`
}

function renderCheck(html, data, entryId) {
  return html`
    <style>${STYLES}</style>
    <section class="card check" aria-label="Writing check">
      <header><span>✏ Writing check</span><div class="header-side"><span class="meta">写作批改${data.items.length ? ` · ${data.items.length} 处` : ''}</span>${speakButton(html, entryId ?? data.rephrase, data.rephrase)}</div></header>
      <div class="body">
        ${data.items.length ? html`<ul class="fixes">${data.items.map((item) => html`
          <li class="fix">
            <div class="pair"><span class="wrong">${item.wrong}</span><span class="arrow">→</span><span class="right">${item.right}</span></div>
            ${item.reason ? html`<div class="reason">${item.reason}</div>` : null}
          </li>`)}</ul>` : null}
        ${data.rephrase ? html`<div class="rephrase"><div class="label">◇ 更自然的表达</div>${data.rephrase}</div>` : null}
      </div>
    </section>`
}

function renderTutor(html, data, entryId) {
  return html`
    <style>${STYLES}</style>
    <section class="card tutor" aria-label="Writing tutor">
      <header><span>🎓 Writing tutor</span><div class="header-side"><span class="meta">母语提示 · 地道表达</span>${speakButton(html, entryId ?? data.sentence, data.sentence)}</div></header>
      <div class="body">
        ${data.sentence ? html`<div class="sentence">◇ ${data.sentence}</div>` : null}
        ${data.words.length ? html`
          <h3>词汇 Words</h3>
          <ul class="items">${data.words.map((w) => html`<li class="item"><span class="term">${w.word}</span><span class="note">${w.note}</span></li>`)}</ul>` : null}
        ${data.grammar.length ? html`
          <h3>语法 Grammar</h3>
          <ul class="items">${data.grammar.map((g) => html`<li class="item"><span class="term">${g.structure}</span><span class="note">${g.note}</span></li>`)}</ul>` : null}
      </div>
    </section>`
}

export default {
  apiVersion: 5,
  name: 'Language tutor cards',
  activate(context) {
    const html = context.html
    return {
      contributions: {
        transcriptRenderers: [
          {
            id: 'review-card',
            target: 'custom-message',
            customType: 'lang-review',
            render({ entry }) {
              const details = entry?.details
              if (!details || typeof details !== 'object') return undefined
              if (details.mode === 'check') {
                const data = cleanCheck(details)
                return data ? renderCheck(html, data, entry.entryId) : undefined
              }
              if (details.mode === 'tutor') {
                const data = cleanTutor(details)
                return data ? renderTutor(html, data, entry.entryId) : undefined
              }
              return undefined
            },
          },
        ],
      },
    }
  },
}
