const CONN_KEY = 'ocm.conn';

export class ApiError extends Error {
  constructor(message, status = 0, tag = '') {
    super(message);
    this.name = 'ApiError';
    this.status = status;
    this.tag = tag;
  }
}

let conn = null;

export function loadConn() {
  try {
    const c = JSON.parse(localStorage.getItem(CONN_KEY) || 'null');
    return c && c.url && c.password ? c : null;
  } catch {
    return null;
  }
}

export function saveConn(c) {
  localStorage.setItem(CONN_KEY, JSON.stringify({ url: c.url, password: c.password }));
}

export function clearConn() {
  localStorage.removeItem(CONN_KEY);
}

export function setConn(c) {
  conn = c ? { url: c.url.replace(/\/+$/, ''), password: c.password } : null;
  return conn;
}

export function getConn() {
  return conn;
}

export function withScheme(raw) {
  let s = String(raw || '').trim();
  if (!/^[a-z][a-z0-9+.-]*:\/\//i.test(s)) {
    const local = /^(localhost|127\.|192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.|\[::1\]|0\.0\.0\.0)/i.test(s) || /^[\w.-]+:\d+(\/|$)/.test(s);
    s = (local ? 'http://' : 'https://') + s;
  }
  return s;
}

export function normalizeServerUrl(raw) {
  let u;
  try {
    u = new URL(withScheme(raw));
  } catch {
    throw new ApiError('Некорректный адрес сервера');
  }
  if (!/^https?:$/.test(u.protocol)) throw new ApiError('Нужен адрес http:// или https://');
  return (u.origin + u.pathname).replace(/\/+$/, '');
}

function basicAuth() {
  const bytes = new TextEncoder().encode('opencode:' + (conn?.password || ''));
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return 'Basic ' + btoa(bin);
}

export async function api(path, opts = {}) {
  if (!conn) throw new ApiError('Нет подключения к серверу', 401, 'UnauthorizedError');
  const { method = 'GET', body, signal, headers = {}, timeout = 60000 } = opts;
  const h = { Authorization: basicAuth(), Accept: 'application/json', ...headers };
  let payload;
  if (body !== undefined) {
    h['Content-Type'] = 'application/json';
    payload = JSON.stringify(body);
  }
  const ctrl = new AbortController();
  let timedOut = false;
  const timer = setTimeout(() => { timedOut = true; ctrl.abort(); }, timeout);
  const onAbort = () => ctrl.abort();
  if (signal) signal.addEventListener('abort', onAbort, { once: true });
  let res;
  let text;
  try {
    res = await fetch(conn.url + path, { method, headers: h, body: payload, signal: ctrl.signal });
    text = await res.text();
  } catch (e) {
    if (timedOut) throw new ApiError('Сервер не отвечает. Если облачный сервер спит, подождите полминуты и попробуйте снова.', 0, 'TimeoutError');
    if (e?.name === 'AbortError') throw e;
    throw new ApiError('Сервер недоступен. Проверьте соединение.', 0, 'NetworkError');
  } finally {
    clearTimeout(timer);
    if (signal) signal.removeEventListener('abort', onAbort);
  }
  let data = null;
  if (text) {
    try { data = JSON.parse(text); } catch { data = null; }
  }
  if (!res.ok) {
    const tag = data?._tag || '';
    const msg = data?.message || data?.error?.message || (typeof data?.error === 'string' ? data.error : '') || `Ошибка сервера (${res.status})`;
    throw new ApiError(msg, res.status, tag);
  }
  return data !== null ? data : text;
}

export async function redeemPair(raw) {
  const s = withScheme(raw);
  let u;
  try { u = new URL(s); } catch { throw new ApiError('Это не ссылка сопряжения'); }
  const m = u.pathname.match(/\/auth\/connect\/([^/]+)\/?$/);
  if (!m) throw new ApiError('В ссылке нет кода сопряжения. Нужна ссылка вида …/auth/connect/КОД');
  let res;
  try {
    res = await fetch(u.origin + '/auth/connect/' + encodeURIComponent(m[1]), { headers: { Accept: 'application/json' } });
  } catch {
    throw new ApiError('Сервер недоступен. Проверьте интернет и адрес.');
  }
  const text = await res.text();
  let data = null;
  try { data = JSON.parse(text); } catch {}
  if (!res.ok || !data?.token) {
    throw new ApiError(data?.message || 'Ссылка сопряжения истекла или уже использована. Получите новую командой opencode pair.', res.status, data?._tag);
  }
  return { url: u.origin, password: data.token };
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Поток событий OpenCode (SSE) поверх fetch: нужен заголовок Authorization.
export async function eventLoop({ onEvent, onUp, onDown, signal }) {
  let backoff = 1000;
  let up = false;
  while (!signal.aborted) {
    let res;
    try {
      res = await fetch(conn.url + '/api/event', {
        headers: { Authorization: basicAuth(), Accept: 'text/event-stream' },
        signal,
      });
      if (!res.ok || !res.body) throw new Error('HTTP ' + res.status);
    } catch {
      if (signal.aborted) break;
      if (up) { up = false; onDown?.(); }
      await sleep(backoff);
      backoff = Math.min(backoff * 2, 8000);
      continue;
    }
    backoff = 1000;
    const reader = res.body.getReader();
    const dec = new TextDecoder();
    let buf = '';
    try {
      while (!signal.aborted) {
        const { value, done } = await reader.read();
        if (done) break;
        buf += dec.decode(value, { stream: true });
        let idx;
        while ((idx = buf.indexOf('\n\n')) >= 0) {
          const block = buf.slice(0, idx);
          buf = buf.slice(idx + 2);
          let data = '';
          for (const line of block.split('\n')) {
            if (line.startsWith('data:')) data += line.slice(5).trimStart();
          }
          if (!data) continue;
          let ev;
          try { ev = JSON.parse(data); } catch { continue; }
          if (ev.type === 'server.connected') {
            if (!up) { up = true; onUp?.(); }
          }
          onEvent(ev);
        }
      }
    } catch {
      if (signal.aborted) break;
    }
    if (signal.aborted) break;
    if (up) { up = false; onDown?.(); }
    await sleep(600);
  }
}
