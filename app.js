import * as api from './api.js';
import { renderMarkdown, escapeHtml as esc } from './md.js';

/* ---------- Иконки и мелкие помощники ---------- */
const ICONS = {
  menu: '<path d="M4 7h16M4 12h16M4 17h16"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  up: '<path d="M12 19V5M5 12l7-7 7 7"/>',
  stop: '<rect x="7" y="7" width="10" height="10" rx="2.5" fill="currentColor" stroke="none"/>',
  clip: '<path d="M20.5 11.5l-8.9 8.9a5 5 0 0 1-7.1-7.1l9.2-9.2a3.3 3.3 0 0 1 4.7 4.7l-9.2 9.2a1.7 1.7 0 0 1-2.4-2.4l8.5-8.5"/>',
  x: '<path d="M18 6L6 18M6 6l12 12"/>',
  folder: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
  trash: '<path d="M3 6h18M8 6V4h8v2M6 6l1 14h10l1-14M10 11v5M14 11v5"/>',
  refresh: '<path d="M20 11a8 8 0 0 0-14.9-4M4 5v4h4M4 13a8 8 0 0 0 14.9 4M20 19v-4h-4"/>',
  chev: '<path d="M9 6l6 6-6 6"/>',
  chevDown: '<path d="M6 9l6 6 6-6"/>',
  down: '<path d="M12 5v14M5 12l7 7 7-7"/>',
  check: '<path d="M20 6L9 17l-5-5"/>',
  alert: '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M4.2 4.2l2.1 2.1M17.7 17.7l2.1 2.1M2 12h3M19 12h3M4.2 19.8l2.1-2.1M17.7 6.3l2.1-2.1"/>',
  term: '<path d="M5 7l5 5-5 5M13 17h6"/>',
  diff: '<path d="M8 6l-5 6 5 6M16 6l5 6-5 6"/>',
  external: '<path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5"/>',
  file: '<path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z"/><path d="M14 3v5h5"/>',
};

