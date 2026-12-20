export function escapeHtml(s) {
  return String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function inline(src) {
  const codes = [];
  let s = escapeHtml(src).replace(/`([^`\n]+)`/g, (_, code) => {
    codes.push(code);
    return '\u0000' + (codes.length - 1) + '\u0000';
  });
  s = s.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, (_, text, url) => `<a href="${url}" target="_blank" rel="noopener noreferrer">${text}</a>`);
  s = s.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
  s = s.replace(/__([^_]+)__/g, '<strong>$1</strong>');
  s = s.replace(/(^|[^*])\*([^*\n]+)\*/g, '$1<em>$2</em>');
  s = s.replace(/~~([^~]+)~~/g, '<del>$1</del>');
  s = s.replace(/\u0000(\d+)\u0000/g, (_, i) => `<code>${codes[+i]}</code>`);
  return s;
}

function codeHtml(lang, code) {
  const clean = code.replace(/\n$/, '');
  return `<div class="codeblock"><div class="codebar"><span>${escapeHtml(lang || 'code')}</span><button type="button" class="copybtn" data-copy>Копировать</button></div><pre><code>${escapeHtml(clean)}</code></pre></div>`;
}

const LIST_RE = /^\s*(?:[-*+]|\d+\.)\s+/;

export function renderMarkdown(source) {
  if (!source) return '';
  let text = String(source).replace(/\r\n?/g, '\n');
  const fences = [];
  text = text.replace(/```([^\n`]*)\n([\s\S]*?)(?:```|$)/g, (_, lang, code) => {
    fences.push(codeHtml(lang.trim().split(/\s+/)[0], code));
    return `\n\u0000FENCE${fences.length - 1}\u0000\n`;
  });

  const lines = text.split('\n');
  const out = [];
  let para = [];
  const flush = () => {
    if (para.length) {
      out.push(`<p>${para.map(inline).join('<br>')}</p>`);
      para = [];
    }
  };

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const fence = line.match(/^\u0000FENCE(\d+)\u0000$/);
    if (fence) {
      flush();
      out.push(fences[+fence[1]]);
      continue;
    }
    if (!line.trim()) { flush(); continue; }

    const heading = line.match(/^(#{1,6})\s+(.*)$/);
    if (heading) {
      flush();
      const lv = Math.min(heading[1].length + 1, 6);
      out.push(`<h${lv}>${inline(heading[2].replace(/\s+#+\s*$/, ''))}</h${lv}>`);
      continue;
    }
    if (/^([-*_])(?:\s*\1){2,}\s*$/.test(line)) {
      flush();
      out.push('<hr>');
      continue;
    }
    if (/^>\s?/.test(line)) {
      flush();
      const quote = [];
      while (i < lines.length && /^>\s?/.test(lines[i])) quote.push(inline(lines[i++].replace(/^>\s?/, '')));
      i--;
      out.push(`<blockquote>${quote.join('<br>')}</blockquote>`);
      continue;
    }
    // Таблица: строка с | и следующая строка-разделитель
    if (line.includes('|') && i + 1 < lines.length && /^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?\s*$/.test(lines[i + 1])) {
      flush();
      const split = (row) => row.trim().replace(/^\|/, '').replace(/\|$/, '').split('|').map((c) => c.trim());
      const head = split(line);
      i++;
      const aligns = split(lines[i]).map((c) => (c.startsWith(':') && c.endsWith(':') ? 'center' : c.endsWith(':') ? 'right' : ''));
      i++;
      const rows = [];
      while (i < lines.length && lines[i].trim() && lines[i].includes('|')) rows.push(split(lines[i++]));
      i--;
      const th = head.map((c, k) => `<th${aligns[k] ? ` style="text-align:${aligns[k]}"` : ''}>${inline(c)}</th>`).join('');
      const tb = rows.map((r) => `<tr>${head.map((_, k) => `<td>${inline(r[k] || '')}</td>`).join('')}</tr>`).join('');
      out.push(`<div class="tablewrap"><table><thead><tr>${th}</tr></thead><tbody>${tb}</tbody></table></div>`);
      continue;
    }
    if (LIST_RE.test(line)) {
      flush();
      const ordered = /^\s*\d+\./.test(line);
      const items = [];
      while (i < lines.length && LIST_RE.test(lines[i])) {
        items.push(inline(lines[i].replace(LIST_RE, '').replace(/^\[( |x|X)\]\s+/, (_, c) => (c.toLowerCase() === 'x' ? '☑ ' : '☐ '))));
        i++;
      }
      i--;
      const tag = ordered ? 'ol' : 'ul';
      out.push(`<${tag}>${items.map((x) => `<li>${x}</li>`).join('')}</${tag}>`);
      continue;
    }
    para.push(line);
  }
  flush();
  return out.join('');
}