function ic(name, size = 20, sw = 2) {
  return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${sw}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[name] || ''}</svg>`;
}

const q = (sel, root = document) => root.querySelector(sel);
const qa = (sel, root = document) => [...root.querySelectorAll(sel)];
const basename = (p) => String(p || '').replace(/[\\/]+$/, '').split(/[\\/]/).pop() || String(p || '');
const normPathFn = (p) => String(p || '').replace(/\\/g, '/').replace(/\/+$/, '');
const joinPathFn = (dir, name) => (/[\\/]$/.test(dir) ? dir + name : dir + ((dir.includes('\\') && !dir.includes('/')) ? '\\' : '/') + name);
const parentDirFn = (p) => {
  let s = String(p || '');
  while (s.length > 1 && /[\\/]$/.test(s)) s = s.slice(0, -1);
  const i = Math.max(s.lastIndexOf('/'), s.lastIndexOf('\\'));
  if (i < 0) return p;
  const par = s.slice(0, i);
  if (!par) return '/';
  if (par.length === 2 && par.endsWith(':')) return par + '\\';
  return par;
};
const COARSE = typeof matchMedia === 'function' && matchMedia('(pointer: coarse)').matches;

function fmtTime(ms) {
  if (!ms) return '';
  const diff = Date.now() - ms;
  if (diff < 60e3) return 'сейчас';
  if (diff < 3600e3) return `${Math.floor(diff / 60e3)} мин`;
  if (diff < 86400e3) return `${Math.floor(diff / 3600e3)} ч`;
  if (diff < 7 * 86400e3) return `${Math.floor(diff / 86400e3)} дн`;
  try { return new Date(ms).toLocaleDateString('ru-RU', { day: 'numeric', month: 'short' }); } catch { return ''; }
}

function toast(msg, ms = 2600) {
  const t = q('#toast');
  t.textContent = msg;
  t.classList.remove('hidden');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.add('hidden'), ms);
}

/* ---------- Состояние ---------- */
const S = {
  info: null,
  projects: [],
  project: null,
  defaultDir: null,
  sessions: [],
  sessionId: null,
  session: null,
  messages: [],
  busy: false,
  active: {},
  streaming: {},
  online: false,
  sse: 'connecting',
  models: [],
  agents: [],
  integrations: [],
  defaultModel: null,
  lastModel: (() => { try { return JSON.parse(localStorage.getItem('ocm.lastModel') || 'null'); } catch { return null; } })(),
  agent: null,
  model: null,
  attachments: [],
  pendingPerms: [],
  forms: [],
  oauth: null,
  loading: true,
  sending: false,
  stick: true,
  sheetKind: null,
  openReasoning: new Set(),
  needFullRender: false,
  renderQueued: false,
  streamMsgId: null,
  refetchTimer: null,
  sessionsTimer: null,
  bootError: null,
  pendingJump: false,
};

let sseAbort = null;
let toastTimer = null;

function saveUi() {
  try {
    localStorage.setItem('ocm.ui', JSON.stringify({ projectId: S.project?.id || null, projectPath: S.project?.canonical || null, sessionId: S.sessionId || null }));
  } catch {}
}
function loadUi() {
  try { return JSON.parse(localStorage.getItem('ocm.ui') || '{}') || {}; } catch { return {}; }
}
const locQuery = (dir) => 'location[directory]=' + encodeURIComponent(dir || '');

/* ---------- Запуск ---------- */
async function init() {
  bindUI();
  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('./sw.js').catch(() => {});
  }
  const conn = api.loadConn();
  if (conn) {
    api.setConn(conn);
    await enterApp();
  } else {
    showConnect();
  }
}

function hideConnect() { q('#connect').classList.add('hidden'); }
function showConnect(errMsg, prefill) {
  abortEvents();
  q('#shell').classList.add('hidden');
  closeDrawer();
  closeSheet();
  q('#connect').classList.remove('hidden');
  if (prefill !== undefined) { q('#link').value = prefill || ''; syncLinkMode(); }
  if (errMsg) showConnectError(errMsg); else hideConnectError();
  setConnectBusy(false);
}
function showConnectError(msg) { const e = q('#connect-error'); e.textContent = msg; e.classList.remove('hidden'); }
function hideConnectError() { q('#connect-error').classList.add('hidden'); }
function setConnectBusy(busy) {
  const b = q('#connect-btn');
  b.disabled = busy;
  b.textContent = busy ? 'Подключаемся…' : 'Подключиться';
}
function syncLinkMode() {
  const v = q('#link').value.trim();
  const isPair = /\/auth\/connect\/[^/?#]+/.test(v);
  q('#manual-pass').classList.toggle('hidden', !v || isPair);
}

async function onConnectSubmit(e) {
  e.preventDefault();
  hideConnectError();
  const raw = q('#link').value.trim();
  if (!raw) { showConnectError('Вставьте ссылку сопряжения или адрес сервера'); return; }
  const isPair = /\/auth\/connect\/[^/?#]+/.test(raw);
  setConnectBusy(true);
  let conn;
  try {
    if (isPair) {
      conn = await api.redeemPair(raw);
    } else {
      const pass = q('#password').value;
      if (!pass) { showConnectError('Введите пароль сервера'); q('#manual-pass').classList.remove('hidden'); q('#password').focus(); return; }
      conn = { url: api.normalizeServerUrl(raw), password: pass };
    }
    api.setConn(conn);
    const info = await api.api('/api/info', { timeout: 120000 });
    api.saveConn(conn);
    q('#connect-error').classList.add('hidden');
    setConnectBusy(false);
    q('#password').value = '';
    S.info = info;
    await enterApp(true);
  } catch (err) {
    api.setConn(null);
    setConnectBusy(false);
    const msg = err?.status === 401 ? 'Неверный пароль или ссылка сопряжения устарела' : (err?.message || 'Не удалось подключиться');
    showConnectError(msg);
  }
}

function abortEvents() {
  if (sseAbort) { sseAbort.abort(); sseAbort = null; }
  clearInterval(healthTimer);
}

function connectEvents() {
  abortEvents();
  sseAbort = new AbortController();
  const signal = sseAbort.signal;
  api.eventLoop({
    signal,
    onUp: () => {
      if (signal.aborted) return;
      S.online = true;
      renderStatus();
      resync();
    },
    onDown: () => {
      if (signal.aborted) return;
      S.online = false;
      renderStatus();
    },
    onEvent: (ev) => { if (!signal.aborted) handleEvent(ev); },
  }).catch(() => {});
}

async function enterApp(force) {
  hideConnect();
  q('#shell').classList.remove('hidden');
  S.online = false;
  S.bootError = null;
  S.sessions = [];
  S.sessionId = null;
  S.session = null;
  S.messages = [];
  S.streaming = {};
  S.pendingPerms = [];
  S.forms = [];
  S.attachments = [];
  S.loading = true;
  S.busy = false;
  renderAll();
  if (force) {
    // подключение только что проверено; поток событий запускаем после загрузки данных
  }
  connectEvents();
  startHealthPolling();
  await bootstrap();
}

// Страховка от «залипшего» баннера «нет соединения»: раз в 8 секунд проверяем /api/info,
// даже если SSE-поток по каким-то причинам не доставил server.connected.
let healthTimer = null;
function startHealthPolling() {
  clearInterval(healthTimer);
  healthTimer = setInterval(async () => {
    if (!api.getConn() || document.hidden) return;
    try {
      await api.api('/api/info', { timeout: 8000 });
      if (!S.online) {
        S.online = true;
        renderStatus();
        resync();
      }
    } catch {}
  }, 8000);
}

async function bootstrap() {
  try {
    if (!S.info) S.info = await api.api('/api/info', { timeout: 120000 });
    await loadProjects();
    const ui = loadUi();
    let defaultDir = null;
    try { const loc = await api.api('/api/location'); defaultDir = loc?.directory || null; } catch {}
    S.defaultDir = defaultDir;
    const savedByPath = ui.projectPath ? S.projects.find((p) => normPathFn(p.canonical) === normPathFn(ui.projectPath)) : null;
    const savedProject = savedByPath || (ui.projectId ? S.projects.find((p) => p.id === ui.projectId) : null);
    const defaultProject = defaultDir ? S.projects.find((p) => normPathFn(p.canonical) === normPathFn(defaultDir)) : null;
    S.project = savedProject || defaultProject || S.projects[0];
    saveUi();
    await Promise.all([loadLocationData(), loadSessions()]);
    try { const a = await api.api('/api/session/active'); S.active = a.data || {}; } catch {}
    S.loading = false;
    let opened = false;
    if (ui.sessionId && (ui.projectId === S.project?.id || normPathFn(ui.projectPath) === normPathFn(S.project?.canonical))) opened = await openSession(ui.sessionId);
    if (!opened) newChat(false);
    renderAll();
  } catch (e) {
    S.loading = false;
    if (e?.status === 401) return sessionExpired(e.message);
    const c = api.getConn();
    api.setConn(null);
    abortEvents();
    showConnect(e?.message || 'Не удалось загрузить данные сервера', c?.url || '');
  }
}

function sessionExpired(msg) {
  const c = api.getConn();
  api.clearConn();
  api.setConn(null);
  showConnect(msg || 'Сессия истекла. Подключитесь заново: получите новую ссылку opencode pair или введите пароль.', c?.url || '');
}

async function loadProjects() {
  let arr = await api.api('/api/project');
  if (!Array.isArray(arr)) arr = [];
  // Служебная папка конфигурации OpenCode (~/.config/opencode) не должна выглядеть как проект.
  arr = arr.filter((p) => !/(^|[\\/])\.config[\\/]opencode$/i.test(String(p.canonical || '')));
  if (!arr.length) {
    const loc = await api.api('/api/location');
    arr = [{ id: loc.project?.id || 'default', canonical: loc.directory, name: basename(loc.directory), time: {} }];
  }
  arr.sort((a, b) => (b.time?.active || 0) - (a.time?.active || 0));
  S.projects = arr.map((p) => ({ ...p, name: p.name || basename(p.canonical) }));
}

async function loadLocationData() {
  if (!S.project) return;
  const lq = '?' + locQuery(S.project.canonical);
  const applyDefault = (def) => {
    if (def?.value?.data) {
      const d = def.value.data;
      S.defaultModel = { id: d.id, providerID: d.providerID, ...(d.experimental?.defaultVariant ? { variant: d.experimental.defaultVariant } : {}) };
    }
  };
  const [ag, mo, def] = await Promise.allSettled([
    api.api('/api/agent' + lq),
    api.api('/api/model' + lq),
    api.api('/api/model/default' + lq),
  ]);
  if (ag.status === 'fulfilled') S.agents = (ag.value.data || []).filter((a) => !a.hidden && a.mode !== 'subagent');
  if (mo.status === 'fulfilled') S.models = mo.value.data || [];
  applyDefault(def);
  // На свежем облачном сервере бесплатные модели OpenCode появляются через несколько секунд после старта.
  for (let i = 0; i < 8 && !S.models.length; i++) {
    await new Promise((r) => setTimeout(r, 800));
    try {
      const [m2, d2] = await Promise.all([api.api('/api/model' + lq), api.api('/api/model/default' + lq)]);
      S.models = m2.data || [];
      applyDefault({ value: d2 });
      if (S.models.length) break;
    } catch { break; }
  }
}

async function loadSessions() {
  if (!S.project) return;
  try {
    const res = await api.api(`/api/session?directory=${encodeURIComponent(S.project.canonical)}&limit=50&order=desc&archived=false`);
    S.sessions = res.data || [];
  } catch (e) {
    if (e?.status === 401) return sessionExpired(e.message);
  }
  renderSessions();
}

function scheduleSessions() {
  clearTimeout(S.sessionsTimer);
  S.sessionsTimer = setTimeout(() => loadSessions(), 300);
}

/* ---------- Открытие сессии ---------- */
async function openSession(id) {
  if (!id) return false;
  if (S.sessionId === id && S.session && !S.loading) { closeDrawer(); return true; }
  S.sessionId = id;
  saveUi();
  closeDrawer();
  if (S.sheetKind === 'perm' || S.sheetKind === 'form' || S.sheetKind === 'diff' || S.sheetKind === 'model' || S.sheetKind === 'agent' || S.sheetKind === 'project') closeSheet();
  S.session = S.sessions.find((s) => s.id === id) || null;
  S.messages = [];
  S.streaming = {};
  S.pendingPerms = [];
  S.forms = [];
  S.attachments = [];
  S.loading = true;
  S.stick = true;
  S.error = null;
  S.needFullRender = false;
  renderAll();
  try {
    const [sess, msgs, perms, forms, active] = await Promise.all([
      api.api('/api/session/' + id),
      api.api(`/api/session/${id}/message?order=asc&limit=100`),
      api.api(`/api/session/${id}/permission`).catch(() => ({ data: [] })),
      api.api(`/api/session/${id}/form`).catch(() => ({ data: [] })),
      api.api('/api/session/active').catch(() => ({ data: {} })),
    ]);
    if (S.sessionId !== id) return true;
    S.session = sess.data;
    S.messages = msgs.data || [];
    S.pendingPerms = perms.data || [];
    S.forms = forms.data || [];
    const act = active.data || {};
    S.busy = !!act[id];
    if (Object.keys(act).length) S.active = act;
    S.agent = S.session.agent || null;
    S.model = S.session.model || S.defaultModel || null;
    S.loading = false;
    renderAll();
    scrollBottom(true);
    if (S.pendingPerms.length) showPermission(true);
    if (S.forms.length) showForm(true);
    return true;
  } catch (e) {
    if (S.sessionId !== id) return true;
    S.loading = false;
    if (e?.status === 401) { sessionExpired(e.message); return true; }
    if (e?.status === 404) { toast('Сессия не найдена'); return false; }
    S.error = e?.message || 'Не удалось загрузить сессию';
    renderAll();
    return false;
  }
}

function newChat(close = true) {
  S.sessionId = null;
  S.session = null;
  S.messages = [];
  S.streaming = {};
  S.pendingPerms = [];
  S.forms = [];
  S.attachments = [];
  S.busy = false;
  S.loading = false;
  S.error = null;
  S.stick = true;
  S.needFullRender = false;
  S.agent = null;
  S.model = S.lastModel && findModel(S.lastModel) ? S.lastModel : (S.defaultModel || null);
  saveUi();
  if (close) { closeDrawer(); closeSheet(); }
  renderAll();
}

async function activateProject(p) {
  S.project = p;
  S.sessionId = null;
  S.session = null;
  S.sessions = [];
  S.messages = [];
  S.streaming = {};
  S.pendingPerms = [];
  S.forms = [];
  S.attachments = [];
  S.loading = true;
  S.models = [];
  S.agents = [];
  S.defaultModel = null;
  saveUi();
  renderAll();
  await Promise.all([loadLocationData(), loadSessions()]);
  S.loading = false;
  newChat(false);
  renderAll();
}

async function selectProject(p) {
  if (!p) return;
  closeDrawer();
  closeSheet();
  if (S.project?.id === p.id) return;
  await activateProject(p);
}

async function selectDirectory(path) {
  const canonical = String(path || '').trim();
  if (!canonical) return;
  closeDrawer();
  closeSheet();
  let p = S.projects.find((x) => normPathFn(x.canonical) === normPathFn(canonical));
  if (!p) {
    p = { id: 'dir:' + canonical, canonical, name: basename(canonical), time: {} };
    S.projects.push(p);
  }
  if (S.project?.id === p.id) return;
  await activateProject(p);
}

async function listFolders(dir) {
  const res = await api.api('/api/fs/list?' + locQuery(dir));
  return (res.data || [])
    .filter((e) => e.type === 'directory')
    .map((e) => ({ ...e, name: basename(String(e.path || '').replace(/[\\/]+$/, '')) }))
    .filter((e) => e.name && e.name !== '.' && e.name !== '..')
    .sort((a, b) => a.name.localeCompare(b.name, 'ru', { sensitivity: 'base' }));
}

async function createFolder(parent, name) {
  const nm = String(name || '').trim();
  if (!nm) throw new Error('Введите имя папки');
  if (nm === '.' || nm === '..' || /[\\/]/.test(nm)) throw new Error('Недопустимое имя папки');
  const target = joinPathFn(parent, nm);
  const quoted = "'" + target.replace(/'/g, "'\\''") + "'";
  await api.api('/api/shell?' + locQuery(parent), { method: 'POST', body: { command: `mkdir -p -- ${quoted}` } });
  for (let i = 0; i < 6; i++) {
    await new Promise((r) => setTimeout(r, 300));
    try {
      const items = await listFolders(parent);
      if (items.some((x) => x.name === nm)) return target;
    } catch {}
  }
  throw new Error('Не удалось создать папку. Проверьте права доступа.');
}

async function deleteSession(id, ev) {
  if (ev) ev.stopPropagation();
  const s = S.sessions.find((x) => x.id === id);
  const title = s?.title || 'Новая сессия';
  if (!window.confirm(`Удалить сессию «${title}»? Это действие нельзя отменить.`)) return;
  try {
    await api.api('/api/session/' + id, { method: 'DELETE' });
    S.sessions = S.sessions.filter((x) => x.id !== id);
    if (S.sessionId === id) newChat();
    renderSessions();
    toast('Сессия удалена');
  } catch (e) {
    if (e?.status === 401) return sessionExpired(e.message);
    toast(e?.message || 'Не удалось удалить сессию');
  }
}

/* ---------- События сервера ---------- */
function getStream(msgID) {
  return S.streaming[msgID] || (S.streaming[msgID] = { blocks: [], created: Date.now(), model: null, agent: null });
}
function ensureBlock(st, type, ordinal) {
  let b = st.blocks.find((x) => x.type === type && (x.ordinal ?? 0) === (ordinal ?? 0));
  if (!b) { b = { type, ordinal: ordinal ?? 0, text: '' }; st.blocks.push(b); }
  return b;
}
function ensureAssistant(msgID, meta) {
  if (!msgID) return getStream('unknown');
  const st = getStream(msgID);
  if (meta?.model) st.model = meta.model;
  if (meta?.agent) st.agent = meta.agent;
  if (!S.messages.some((m) => m.id === msgID)) {
    S.messages.push({ id: msgID, type: 'assistant', content: [], time: { created: Date.now() }, model: st.model, agent: st.agent, _streaming: true });
    S.needFullRender = true;
  }
  return st;
}

function handleEvent(ev) {
  const type = ev.type;
  const d = ev.data || {};
  switch (type) {
    case 'server.connected':
      return;
    case 'permission.asked':
      return onPermissionAsked(d);
    case 'permission.replied':
      S.pendingPerms = S.pendingPerms.filter((p) => p.id !== d.requestID);
      renderAttention();
      if (S.sheetKind === 'perm') { if (S.pendingPerms.length) showPermission(true); else closeSheet(); }
      return;
    case 'form.created':
      return onFormCreated(d.form);
    case 'form.replied':
    case 'form.cancelled':
      S.forms = S.forms.filter((f) => f.id !== d.id);
      renderAttention();
      if (S.sheetKind === 'form') { if (S.forms.length) showForm(true); else closeSheet(); }
      return;
    case 'session.renamed': {
      const s = S.sessions.find((x) => x.id === d.sessionID);
      if (s) { s.title = d.title; renderSessions(); }
      if (S.session?.id === d.sessionID) { S.session.title = d.title; renderHeader(); }
      return;
    }
    case 'session.created':
    case 'session.deleted':
    case 'session.archived':
    case 'session.unarchived':
      scheduleSessions();
      if (type === 'session.deleted' && d.sessionID === S.sessionId) { toast('Сессия удалена'); newChat(); }
      return;
    case 'session.model.selected': {
      const s = S.sessions.find((x) => x.id === d.sessionID);
      if (s) s.model = d.model;
      if (S.session?.id === d.sessionID) S.session.model = d.model;
      if (S.sessionId === d.sessionID && d.model) { S.model = d.model; renderChips(); }
      return;
    }
    case 'session.agent.selected': {
      const s = S.sessions.find((x) => x.id === d.sessionID);
      if (s) s.agent = d.agent;
      if (S.session?.id === d.sessionID) S.session.agent = d.agent;
      if (S.sessionId === d.sessionID && d.agent) { S.agent = d.agent; renderChips(); }
      return;
    }
    case 'session.moved':
    case 'session.forked':
      scheduleSessions();
      return;
    default:
      break;
  }

  const sid = d.sessionID;
  if (!sid) return;

  if (type === 'session.execution.started') {
    S.active[sid] = true;
    if (sid === S.sessionId) {
      S.busy = true;
      scheduleRefresh(120);
      renderStatus(); renderComposer();
    }
    renderSessions();
    return;
  }
  if (type === 'session.execution.succeeded' || type === 'session.execution.failed' || type === 'session.execution.interrupted') {
    S.active[sid] = false;
    renderSessions();
    if (sid !== S.sessionId) return;
    S.busy = false;
    if (type === 'session.execution.failed') toast('Ошибка: ' + (d.error?.message || d.error?.type || 'выполнение прервано'), 4200);
    renderStatus(); renderComposer();
    finalizeExecution();
    return;
  }
  if (sid !== S.sessionId) return;

  switch (type) {
    case 'session.step.started': {
      S.active[sid] = true; S.busy = true;
      ensureAssistant(d.assistantMessageID, { model: d.model, agent: d.agent });
      scheduleStreamRender(d.assistantMessageID);
      renderStatus(); renderComposer();
      break;
    }
    case 'session.reasoning.started': {
      const st = ensureAssistant(d.assistantMessageID, d);
      ensureBlock(st, 'reasoning', d.ordinal);
      scheduleStreamRender(d.assistantMessageID);
      break;
    }
    case 'session.reasoning.delta': {
      const st = ensureAssistant(d.assistantMessageID, d);
      ensureBlock(st, 'reasoning', d.ordinal).text += d.delta || '';
      scheduleStreamRender(d.assistantMessageID);
      break;
    }
    case 'session.reasoning.ended': {
      const st = ensureAssistant(d.assistantMessageID, d);
      const b = ensureBlock(st, 'reasoning', d.ordinal);
      if (typeof d.text === 'string') b.text = d.text;
      b.done = true;
      scheduleStreamRender(d.assistantMessageID);
      break;
    }
    case 'session.text.started': {
      const st = ensureAssistant(d.assistantMessageID, d);
      ensureBlock(st, 'text', d.ordinal);
      scheduleStreamRender(d.assistantMessageID);
      break;
    }
    case 'session.text.delta': {
      const st = ensureAssistant(d.assistantMessageID, d);
      ensureBlock(st, 'text', d.ordinal).text += d.delta || '';
      scheduleStreamRender(d.assistantMessageID);
      break;
    }
    case 'session.text.ended': {
      const st = ensureAssistant(d.assistantMessageID, d);
      const b = ensureBlock(st, 'text', d.ordinal);
      if (typeof d.text === 'string') b.text = d.text;
      b.done = true;
      scheduleStreamRender(d.assistantMessageID);
      break;
    }
    case 'session.tool.input.started':
    case 'session.tool.called':
    case 'session.tool.success':
    case 'session.tool.failed':
    case 'session.tool.progress':
    case 'session.tool.durable': {
      S.active[sid] = true; S.busy = true;
      if (d.assistantMessageID) {
        ensureAssistant(d.assistantMessageID, d);
        scheduleStreamRender(d.assistantMessageID);
      }
      scheduleRefresh(220);
      renderStatus(); renderComposer();
      break;
    }
    case 'session.step.ended':
    case 'session.step.failed':
    case 'session.step.streamed':
    case 'session.message.content.updated':
      scheduleRefresh(220);
      break;
    case 'session.inbox.enqueued':
    case 'session.inbox.delivered':
      scheduleRefresh(80);
      break;
    case 'session.idle': {
      if (S.busy) { S.busy = false; renderStatus(); renderComposer(); }
      finalizeExecution();
      break;
    }
    default:
      break;
  }
}

const cssEsc = (s) => (window.CSS?.escape ? CSS.escape(s) : String(s).replace(/["\\]/g, '\\$&'));

function scheduleStreamRender(msgID) {
  if (msgID) S.streamMsgId = msgID;
  if (S.renderQueued) return;
  S.renderQueued = true;
  requestAnimationFrame(() => {
    S.renderQueued = false;
    if (S.needFullRender) {
      S.needFullRender = false;
      renderMessages();
      return;
    }
    const id = S.streamMsgId;
    if (!id) return;
    const m = S.messages.find((x) => x.id === id);
    const node = q(`.msg[data-msg="${cssEsc(id)}"]`);
    if (!m || !node) { renderMessages(); return; }
    node.innerHTML = assistantInner(m);
    node.classList.add('streaming');
    if (S.stick) scrollBottom();
  });
}

function scheduleRefresh(delay = 250) {
  clearTimeout(S.refetchTimer);
  const id = S.sessionId;
  if (!id) return;
  S.refetchTimer = setTimeout(async () => {
    if (S.sessionId !== id) return;
    try {
      const res = await api.api(`/api/session/${id}/message?order=asc&limit=100`);
      if (S.sessionId !== id) return;
      S.messages = res.data || [];
      renderMessages();
      if (S.stick) scrollBottom();
    } catch {}
  }, delay);
}

function finalizeExecution() {
  clearTimeout(S.refetchTimer);
  const id = S.sessionId;
  if (!id) return;
  S.refetchTimer = setTimeout(async () => {
    if (S.sessionId !== id) return;
    try {
      const res = await api.api(`/api/session/${id}/message?order=asc&limit=100`);
      if (S.sessionId !== id) return;
      S.messages = res.data || [];
      S.streaming = {};
      S.needFullRender = false;
      renderMessages();
      if (S.stick) scrollBottom();
    } catch {}
    refreshSessionMeta(id);
    loadSessions();
  }, 180);
}

async function refreshSessionMeta(id) {
  try {
    const [sess, perms, forms] = await Promise.all([
      api.api('/api/session/' + id),
      api.api(`/api/session/${id}/permission`).catch(() => null),
      api.api(`/api/session/${id}/form`).catch(() => null),
    ]);
    if (S.sessionId !== id) return;
    const cur = S.sessions.find((x) => x.id === id);
    if (sess?.data) {
      S.session = sess.data;
      if (cur) { cur.title = sess.data.title; cur.model = sess.data.model; cur.agent = sess.data.agent; cur.time = sess.data.time; }
      if (sess.data.agent) S.agent = sess.data.agent;
      if (sess.data.model) S.model = sess.data.model;
      renderHeader(); renderChips(); renderSessions();
    }
    if (perms?.data) { S.pendingPerms = perms.data; renderAttention(); if (S.pendingPerms.length) showPermission(); }
    if (forms?.data) { S.forms = forms.data; renderAttention(); if (S.forms.length) showForm(); }
  } catch {}
}

async function resync() {
  scheduleSessions();
  const id = S.sessionId;
  if (!id) return;
  try {
    const [msgs, sess, active, perms, forms] = await Promise.all([
      api.api(`/api/session/${id}/message?order=asc&limit=100`),
      api.api('/api/session/' + id),
      api.api('/api/session/active').catch(() => null),
      api.api(`/api/session/${id}/permission`).catch(() => null),
      api.api(`/api/session/${id}/form`).catch(() => null),
    ]);
    if (S.sessionId !== id) return;
    S.messages = msgs.data || [];
    if (sess?.data) S.session = sess.data;
    if (active?.data) { S.active = active.data; S.busy = !!active.data[id]; S.streaming = S.busy ? S.streaming : {}; }
    if (perms?.data) S.pendingPerms = perms.data;
    if (forms?.data) S.forms = forms.data;
    renderHeader(); renderMessages(); renderStatus(); renderComposer(); renderAttention(); renderChips();
    if (S.stick) scrollBottom();
    if (S.pendingPerms.length) showPermission();
    if (S.forms.length) showForm();
  } catch {}
}

/* ---------- Отрисовка ---------- */
function findModel(ref) {
  if (!ref) return null;
  return S.models.find((m) => m.providerID === ref.providerID && (m.id === ref.id || m.modelID === ref.id)) || null;
}
function modelName(ref) {
  if (!ref) return 'Модель';
  const m = findModel(ref);
  const base = m?.name || ref.id || 'Модель';
  const variant = ref.variant && ref.variant !== 'default' ? ref.variant : '';
  return variant ? `${base} · ${variant}` : base;
}
function agentName(id) {
  const a = S.agents.find((x) => x.id === id);
  return a?.name || id || '';
}

function renderAll() {
  renderHeader(); renderStatus(); renderProject(); renderSessions();
  renderMessages(); renderChips(); renderComposer(); renderAttachments(); renderAttention();
}
function renderHeader() {
  const title = S.sessionId ? (S.session?.title || 'Новая сессия') : 'Новый чат';
  q('#chat-title').textContent = title;
}
function renderStatus() {
  const sub = q('#chat-sub');
  let txt; let cls = '';
  if (!S.online) { txt = 'нет соединения'; cls = 'offline'; }
  else if (S.busy) { txt = 'работает…'; cls = 'busy'; }
  else txt = S.project?.name || 'онлайн';
  if (S.busy) sub.innerHTML = `<span class="pulse"></span>${esc(txt)}`;
  else sub.textContent = txt;
  sub.className = 'chat-sub' + (cls ? ' ' + cls : '');
  const banner = q('#banner');
  if (!S.online) { banner.textContent = 'Соединение с сервером потеряно. Переподключаемся…'; banner.classList.remove('hidden'); }
  else banner.classList.add('hidden');
  q('#srv-dot').className = 'dot ' + (S.online ? 'online' : 'offline');
  const st = q('#srv-state');
  st.textContent = S.online ? (S.info?.version ? `OpenCode ${S.info.version}` : 'онлайн') : 'нет связи';
  st.className = 'srv-state ' + (S.online ? 'online' : 'offline');
  q('#srv-url').textContent = api.getConn()?.url || '';
}
function renderProject() {
  q('#project-name').textContent = S.project?.name || 'Проект';
  q('#project-path').textContent = S.project?.canonical || '';
}
function renderSessions() {
  const box = q('#sessions');
  if (!S.sessions.length) {
    box.innerHTML = `<div class="sessions-empty">Сессий пока нет.<br>Начните новый чат.</div>`;
    return;
  }
  box.innerHTML = S.sessions.map((s) => {
    const active = S.sessionId === s.id;
    const busy = active ? S.busy : !!S.active[s.id];
    const title = s.title || 'Новая сессия';
    const meta = `${busy ? '<span class="busydot"></span>' : ''}<span>${esc(fmtTime(s.time?.updated || s.time?.created))}</span>`;
    return `<div class="sess${active ? ' active' : ''}" data-sess="${esc(s.id)}" role="button" tabindex="0">
      <div class="sess-main"><div class="sess-title">${esc(title)}</div><div class="sess-meta">${meta}</div></div>
      <button type="button" class="sess-del" data-del="${esc(s.id)}" aria-label="Удалить сессию">${ic('trash', 16, 1.9)}</button>
    </div>`;
  }).join('');
}
function renderChips() {
  q('#btn-agent').textContent = (S.agent ? agentName(S.agent) : (S.agents[0]?.name || 'Агент')) || 'Агент';
  q('#btn-model').textContent = S.models.length ? modelName(S.model || S.defaultModel) : 'Подключить модель';
  q('#btn-diff-top').classList.toggle('hidden', !S.sessionId);
}
function renderComposer() {
  const has = q('#input').value.trim().length > 0 || S.attachments.length > 0;
  q('#btn-send').disabled = !has || S.sending;
  q('#btn-stop').classList.toggle('hidden', !S.busy);
}
function renderAttachments() {
  const box = q('#attachments');
  box.classList.toggle('hidden', !S.attachments.length);
  box.innerHTML = S.attachments.map((a, i) => {
    const thumb = a.mime?.startsWith('image/') ? `<img src="${esc(a.uri)}" alt="">` : ic('file', 18, 1.9);
    return `<div class="att">${thumb}<span>${esc(a.name)}</span><button type="button" class="att-x" data-att-rm="${i}" aria-label="Убрать">${ic('x', 14, 2.2)}</button></div>`;
  }).join('');
}
function renderAttention() {
  const box = q('#attention');
  const parts = [];
  if (S.pendingPerms.length && S.sheetKind !== 'perm') {
    parts.push(`<button type="button" class="attn-btn" data-attn="perm">${ic('alert', 15, 2.2)} Запрос разрешения${S.pendingPerms.length > 1 ? ' (' + S.pendingPerms.length + ')' : ''}</button>`);
  }
  if (S.forms.length && S.sheetKind !== 'form') {
    parts.push(`<button type="button" class="attn-btn form" data-attn="form">Заполнить форму</button>`);
  }
  box.innerHTML = parts.join('');
  box.classList.toggle('hidden', !parts.length);
}

function displayContent(m) {
  const loaded = Array.isArray(m.content) ? m.content : [];
  const st = S.streaming[m.id];
  if (!st) return loaded;
  const res = [];
  const seen = {};
  const counts = {};
  for (const b of loaded) {
    if (b.type === 'text' || b.type === 'reasoning') {
      const idx = (counts[b.type] = (counts[b.type] ?? -1) + 1);
      const sb = st.blocks.find((x) => x.type === b.type && (x.ordinal ?? 0) === idx);
      if (sb) {
        res.push({ ...b, text: (sb.text || '').length >= (b.text || '').length ? sb.text : b.text, _streaming: !sb.done });
        seen[b.type + ':' + idx] = true;
      } else {
        res.push({ ...b, _streaming: false });
        seen[b.type + ':' + idx] = true;
      }
    } else {
      res.push(b);
    }
  }
  for (const sb of st.blocks) {
    const k = sb.type + ':' + (sb.ordinal ?? 0);
    if (!seen[k]) res.push({ type: sb.type, text: sb.text, _streaming: !sb.done, ordinal: sb.ordinal });
  }
  return res;
}

function toolInputPreview(input) {
  if (input === undefined || input === null) return '';
  if (typeof input === 'string') return input.replace(/\s+/g, ' ').slice(0, 140);
  for (const k of ['command', 'path', 'filePath', 'file_path', 'pattern', 'query', 'url', 'description', 'name', 'prompt', 'task', 'directory']) {
    if (typeof input[k] === 'string' && input[k].trim()) return input[k].replace(/\s+/g, ' ').slice(0, 140);
  }
  try { return JSON.stringify(input).slice(0, 120); } catch { return ''; }
}

function toolOutputText(content) {
  if (!Array.isArray(content)) return '';
  const parts = [];
  for (const c of content) {
    if (!c) continue;
    if (typeof c === 'string') parts.push(c);
    else if (c.type === 'text' && c.text) parts.push(c.text);
    else if (c.type === 'file') parts.push(`[файл] ${c.name || c.uri || ''}`);
  }
  let s = parts.join('\n');
  if (s.length > 12000) s = s.slice(0, 12000) + '\n… (сокращено)';
  return s;
}

function toolHtml(b) {
  const st = b.state || {};
  const status = st.status || 'running';
  const input = st.input;
  const desc = toolInputPreview(input);
  let stateIcon;
  if (status === 'completed') stateIcon = `<span class="tool-state ok">${ic('check', 16, 2.4)}</span>`;
  else if (status === 'error') stateIcon = `<span class="tool-state err">${ic('alert', 16, 2.2)}</span>`;
  else stateIcon = `<span class="tool-state"><span class="spinner"></span></span>`;
  let body = '';
  if (input !== undefined && input !== null && input !== '') {
    const pretty = typeof input === 'string' ? input : JSON.stringify(input, null, 2);
    body += `<div class="tool-sec"><h5>Вход</h5><pre>${esc(pretty)}</pre></div>`;
  }
  if (status === 'error') {
    const em = st.error?.message || st.error?.type || 'Ошибка инструмента';
    body += `<div class="tool-sec err"><h5>Ошибка</h5><pre>${esc(em)}</pre></div>`;
  }
  const out = toolOutputText(st.content);
  if (out) body += `<div class="tool-sec"><h5>Результат</h5><pre>${esc(out)}</pre></div>`;
  return `<details class="tool" data-status="${esc(status)}"><summary><span class="tool-ic">${ic('term', 16, 2)}</span><span class="tool-name">${esc(b.name || 'tool')}</span><span class="tool-desc">${esc(desc)}</span>${stateIcon}</summary>${body ? `<div class="tool-body">${body}</div>` : ''}</details>`;
}

function assistantInner(m) {
  const blocks = displayContent(m);
  const streaming = !!m._streaming || !!S.streaming[m.id];
  let html = '';
  for (const b of blocks) {
    if (b.type === 'text') {
      if (b.text && b.text.trim()) html += `<div class="md">${renderMarkdown(b.text)}</div>`;
    } else if (b.type === 'reasoning') {
      if (!b.text || !b.text.trim()) continue;
      const open = S.openReasoning.has(m.id) ? ' open' : '';
      const thinking = !!(b._streaming && streaming);
      html += `<details class="reasoning" data-rk="${esc(m.id)}"${open}><summary>${thinking ? '<span class="spinner"></span>Размышляет…' : 'Размышления'}</summary><div class="reasoning-body">${esc(b.text)}</div></details>`;
    } else if (b.type === 'tool') {
      html += toolHtml(b);
    } else if (b.type === 'file') {
      html += `<div class="bubble-files"><span class="bfile">${ic('file', 14, 2)}<span>${esc(b.name || 'файл')}</span></span></div>`;
    }
  }
  if (streaming && !html.trim()) html = `<div class="typing"><i></i><i></i><i></i></div>`;
  if (m.error) html += `<div class="msgerr">${esc(m.error.message || m.error.type || 'Ошибка модели')}</div>`;
  if (m.retry?.error) html += `<div class="retry">Повторная попытка…</div>`;
  return html;
}

function messageHtml(m) {
  if (m.type === 'user') {
    let files = '';
    if (Array.isArray(m.files) && m.files.length) {
      files = `<div class="bubble-files">${m.files.map((f) => {
        const uri = f.uri || (f.data && f.mime ? `data:${f.mime};base64,${f.data}` : '');
        const name = f.name || (f.mime?.startsWith('image/') ? 'Изображение' : 'Файл');
        if (uri.startsWith('data:image')) return `<span class="bfile"><img src="${esc(uri)}" alt="${esc(name)}"></span>`;
        return `<span class="bfile">${ic('file', 14, 2)}<span>${esc(name)}</span></span>`;
      }).join('')}</div>`;
    }
    return `<div class="msg user" data-msg="${esc(m.id)}"><div class="bubble"><div class="bubble-text">${esc(m.text || '')}</div>${files}</div></div>`;
  }
  if (m.type === 'assistant') {
    return `<div class="msg assistant${S.streaming[m.id] ? ' streaming' : ''}" data-msg="${esc(m.id)}">${assistantInner(m)}</div>`;
  }
  if (m.type === 'shell') {
    const out = m.output?.output || '';
    const st = m.status === 'running' ? 'выполняется' : `код ${m.exit ?? ''}`;
    return `<div class="msg note"><details class="shellcard"><summary>${esc(m.command || '')}<span class="st">${esc(st)}</span></summary><pre>${esc(out || 'Нет вывода')}</pre></details></div>`;
  }
  if (m.type === 'compaction') {
    const txt = m.status === 'running' ? 'Сжатие контекста…' : m.status === 'failed' ? 'Не удалось сжать контекст' : 'Контекст сжат';
    return `<div class="msg note"><div class="note-card">${txt}</div></div>`;
  }
  if (m.type === 'skill') return `<div class="msg note"><div class="note-card">Навык: ${esc(m.name || m.skill || '')}</div></div>`;
  // Служебные system/synthetic сообщения (обновления каталога, инструкции MCP) не показываем в чате
  return '';
}

function emptyHtml() {
  const pname = S.project?.name ? esc(S.project.name) : 'проект';
  return `<div class="empty">
    <div class="brandmark" aria-hidden="true"><svg viewBox="0 0 64 64"><path d="M17 20l13 12-13 12M35 44h14" fill="none" stroke="currentColor" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/></svg></div>
    <h2>Чем помочь?</h2>
    <p>Спросите что угодно или попросите агента изменить код. Рабочая папка: <b>${pname}</b>.</p>
    ${S.models.length === 0 ? `<p class="empty-note">Модели пока не подключены. Нажмите «Подключить модель» внизу и вставьте API-ключ провайдера.</p>` : ''}
    <div class="suggests">
      <button type="button" class="suggest" data-suggest="Расскажи, что находится в этом проекте">Что в проекте?</button>
      <button type="button" class="suggest" data-suggest="Предложи план улучшений для этого проекта">План улучшений</button>
      <button type="button" class="suggest" data-suggest="Проверь код на ошибки и исправь их">Найти и исправить ошибки</button>
    </div>
  </div>`;
}

function renderMessages(opts = {}) {
  const box = q('#messages');
  const prevTop = box.scrollTop;
  let html;
  if (S.loading) {
    html = `<div class="loading"><span class="spinner lg"></span><span>Загружаем сообщения…</span></div>`;
  } else if (!S.online && !S.messages.length && S.bootError) {
    html = `<div class="loading">${ic('alert', 26, 1.8)}<span>${esc(S.bootError)}</span></div>`;
  } else if (!S.messages.length) {
    html = emptyHtml();
  } else {
    html = S.messages.map(messageHtml).join('');
  }
  box.innerHTML = html;
  if (S.stick || opts.force) scrollBottom(true);
  else box.scrollTop = prevTop;
  q('#btn-jump').classList.toggle('hidden', S.stick || S.loading);
}

function scrollBottom(force) {
  const box = q('#messages');
  if (force) S.stick = true;
  if (S.stick) {
    box.scrollTop = box.scrollHeight;
    q('#btn-jump').classList.add('hidden');
  }
}
function onMessagesScroll() {
  const box = q('#messages');
  const near = box.scrollHeight - box.scrollTop - box.clientHeight < 140;
  S.stick = near;
  q('#btn-jump').classList.toggle('hidden', near || S.loading);
}

/* ---------- Отправка и вложения ---------- */
function el(tag, cls, html) {
  const n = document.createElement(tag);
  if (cls) n.className = cls;
  if (html != null) n.innerHTML = html;
  return n;
}
function autoGrow() {
  const ta = q('#input');
  ta.style.height = 'auto';
  ta.style.height = Math.min(ta.scrollHeight, 132) + 'px';
}
function readFileAsDataURL(file) {
  return new Promise((res, rej) => {
    const r = new FileReader();
    r.onload = () => res(r.result);
    r.onerror = () => rej(new Error('Не удалось прочитать файл'));
    r.readAsDataURL(file);
  });
}
async function addFiles(fileList) {
  const total0 = S.attachments.reduce((n, a) => n + a.size, 0);
  let total = total0;
  for (const f of fileList) {
    if (f.size > 12 * 1024 * 1024) { toast(`Файл «${f.name}» больше 12 МБ`); continue; }
    if (total + f.size > 16 * 1024 * 1024) { toast('Суммарный размер вложений больше 16 МБ'); break; }
    try {
      const uri = await readFileAsDataURL(f);
      S.attachments.push({ name: f.name, uri, mime: f.type || 'application/octet-stream', size: f.size });
      total += f.size;
    } catch (e) { toast(e.message); }
  }
  renderAttachments();
  renderComposer();
}

async function sendMessage() {
  if (S.sending) return;
  const ta = q('#input');
  const text = ta.value.trim();
  if (!text && !S.attachments.length) return;
  const attachments = S.attachments.slice();
  S.sending = true;
  renderComposer();
  const wasBusy = S.busy;
  let sid = S.sessionId;
  let createdNew = false;
  const localId = 'local_' + Date.now();
  try {
    if (!sid) {
      if (!S.project) throw new Error('Проект не выбран');
      const body = { location: { directory: S.project.canonical }, ...(text ? { title: text.replace(/\s+/g, ' ').slice(0, 80) } : {}) };
      if (S.agent) body.agent = S.agent;
      if (S.model) body.model = S.model;
      const created = await api.api('/api/session', { method: 'POST', body });
      sid = created.data.id;
      createdNew = true;
      S.sessionId = sid;
      S.session = created.data;
      S.loading = false;
      S.sessions.unshift(created.data);
      if (created.data.agent) S.agent = created.data.agent;
      if (created.data.model) S.model = created.data.model;
      saveUi();
      renderHeader(); renderSessions(); renderChips();
    }
    const files = attachments.map((a) => ({ uri: a.uri, name: a.name }));
    const body = { text, ...(files.length ? { files } : {}) };
    if (sid === S.sessionId) {
      S.messages.push({
        id: localId, type: 'user', text,
        files: attachments.map((a) => ({ uri: a.uri, name: a.name, mime: a.mime })),
        time: { created: Date.now() }, _local: true,
      });
      S.busy = true;
      renderMessages(); scrollBottom(true); renderStatus(); renderComposer();
    }
    ta.value = '';
    autoGrow();
    S.attachments = [];
    renderAttachments();
    renderComposer();
    await api.api(`/api/session/${sid}/prompt`, { method: 'POST', body });
    if (sid === S.sessionId) {
      S.busy = true;
      S.active[sid] = true;
      scheduleRefresh(120);
      renderStatus(); renderComposer(); renderSessions();
    }
    loadSessions();
  } catch (e) {
    if (e?.status === 401) { S.sending = false; sessionExpired(e.message); return; }
    if (sid === S.sessionId) {
      S.messages = S.messages.filter((m) => !m._local);
      S.busy = wasBusy;
      if (!wasBusy) S.active[sid] = false;
      if (!ta.value) { ta.value = text; autoGrow(); }
      if (attachments.length && !S.attachments.length) S.attachments = attachments;
      renderMessages();
      renderAttachments();
      renderStatus();
      renderComposer();
    }
    toast(e?.message || 'Не удалось отправить сообщение', 3800);
  } finally {
    S.sending = false;
    renderComposer();
  }
}

async function interrupt() {
  const id = S.sessionId;
  if (!id) return;
  try {
    await api.api(`/api/session/${id}/interrupt`, { method: 'POST' });
  } catch (e) {
    if (e?.status === 401) return sessionExpired(e.message);
    toast(e?.message || 'Не удалось остановить');
  }
}

/* ---------- Шторки: проекты, модели, агенты, diff, настройки ---------- */
function openSheet(title, node, kind) {
  S.sheetKind = kind || null;
  q('#sheet-title').textContent = title || '';
  const body = q('#sheet-body');
  body.innerHTML = '';
  body.appendChild(node);
  q('#sheet').classList.remove('hidden');
  body.scrollTop = 0;
  renderAttention();
}
function closeSheet() {
  cancelOAuth(true);
  q('#sheet').classList.add('hidden');
  q('#sheet-body').innerHTML = '';
  S.sheetKind = null;
  renderAttention();
}
function openDrawer() { q('#drawer').classList.add('open'); q('#scrim').classList.add('show'); }
function closeDrawer() { q('#drawer').classList.remove('open'); q('#scrim').classList.remove('show'); }

function showProjectSheet() {
  closeDrawer();
  const body = el('div', 'picklist');
  const list = S.projects.map((p) => `<button type="button" class="pick${p.id === S.project?.id || normPathFn(p.canonical) === normPathFn(S.project?.canonical) ? ' active' : ''}" data-proj="${esc(p.id)}"><span class="pick-title">${esc(p.name || basename(p.canonical))}</span><span class="pick-sub">${esc(p.canonical)}</span></button>`).join('');
  body.innerHTML = `<p class="fld-desc" style="margin:0 0 8px">Рабочая папка для агента</p>${list || '<div class="sheet-empty">Проектов нет</div>'}
    <button type="button" class="pick pick-accent" data-other-folder><span class="pick-title">Другая папка…</span><span class="pick-sub">Выбрать папку на сервере или создать новую</span></button>`;
  body.addEventListener('click', (e) => {
    const other = e.target.closest('[data-other-folder]');
    if (other) return showFolderBrowser(S.project?.canonical || S.defaultDir || '/');
    const b = e.target.closest('[data-proj]');
    if (!b) return;
    const p = S.projects.find((x) => x.id === b.dataset.proj);
    if (p) selectProject(p);
  });
  openSheet('Проект', body, 'project');
}

function showFolderBrowser(startDir) {
  let dir = startDir || '/';
  const body = el('div', 'folder-browser');
  body.innerHTML = `<div class="folder-bar">
      <button type="button" class="iconbtn sm folder-up" aria-label="На уровень выше">${ic('up', 16, 2.4)}</button>
      <div class="folder-path">${ic('folder', 16)}<span class="folder-cur"></span></div>
    </div>
    <div class="folder-list picklist"></div>
    <div class="folder-new">
      <input id="folder-new-name" type="text" placeholder="Имя новой папки" autocomplete="off" autocapitalize="off" spellcheck="false">
      <button type="button" class="primary sm" id="folder-new-btn">Создать</button>
    </div>
    <div class="folder-actions">
      <button type="button" class="primary" id="folder-select">Выбрать эту папку</button>
      <button type="button" class="ghost" id="folder-cancel">Отмена</button>
    </div>`;
  const curEl = body.querySelector('.folder-cur');
  const upBtn = body.querySelector('.folder-up');
  const listEl = body.querySelector('.folder-list');
  const load = async () => {
    curEl.textContent = dir;
    upBtn.disabled = parentDirFn(dir) === dir;
    listEl.innerHTML = `<div class="sheet-empty"><span class="spinner lg"></span></div>`;
    const requested = dir;
    try {
      const items = await listFolders(requested);
      if (!body.isConnected || requested !== dir) return;
      listEl.innerHTML = items.map((f) => `<button type="button" class="pick folder-row" data-folder="${esc(f.name)}"><span class="folder-ico">${ic('folder', 19)}</span><span class="pick-title">${esc(f.name)}</span><span class="chev">${ic('chev', 16)}</span></button>`).join('')
        + (items.length ? '' : `<div class="sheet-empty">Подпапок нет. Можно выбрать эту папку или создать новую.</div>`);
      listEl.querySelectorAll('[data-folder]').forEach((b) => {
        b.onclick = () => { dir = joinPathFn(dir, b.dataset.folder); load(); };
      });
    } catch (e) {
      if (body.isConnected && requested === dir) listEl.innerHTML = `<div class="sheet-empty">${esc(e?.message || 'Не удалось открыть папку')}</div>`;
    }
  };
  upBtn.onclick = () => { dir = parentDirFn(dir); load(); };
  body.querySelector('#folder-new-btn').onclick = async () => {
    const inp = body.querySelector('#folder-new-name');
    const nm = inp.value.trim();
    if (!nm) { toast('Введите имя папки'); return; }
    const btn = body.querySelector('#folder-new-btn');
    btn.disabled = true; btn.textContent = 'Создаём…';
    try {
      const target = await createFolder(dir, nm);
      inp.value = '';
      toast('Папка создана: ' + basename(target));
      if (body.isConnected) await load();
    } catch (e) {
      toast(e?.message || 'Не удалось создать папку', 3200);
    }
    if (body.isConnected) { btn.disabled = false; btn.textContent = 'Создать'; }
  };
  body.querySelector('#folder-select').onclick = () => selectDirectory(dir);
  body.querySelector('#folder-cancel').onclick = () => showProjectSheet();
  openSheet('Выбор папки', body, 'folder');
  load();
}

async function applyModel(ref) {
  try {
    if (S.sessionId) {
      await api.api(`/api/session/${S.sessionId}/model`, { method: 'POST', body: { model: ref } });
    }
    S.model = ref;
    S.lastModel = ref;
    try { localStorage.setItem('ocm.lastModel', JSON.stringify(ref)); } catch {}
    if (S.session) S.session.model = ref;
    closeSheet();
    renderChips();
    toast('Модель: ' + modelName(ref));
  } catch (e) {
    if (e?.status === 401) return sessionExpired(e.message);
    toast(e?.message || 'Не удалось сменить модель');
  }
}
function showModelSheet(initialQuery = '') {
  const cur = S.model || S.defaultModel;
  const body = el('div');
  body.innerHTML = `<input id="model-search" class="search" type="text" placeholder="Поиск модели…" autocomplete="off" autocapitalize="off" spellcheck="false" value="${esc(initialQuery)}"><div id="model-list" class="picklist"></div>`;
  const list = q('#model-list', body);
  const draw = (query) => {
    const ql = String(query || '').trim().toLowerCase();
    const models = S.models.filter((m) => !ql || [m.name, m.id, m.modelID, m.providerID].some((v) => String(v || '').toLowerCase().includes(ql)));
    if (!models.length) { list.innerHTML = `<div class="sheet-empty">${S.models.length ? 'Модели не найдены' : 'Сервер не вернул список моделей'}</div>`; return; }
    list.innerHTML = models.map((m) => {
      const sel = !!cur && cur.providerID === m.providerID && (cur.id === m.id || cur.id === m.modelID);
      const variants = (m.variants || []).map((v) => `<button type="button" class="variant${sel && cur.variant === v.id ? ' active' : ''}" data-model="${esc(m.id)}" data-provider="${esc(m.providerID)}" data-variant="${esc(v.id)}">${esc(v.id)}</button>`).join('');
      const ctx = m.limit?.context ? ` · ${Math.round(m.limit.context / 1000)}K контекст` : '';
      return `<div class="pick modelrow${sel ? ' active' : ''}">
        <button type="button" class="pickmain" data-model="${esc(m.id)}" data-provider="${esc(m.providerID)}" data-variant="">
          <span class="pick-title">${esc(m.name || m.id)}</span>
          <span class="pick-sub">${esc(m.providerID)}${ctx}</span>
        </button>
        ${variants ? `<div class="variants"><span class="vlabel">вариант</span>${variants}</div>` : ''}
      </div>`;
    }).join('');
  };
  draw(initialQuery);
  q('#model-search', body).addEventListener('input', (e) => draw(e.target.value));
  body.addEventListener('click', (e) => {
    const b = e.target.closest('button[data-model]');
    if (!b) return;
    const ref = { id: b.dataset.model, providerID: b.dataset.provider };
    if (b.dataset.variant) ref.variant = b.dataset.variant;
    applyModel(ref);
  });
  openSheet('Модель', body, 'model');
}

async function applyAgent(id) {
  try {
    if (S.sessionId) {
      await api.api(`/api/session/${S.sessionId}/agent`, { method: 'POST', body: { agent: id } });
    }
    S.agent = id;
    if (S.session) S.session.agent = id;
    closeSheet();
    renderChips();
    toast('Агент: ' + agentName(id));
  } catch (e) {
    if (e?.status === 401) return sessionExpired(e.message);
    toast(e?.message || 'Не удалось сменить агента');
  }
}
function showAgentSheet() {
  const body = el('div', 'picklist');
  body.innerHTML = S.agents.length
    ? S.agents.map((a) => `<button type="button" class="pick${S.agent === a.id ? ' active' : ''}" data-agent="${esc(a.id)}"><span class="pick-title">${esc(a.name || a.id)}</span>${a.description ? `<span class="pick-sub">${esc(a.description)}</span>` : ''}</button>`).join('')
    : `<div class="sheet-empty">Агенты не найдены</div>`;
  body.addEventListener('click', (e) => {
    const b = e.target.closest('[data-agent]');
    if (b) applyAgent(b.dataset.agent);
  });
  openSheet('Агент', body, 'agent');
}

function patchHtml(patch) {
  return String(patch || '').split('\n').map((line) => {
    const cls = line.startsWith('+++') || line.startsWith('---') ? '' : line.startsWith('+') ? 'add' : line.startsWith('-') ? 'del' : line.startsWith('@@') ? 'hunk' : '';
    return cls ? `<span class="${cls}">${esc(line)}</span>` : esc(line);
  }).join('\n');
}
async function showDiff() {
  const id = S.sessionId;
  if (!id) return;
  const body = el('div');
  body.innerHTML = `<div class="sheet-empty"><span class="spinner lg"></span></div>`;
  openSheet('Изменения', body, 'diff');
  try {
    const res = await api.api(`/api/session/${id}/diff`);
    if (S.sheetKind !== 'diff') return;
    const files = res.data || [];
    if (!files.length) { body.innerHTML = `<div class="sheet-empty">В этой сессии пока нет изменений файлов</div>`; return; }
    body.innerHTML = files.map((f) => `<details class="difffile"><summary><span class="diffname">${esc(f.file)}</span><span class="diffstat"><b>+${f.additions || 0}</b><i>-${f.deletions || 0}</i></span></summary><pre class="diffpatch">${patchHtml(f.patch || '')}</pre></details>`).join('');
  } catch (e) {
    if (e?.status === 401) return sessionExpired(e.message);
    if (S.sheetKind === 'diff') body.innerHTML = `<div class="sheet-empty">${esc(e?.message || 'Не удалось загрузить изменения')}</div>`;
  }
}

/* ---------- Провайдеры: API-ключи и вход по подписке (OAuth) ---------- */
const POPULAR_PROVIDERS = ['opencode', 'openai', 'github-copilot', 'anthropic', 'google', 'google-ai-plan', 'xai', 'openrouter', 'deepseek', 'opencode-go', 'groq', 'mistral'];
const hasMethod = (it, type) => Array.isArray(it.methods) && it.methods.some((m) => m.type === type);
async function showProviderSheet() {
  const body = el('div');
  body.innerHTML = `<div class="sheet-empty"><span class="spinner lg"></span></div>`;
  openSheet('Подключить модель', body, 'provider');
  let arr = S.integrations;
  if (!arr.length) {
    try {
      const res = await api.api('/api/integration');
      arr = Array.isArray(res) ? res : (res.data || []);
      S.integrations = arr;
    } catch (e) {
      if (S.sheetKind === 'provider') body.innerHTML = `<div class="sheet-empty">${esc(e?.message || 'Не удалось загрузить список провайдеров')}</div>`;
      return;
    }
  }
  if (S.sheetKind !== 'provider') return;
  const usable = arr.filter((i) => hasMethod(i, 'key') || hasMethod(i, 'oauth'));
  const pinned = POPULAR_PROVIDERS.map((id) => usable.find((i) => i.id === id)).filter(Boolean);
  body.innerHTML = `<p class="fld-desc" style="margin:0 0 10px">Выберите провайдера: API-ключ или вход по подписке (ChatGPT Plus/Pro, GitHub Copilot, OpenCode Go, SuperGrok). Данные сохранятся только на вашем сервере OpenCode.</p>
    <input id="prov-search" class="search" type="text" placeholder="Поиск провайдера…" autocomplete="off" autocapitalize="off" spellcheck="false">
    <div id="prov-list" class="picklist"></div>`;
  const list = q('#prov-list', body);
  const draw = (query) => {
    const ql = String(query || '').trim().toLowerCase();
    const items = ql ? usable.filter((i) => String(i.name || '').toLowerCase().includes(ql) || String(i.id).toLowerCase().includes(ql)) : pinned;
    if (!items.length) { list.innerHTML = `<div class="sheet-empty">Провайдеры не найдены</div>`; return; }
    list.innerHTML = items.map((i) => {
      const connected = Array.isArray(i.connections) && i.connections.length > 0;
      const kinds = [hasMethod(i, 'oauth') ? 'подписка' : '', hasMethod(i, 'key') ? 'API-ключ' : ''].filter(Boolean).join(' / ');
      return `<button type="button" class="pick" data-prov="${esc(i.id)}"><span class="pick-title">${esc(i.name || i.id)}${connected ? '<span class="badge-ok">подключён</span>' : ''}</span><span class="pick-sub">${esc(i.id)}${kinds ? ' · ' + kinds : ''}</span></button>`;
    }).join('');
  };
  draw('');
  q('#prov-search', body).addEventListener('input', (e) => draw(e.target.value));
  body.addEventListener('click', (e) => {
    const b = e.target.closest('[data-prov]');
    if (!b) return;
    const it = usable.find((x) => x.id === b.dataset.prov);
    if (it) showProviderMethodsSheet(it);
  });
}

function showProviderMethodsSheet(it) {
  const ms = Array.isArray(it.methods) ? it.methods : [];
  const keyM = ms.find((m) => m.type === 'key');
  const oauths = ms.filter((m) => m.type === 'oauth');
  if (keyM && !oauths.length) return showProviderKeySheet(it);
  if (!keyM && oauths.length === 1) return showOAuthFormSheet(it, oauths[0]);
  if (!keyM && !oauths.length) return toast('У этого провайдера нет подходящего способа входа', 3000);
  const body = el('div', 'picklist');
  let html = `<p class="fld-desc" style="margin:0 0 8px">${esc(it.name || it.id)}: выберите способ подключения.</p>`;
  if (keyM) html += `<button type="button" class="pick" data-m="key"><span class="pick-title">${esc(keyM.label || 'API-ключ')}</span><span class="pick-sub">Ключ из кабинета провайдера, оплата по токенам</span></button>`;
  oauths.forEach((m, i) => {
    html += `<button type="button" class="pick" data-oauth="${i}"><span class="pick-title">${esc(m.label || m.id || 'Войти через браузер')}</span><span class="pick-sub">Вход в аккаунт - используется ваша подписка</span></button>`;
  });
  html += `<button type="button" class="pick" data-back><span class="pick-title">← Назад к провайдерам</span></button>`;
  body.innerHTML = html;
  body.addEventListener('click', (e) => {
    const b = e.target.closest('button');
    if (!b) return;
    if (b.hasAttribute('data-back')) return showProviderSheet();
    if (b.dataset.m === 'key') return showProviderKeySheet(it);
    if (b.dataset.oauth !== undefined) return showOAuthFormSheet(it, oauths[Number(b.dataset.oauth)]);
  });
  openSheet(it.name || 'Провайдер', body, 'provider-methods');
}

function collectAnswers(fields, root) {
  const answer = {};
  for (const fld of fields) {
    if (!fld || fld.hidden || !fld.key || fld.type === 'external') continue;
    const wrap = qa('.fld[data-field]', root).find((w) => w.dataset.field === fld.key);
    if (!wrap || wrap.classList.contains('hidden')) continue;
    const title = fld.title || fld.key;
    if (fld.type === 'boolean') {
      answer[fld.key] = !!wrap.querySelector('input[type=checkbox]')?.checked;
    } else if (fld.type === 'number' || fld.type === 'integer') {
      const v = wrap.querySelector('input')?.value.trim() ?? '';
      if (v === '') { if (fld.required) return { error: `Заполните поле «${title}»` }; continue; }
      const n = Number(v);
      if (Number.isNaN(n)) return { error: `Поле «${title}» должно быть числом` };
      answer[fld.key] = n;
    } else if (fld.type === 'multiselect') {
      const vals = [...wrap.querySelectorAll('input:checked')].map((x) => x.value);
      if (fld.required && !vals.length) return { error: `Выберите вариант в поле «${title}»` };
      if (vals.length || fld.required) answer[fld.key] = vals;
    } else {
      const v = wrap.querySelector('input,select')?.value ?? '';
      if (fld.required && !v.trim()) return { error: `Заполните поле «${title}»` };
      if (v !== '' || fld.required) answer[fld.key] = v;
    }
  }
  return { answer };
}

function showOAuthFormSheet(it, method) {
  const fields = (Array.isArray(method.form) ? method.form : []).filter((f) => f && !f.hidden);
  if (!fields.length) return startOAuth(it, method, {});
  const body = el('form', 'form');
  body.innerHTML = `<p class="fld-desc">${esc(method.label || 'Вход через браузер')} · ${esc(it.name || it.id)}. После нажатия «Продолжить» откроется страница входа провайдера.</p>
    ${fields.map((f, i) => fieldHtml(f, i)).join('')}
    <div id="oauth-err" class="connect-error hidden"></div>
    <div class="perm-btns"><button type="submit" class="primary">Продолжить</button><button type="button" class="ghost" id="oauth-back">Назад</button></div>`;
  body.addEventListener('change', updateWhen);
  body.addEventListener('input', updateWhen);
  body.addEventListener('submit', (e) => {
    e.preventDefault();
    const res = collectAnswers(fields, body);
    if (res.error) { const x = q('#oauth-err', body); x.textContent = res.error; x.classList.remove('hidden'); return; }
    startOAuth(it, method, res.answer, (msg) => { const x = q('#oauth-err', body); if (x) { x.textContent = msg; x.classList.remove('hidden'); } });
  });
  openSheet(method.label || 'Вход', body, 'oauth-form');
  q('#oauth-back', body).onclick = () => showProviderMethodsSheet(it);
  updateWhen();
}

async function startOAuth(it, method, answer, onError) {
  try {
    const res = await api.api(`/api/integration/${encodeURIComponent(it.id)}/connect/oauth`, {
      method: 'POST',
      body: { methodID: method.id || method.methodID, answer: answer || {} },
    });
    showOAuthAttemptSheet(it, method, res.data || {}, answer || {});
  } catch (e) {
    if (e?.status === 401) return sessionExpired(e.message);
    if (onError) onError(e?.message || 'Не удалось начать вход');
    else toast(e?.message || 'Не удалось начать вход', 3500);
  }
}

function cancelOAuth(callRemote = true) {
  const o = S.oauth;
  if (!o) return;
  if (o.timer) clearInterval(o.timer);
  S.oauth = null;
  if (callRemote) {
    api.api(`/api/integration/${encodeURIComponent(o.integrationID)}/connect/oauth/${encodeURIComponent(o.attemptID)}`, { method: 'DELETE' }).catch(() => {});
  }
}

async function copyToClipboard(text, btn) {
  try {
    if (navigator.clipboard?.writeText) await navigator.clipboard.writeText(text);
    else {
      const tmp = document.createElement('textarea');
      tmp.value = text;
      document.body.appendChild(tmp);
      tmp.select();
      document.execCommand('copy');
      tmp.remove();
    }
    if (btn) {
      const old = btn.textContent;
      btn.textContent = 'Скопировано';
      setTimeout(() => { if (btn.isConnected) btn.textContent = old; }, 1400);
    }
  } catch { toast('Не удалось скопировать'); }
}

function showOAuthAttemptSheet(it, method, a, answer) {
  cancelOAuth(true);
  const body = el('div');
  const instr = a.instructions || '';
  const codeMatch = instr.match(/code[:\s]+([A-Z0-9][A-Z0-9-]{3,})/i);
  const code = codeMatch ? codeMatch[1] : '';
  const needsPaste = a.mode === 'code' || a.paste === true;
  body.innerHTML = `<p class="fld-desc">${esc(it.name || it.id)} · ${esc(method.label || 'вход по подписке')}</p>
    ${a.notice ? `<p class="oauth-instr">${esc(a.notice)}</p>` : ''}
    ${code ? `<div class="oauth-label">Код подтверждения</div><div class="oauth-code" id="oauth-code">${esc(code)}</div><button type="button" class="ghost sm" id="oauth-copy-code">Скопировать код</button>` : ''}
    <p class="oauth-instr">${code ? 'Откройте страницу входа, введите код подтверждения и войдите в аккаунт.' : esc(instr || 'Откройте страницу входа, войдите в аккаунт и подтвердите доступ.')}</p>
    <div class="perm-btns">
      <a class="primary" id="oauth-open" href="${esc(a.url || '#')}" target="_blank" rel="noopener">Открыть страницу входа</a>
      <button type="button" class="ghost" id="oauth-copy-url">Скопировать ссылку</button>
    </div>
    <div class="oauth-url">${esc(a.url || '')}</div>
    ${needsPaste ? `<div class="oauth-paste"><label class="f-top" for="oauth-paste">Если браузер не вернул в приложение, скопируйте адрес страницы после входа и вставьте сюда</label><input id="oauth-paste" type="text" inputmode="url" autocomplete="off" autocapitalize="off" spellcheck="false" placeholder="https://…"><button type="button" class="primary" id="oauth-complete">Завершить вход</button></div>` : ''}
    <div id="oauth-status" class="oauth-status"><span class="spinner"></span><span>Ожидаем подтверждение входа…</span></div>
    <div id="oauth-err" class="connect-error hidden"></div>
    <div class="oauth-foot"><button type="button" class="ghost sm" id="oauth-cancel">Отмена</button><button type="button" class="ghost sm hidden" id="oauth-retry">Попробовать снова</button></div>`;
  openSheet('Вход по подписке', body, 'oauth-attempt');
  const o = { integrationID: it.id, attemptID: a.attemptID, timer: null };
  S.oauth = o;
  const statusEl = q('#oauth-status', body);
  const errEl = q('#oauth-err', body);
  const showErr = (msg) => { errEl.textContent = msg; errEl.classList.remove('hidden'); };
  const stopWith = (msg, retry = true) => {
    if (o.timer) clearInterval(o.timer);
    o.timer = null;
    statusEl.innerHTML = `<span class="oauth-fail">${esc(msg)}</span>`;
    if (retry) q('#oauth-retry', body).classList.remove('hidden');
  };
  if (code) q('#oauth-copy-code', body).onclick = () => copyToClipboard(code, q('#oauth-copy-code', body));
  q('#oauth-copy-url', body).onclick = () => copyToClipboard(a.url || '', q('#oauth-copy-url', body));
  q('#oauth-cancel', body).onclick = () => { cancelOAuth(true); showProviderSheet(); };
  q('#oauth-retry', body).onclick = () => { cancelOAuth(true); startOAuth(it, method, answer || {}); };

  const poll = async () => {
    if (S.oauth !== o || !o.attemptID) return;
    try {
      const res = await api.api(`/api/integration/${encodeURIComponent(it.id)}/connect/oauth/${encodeURIComponent(o.attemptID)}`);
      if (S.oauth !== o) return;
      const st = res?.data?.status;
      if (st === 'complete') {
        if (o.timer) clearInterval(o.timer);
        S.oauth = null;
        await oauthFinished(it);
      } else if (st === 'failed') {
        stopWith('Не удалось войти: ' + (res.data.message || 'ошибка провайдера'));
      } else if (st === 'expired') {
        stopWith('Время ожидания истекло. Попробуйте ещё раз.');
      }
    } catch (e) {
      if (S.oauth !== o) return;
      if (e?.status === 404 || e?.status === 400 || e?.status === 410) stopWith(e?.message || 'Попытка входа недействительна');
    }
  };
  o.timer = setInterval(() => { if (!document.hidden) poll(); }, 2000);

  const pasteBtn = q('#oauth-complete', body);
  if (pasteBtn) {
    pasteBtn.onclick = async () => {
      const val = q('#oauth-paste', body).value.trim();
      if (!val) { showErr('Вставьте адрес из адресной строки браузера после входа'); return; }
      pasteBtn.disabled = true;
      pasteBtn.textContent = 'Завершаем…';
      try {
        await api.api(`/api/integration/${encodeURIComponent(it.id)}/connect/oauth/${encodeURIComponent(o.attemptID)}/complete`, { method: 'POST', body: { code: val } });
        await poll();
        if (S.oauth === o) { pasteBtn.disabled = false; pasteBtn.textContent = 'Завершить вход'; }
      } catch (e) {
        pasteBtn.disabled = false;
        pasteBtn.textContent = 'Завершить вход';
        if (e?.status === 401) return sessionExpired(e.message);
        showErr(e?.message || 'Не удалось завершить вход');
      }
    };
  }
  poll();
}

async function oauthFinished(it) {
  S.integrations = [];
  await loadLocationData();
  if (S.defaultModel && (!S.model || !findModel(S.model))) S.model = S.defaultModel;
  closeSheet();
  renderChips();
  if (!S.session) renderMessages();
  toast(`${it.name || 'Провайдер'}: вход выполнен · выберите модель`, 3200);
  showModelSheet(it.id || '');
}
function showProviderKeySheet(it) {
  const body = el('form', 'form');
  const keyMethod = (it.methods || []).find((m) => m.type === 'key');
  const keyLabel = keyMethod?.label || 'API-ключ';
  body.innerHTML = `<p class="fld-desc">${esc(it.name || it.id)}: вставьте ключ. Он отправится на ваш сервер OpenCode и будет храниться только там.</p>
    <div class="fld"><label class="f-top" for="prov-key">${esc(keyLabel)}</label><input id="prov-key" type="password" autocomplete="off" autocapitalize="off" spellcheck="false" placeholder="sk-…"></div>
    <div id="prov-err" class="connect-error hidden"></div>
    <div class="perm-btns"><button type="submit" class="primary">Подключить</button><button type="button" class="ghost" id="prov-back">Назад</button></div>`;
  const showErr = (msg) => { const x = q('#prov-err', body); x.textContent = msg; x.classList.remove('hidden'); };
  q('#prov-back', body).onclick = () => showProviderSheet();
  body.onsubmit = async (e) => {
    e.preventDefault();
    const key = q('#prov-key', body).value.trim();
    if (!key) { showErr('Вставьте API-ключ'); return; }
    const btn = q('button[type=submit]', body);
    btn.disabled = true; btn.textContent = 'Подключаем…';
    try {
      await api.api(`/api/integration/${encodeURIComponent(it.id)}/connect/key`, { method: 'POST', body: { key } });
      S.integrations = [];
      await loadLocationData();
      if (S.defaultModel && (!S.model || !findModel(S.model))) S.model = S.defaultModel;
      closeSheet();
      renderChips();
      if (!S.session) renderMessages();
      toast(S.models.length ? `Провайдер подключён · моделей: ${S.models.length}` : 'Ключ сохранён, но модели не появились', 3200);
    } catch (err) {
      btn.disabled = false; btn.textContent = 'Подключить';
      if (err?.status === 401) return sessionExpired(err.message);
      showErr(err?.message || 'Не удалось подключить провайдера');
    }
  };
  openSheet(it.name || 'Провайдер', body, 'provider-key');
}

function showSettings() {
  closeDrawer();
  const c = api.getConn();
  const body = el('div');
  body.innerHTML = `<div class="srv-info">
      <div class="k">Сервер</div><div class="v">${esc(c?.url || '')}</div>
      <div class="k">Версия OpenCode</div><div class="v">${esc(S.info?.version || '—')}</div>
      <div class="k">Хост</div><div class="v">${esc(S.info?.hostname || '—')}</div>
      <div class="k">Проект</div><div class="v">${esc(S.project?.canonical || '—')}</div>
    </div>
    <div class="settings-btns">
      <button type="button" class="ghost" id="set-providers">${ic('plus', 18)} Провайдеры и подписки</button>
      <a class="ghost" href="${esc(c?.url || '#')}" target="_blank" rel="noopener">${ic('external', 18)} Открыть полный веб-интерфейс</a>
      <button type="button" class="ghost" id="set-refresh">${ic('refresh', 18)} Проверить связь</button>
      <button type="button" class="ghost danger" id="set-logout">Отключиться от сервера</button>
    </div>`;
  q('#set-providers', body).onclick = () => showProviderSheet();
  q('#set-refresh', body).onclick = async () => {
    try {
      S.info = await api.api('/api/info');
      toast(`Связь есть · OpenCode ${S.info.version || ''}`);
      showSettings();
    } catch (e) { toast(e?.message || 'Нет связи с сервером'); }
  };
  q('#set-logout', body).onclick = () => {
    if (!window.confirm('Отключиться от сервера? Адрес и пароль будут удалены с устройства.')) return;
    api.clearConn();
    api.setConn(null);
    abortEvents();
    closeSheet();
    closeDrawer();
    S.info = null; S.project = null; S.sessionId = null; S.session = null; S.messages = [];
    showConnect();
  };
  openSheet('Сервер и настройки', body, 'settings');
}

async function manualRefresh() {
  try {
    S.info = await api.api('/api/info');
    await loadProjects();
    if (S.project) S.project = S.projects.find((p) => p.id === S.project.id) || S.projects[0];
    await Promise.all([loadLocationData(), loadSessions()]);
    renderAll();
    if (S.sessionId) await resync();
    toast('Обновлено');
  } catch (e) {
    if (e?.status === 401) return sessionExpired(e.message);
    toast(e?.message || 'Не удалось обновить');
  }
}

/* ---------- Разрешения ---------- */
function onPermissionAsked(p) {
  if (!p || !p.id) return;
  if (p.sessionID !== S.sessionId) return;
  if (!S.pendingPerms.some((x) => x.id === p.id)) S.pendingPerms.push(p);
  renderAttention();
  showPermission(true);
}
async function replyPermission(p, decision) {
  await api.api(`/api/session/${p.sessionID}/permission/${p.id}/reply`, { method: 'POST', body: { decision } });
  S.pendingPerms = S.pendingPerms.filter((x) => x.id !== p.id);
  renderAttention();
  if (S.pendingPerms.length) showPermission(true);
  else if (S.sheetKind === 'perm') closeSheet();
}
function showPermission(force) {
  const p = S.pendingPerms[0];
  if (!p) { if (S.sheetKind === 'perm') closeSheet(); return; }
  if (S.sheetKind && S.sheetKind !== 'perm' && !force) return;
  S.sheetKind = 'perm';
  const body = el('div');
  const res = Array.isArray(p.resources) ? p.resources : [];
  body.innerHTML = `<p class="perm-title">Агенту нужно ваше разрешение</p>
    <div class="perm-action"><code>${esc(p.action || 'действие')}</code></div>
    ${res.length ? `<div class="perm-label">Ресурсы</div><pre class="perm-res">${esc(res.join('\n'))}</pre>` : ''}
    ${p.message ? `<p class="perm-msg">${esc(p.message)}</p>` : ''}
    <div class="perm-btns">
      <button type="button" class="primary" data-decision="once">Разрешить</button>
      <button type="button" class="ghost" data-decision="always">Всегда разрешать</button>
      <button type="button" class="ghost danger" data-decision="reject">Отклонить</button>
    </div>`;
  qa('[data-decision]', body).forEach((b) => {
    b.onclick = async () => {
      const decision = b.dataset.decision;
      qa('[data-decision]', body).forEach((x) => { x.disabled = true; });
      try {
        await replyPermission(p, decision);
        toast(decision === 'reject' ? 'Отклонено' : 'Разрешено');
      } catch (e) {
        qa('[data-decision]', body).forEach((x) => { x.disabled = false; });
        if (e?.status === 401) return sessionExpired(e.message);
        toast(e?.message || 'Не удалось отправить ответ');
      }
    };
  });
  openSheet('Запрос разрешения', body, 'perm');
}

/* ---------- Формы ---------- */
function onFormCreated(form) {
  if (!form || !form.id || form.sessionID !== S.sessionId) return;
  if (!S.forms.some((f) => f.id === form.id)) S.forms.push(form);
  renderAttention();
  showForm();
}
function fieldHtml(f, i) {
  if (!f || f.hidden) return '';
  if (f.type === 'external') {
    return `<div class="fld"><label class="f-top">${esc(f.title || 'Ссылка')}</label>${f.description ? `<p class="fld-desc">${esc(f.description)}</p>` : ''}<a class="ghost sm" href="${esc(f.url || '#')}" target="_blank" rel="noopener">Открыть ссылку</a></div>`;
  }
  if (!f.key) return '';
  const id = 'fld_' + i;
  const when = Array.isArray(f.when) && f.when.length ? ` data-when="${esc(JSON.stringify(f.when))}"` : '';
  const label = `<label class="f-top" for="${id}">${esc(f.title || f.key)}${f.required ? ' *' : ''}</label>`;
  const desc = f.description ? `<p class="fld-desc">${esc(f.description)}</p>` : '';
  const open = `<div class="fld" data-field="${esc(f.key)}" data-type="${esc(f.type || 'string')}"${when}>`;
  const end = '</div>';
  if (f.type === 'boolean') {
    return `${open}${label}${desc}<label class="fld-check"><input type="checkbox" id="${id}" ${f.default === true ? 'checked' : ''}><span>Да</span></label>${end}`;
  }
  if (f.type === 'string') {
    if (Array.isArray(f.options) && f.options.length) {
      const opts = (f.custom ? `<option value="">— выберите —</option>` : '') + f.options.map((o) => `<option value="${esc(o.value)}"${f.default === o.value ? ' selected' : ''}>${esc(o.label || o.value)}</option>`).join('');
      return `${open}${label}${desc}<select id="${id}">${opts}</select>${end}`;
    }
    const t = f.format === 'email' ? 'email' : f.format === 'uri' ? 'url' : f.format === 'date' ? 'date' : f.format === 'date-time' ? 'datetime-local' : 'text';
    const extra = t === 'text' ? ' autocomplete="off"' : '';
    return `${open}${label}${desc}<input id="${id}" type="${t}" value="${esc(f.default ?? '')}" placeholder="${esc(f.placeholder || '')}"${extra}></div>`;
  }
  if (f.type === 'number' || f.type === 'integer') {
    return `${open}${label}${desc}<input id="${id}" type="number" step="${f.type === 'integer' ? '1' : 'any'}"${typeof f.minimum === 'number' ? ` min="${f.minimum}"` : ''}${typeof f.maximum === 'number' ? ` max="${f.maximum}"` : ''} value="${esc(f.default ?? '')}"></div>`;
  }
  if (f.type === 'multiselect') {
    const opts = (f.options || []).map((o) => `<label class="opt"><input type="checkbox" name="${id}" value="${esc(o.value)}"${Array.isArray(f.default) && f.default.includes(o.value) ? ' checked' : ''}><span>${esc(o.label || o.value)}${o.description ? `<small>${esc(o.description)}</small>` : ''}</span></label>`).join('');
    return `${open}${label}${desc}<div class="opts">${opts || '<span class="fld-desc">Вариантов нет</span>'}</div></div>`;
  }
  return '';
}
function formFieldValue(key) {
  const wrap = qa('#sheet-body .fld[data-field]').find((w) => w.dataset.field === key);
  if (!wrap) return undefined;
  const t = wrap.dataset.type;
  if (t === 'boolean') return !!wrap.querySelector('input[type=checkbox]')?.checked;
  if (t === 'multiselect') return [...wrap.querySelectorAll('input:checked')].map((x) => x.value);
  return wrap.querySelector('input,select')?.value ?? '';
}
function updateWhen() {
  qa('#sheet-body .fld[data-when]').forEach((wrap) => {
    try {
      const conds = JSON.parse(wrap.dataset.when || '[]');
      const ok = conds.every((c) => {
        const v = formFieldValue(c.key);
        if (c.op === 'eq') return v === c.value;
        return v !== c.value;
      });
      wrap.classList.toggle('hidden', !ok);
    } catch {}
  });
}
function showForm(force) {
  const f = S.forms[0];
  if (!f) { if (S.sheetKind === 'form') closeSheet(); return; }
  if (S.sheetKind && S.sheetKind !== 'form' && !force) return;
  S.sheetKind = 'form';
  const body = el('form', 'form');
  const fields = Array.isArray(f.fields) ? f.fields : [];
  body.innerHTML = fields.map((x, i) => fieldHtml(x, i)).join('') + `<div class="perm-btns"><button type="submit" class="primary">Отправить</button></div>`;
  body.addEventListener('change', updateWhen);
  body.addEventListener('input', updateWhen);
  body.addEventListener('submit', async (e) => {
    e.preventDefault();
    const answer = {};
    for (const fld of fields) {
      if (!fld || fld.hidden || !fld.key || fld.type === 'external') continue;
      const wrap = qa('.fld[data-field]', body).find((w) => w.dataset.field === fld.key);
      if (!wrap || wrap.classList.contains('hidden')) continue;
      const title = fld.title || fld.key;
      if (fld.type === 'boolean') {
        answer[fld.key] = !!wrap.querySelector('input[type=checkbox]')?.checked;
      } else if (fld.type === 'number' || fld.type === 'integer') {
        const v = wrap.querySelector('input')?.value.trim() ?? '';
        if (v === '') { if (fld.required) return toast(`Заполните поле «${title}»`); continue; }
        const n = Number(v);
        if (Number.isNaN(n)) return toast(`Поле «${title}» должно быть числом`);
        answer[fld.key] = n;
      } else if (fld.type === 'multiselect') {
        const vals = [...wrap.querySelectorAll('input:checked')].map((x) => x.value);
        if (fld.required && !vals.length) return toast(`Выберите вариант в поле «${title}»`);
        if (vals.length || fld.required) answer[fld.key] = vals;
      } else {
        const v = wrap.querySelector('input,select')?.value ?? '';
        if (fld.required && !v.trim()) return toast(`Заполните поле «${title}»`);
        if (v !== '' || fld.required) answer[fld.key] = v;
      }
    }
    const btn = q('button[type=submit]', body);
    btn.disabled = true;
    try {
      await api.api(`/api/session/${f.sessionID}/form/${f.id}/reply`, { method: 'POST', body: { answer } });
      S.forms = S.forms.filter((x) => x.id !== f.id);
      renderAttention();
      if (S.forms.length) showForm(true); else closeSheet();
      toast('Ответ отправлен');
    } catch (err) {
      btn.disabled = false;
      if (err?.status === 401) return sessionExpired(err.message);
      toast(err?.message || 'Не удалось отправить форму');
    }
  });
  openSheet(f.title || 'Форма', body, 'form');
  updateWhen();
}

/* ---------- Привязка интерфейса ---------- */
function bindUI() {
  q('#btn-menu').innerHTML = ic('menu', 22);
  q('#btn-new').innerHTML = ic('plus', 22);
  q('#btn-diff-top').innerHTML = ic('diff', 19);
  q('#btn-refresh').innerHTML = ic('refresh', 19);
  q('#project-ico').innerHTML = ic('folder', 19);
  q('#project-chev').innerHTML = ic('chevDown', 16);
  q('#btn-attach').innerHTML = ic('clip', 20);
  q('#btn-send').innerHTML = ic('up', 20, 2.4);
  q('#btn-stop').innerHTML = ic('stop', 18);
  q('#btn-jump').innerHTML = ic('down', 18, 2.2);
  q('#sheet-close').innerHTML = ic('x', 20);

  q('#connect-form').addEventListener('submit', onConnectSubmit);
  q('#link').addEventListener('input', () => { syncLinkMode(); hideConnectError(); });
  q('#password').addEventListener('input', hideConnectError);

  q('#btn-menu').addEventListener('click', openDrawer);
  q('#scrim').addEventListener('click', closeDrawer);
  q('#btn-new').addEventListener('click', () => newChat());
  q('#btn-new-drawer').addEventListener('click', () => newChat());
  q('#btn-refresh').addEventListener('click', manualRefresh);
  q('#project-btn').addEventListener('click', showProjectSheet);

  q('#sessions').addEventListener('click', (e) => {
    const del = e.target.closest('[data-del]');
    if (del) return deleteSession(del.dataset.del, e);
    const row = e.target.closest('[data-sess]');
    if (row) openSession(row.dataset.sess);
  });
  q('#sessions').addEventListener('keydown', (e) => {
    if (e.key !== 'Enter' && e.key !== ' ') return;
    const row = e.target.closest('[data-sess]');
    if (row) { e.preventDefault(); openSession(row.dataset.sess); }
  });

  const msgs = q('#messages');
  msgs.addEventListener('scroll', onMessagesScroll, { passive: true });
  msgs.addEventListener('click', async (e) => {
    const copy = e.target.closest('[data-copy]');
    if (copy) {
      const code = copy.closest('.codeblock')?.querySelector('code');
      if (!code) return;
      const text = code.textContent || '';
      try {
        if (navigator.clipboard?.writeText) await navigator.clipboard.writeText(text);
        else {
          const tmp = document.createElement('textarea');
          tmp.value = text;
          document.body.appendChild(tmp);
          tmp.select();
          document.execCommand('copy');
          tmp.remove();
        }
        copy.textContent = 'Готово';
        setTimeout(() => { copy.textContent = 'Копировать'; }, 1300);
      } catch { toast('Не удалось скопировать'); }
      return;
    }
    const sug = e.target.closest('[data-suggest]');
    if (sug) {
      const ta = q('#input');
      ta.value = sug.dataset.suggest;
      autoGrow();
      renderComposer();
      ta.focus();
    }
  });
  msgs.addEventListener('toggle', (e) => {
    const d = e.target;
    if (d?.classList?.contains('reasoning')) {
      const rk = d.dataset.rk;
      if (!rk) return;
      if (d.open) S.openReasoning.add(rk); else S.openReasoning.delete(rk);
    }
  }, true);
  q('#btn-jump').addEventListener('click', () => scrollBottom(true));

  const ta = q('#input');
  ta.addEventListener('input', () => { autoGrow(); renderComposer(); });
  ta.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && !e.shiftKey && !COARSE && !e.isComposing) {
      e.preventDefault();
      sendMessage();
    }
  });
  q('#btn-send').addEventListener('click', sendMessage);
  q('#btn-stop').addEventListener('click', interrupt);
  q('#btn-attach').addEventListener('click', () => q('#file-input').click());
  q('#file-input').addEventListener('change', async (e) => {
    const files = [...(e.target.files || [])];
    e.target.value = '';
    if (files.length) await addFiles(files);
  });
  q('#attachments').addEventListener('click', (e) => {
    const b = e.target.closest('[data-att-rm]');
    if (!b) return;
    S.attachments.splice(Number(b.dataset.attRm), 1);
    renderAttachments();
    renderComposer();
  });
  q('#btn-agent').addEventListener('click', showAgentSheet);
  q('#btn-model').addEventListener('click', async () => {
    if (!S.models.length) { await loadLocationData(); renderChips(); }
    if (!S.models.length) showProviderSheet(); else showModelSheet();
  });
  q('#btn-diff-top').addEventListener('click', showDiff);
  q('#attention').addEventListener('click', (e) => {
    const b = e.target.closest('[data-attn]');
    if (!b) return;
    if (b.dataset.attn === 'perm') showPermission(true);
    if (b.dataset.attn === 'form') showForm(true);
  });
  q('#sheet-close').addEventListener('click', closeSheet);
  q('#sheet').addEventListener('click', (e) => { if (e.target === q('#sheet')) closeSheet(); });
  q('#btn-settings').addEventListener('click', showSettings);
  // Тап мимо поля ввода (по сообщениям, фону) убирает клавиатуру на телефоне.
  document.addEventListener('pointerdown', (e) => {
    const ae = document.activeElement;
    if (!ae || (ae.tagName !== 'TEXTAREA' && ae.tagName !== 'INPUT')) return;
    if (e.target.closest('.composer, .sheet-panel, .connect-card')) return;
    ae.blur();
  }, true);
  document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    if (!q('#sheet').classList.contains('hidden')) closeSheet();
    else if (q('#drawer').classList.contains('open')) closeDrawer();
  });
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden && S.online && S.sessionId) resync();
  });
}

init();




