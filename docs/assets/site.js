'use strict';

const chinese = document.documentElement.lang.startsWith('zh');
const label = (en, zh) => chinese ? zh : en;
const languageLink = document.querySelector('.lang');
languageLink.addEventListener('click', () => {
  const next = label('zh', 'en');
  languageLink.hash = location.hash;
  try {
    localStorage.setItem('holdquit.locale', next);
  } catch {
    languageLink.search = '?lang=' + next;
  }
});

const dialog = document.querySelector('dialog');
const video = dialog.querySelector('video');
const watch = document.querySelector('.watch');
watch.addEventListener('click', event => {
  if (!dialog.showModal || event.metaKey || event.ctrlKey || event.shiftKey) return;
  event.preventDefault();
  video.src = watch.href;
  dialog.showModal();
  video.play().catch(() => { /* Native controls remain available. */ });
});
dialog.querySelector('button').addEventListener('click', () => dialog.close());
dialog.addEventListener('click', event => {
  if (event.target === dialog) dialog.close();
});
dialog.addEventListener('close', () => {
  video.pause();
  video.removeAttribute('src');
  video.load();
});

const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const holdTime = 900;
const readout = document.querySelector('.readout');
const preview = document.querySelector('.sample-demo');
const still = preview.querySelector('img');
let selected = document.querySelector('.sample[aria-pressed="true"]');
let current;
let atlas;

function reset() {
  if (!current) return;
  cancelAnimationFrame(current.frame);
  clearTimeout(current.timeout);
  current.button.dataset.state = 'idle';
  current.status.textContent = current.hint;
  current = null;
}

// Each 7-column sheet has 25 hold frames followed by 19 finish frames.
function draw(run, index) {
  if (index === run.lastFrame) return;
  run.lastFrame = index;
  const x = (index % 7) * 360;
  const y = Math.floor(index / 7) * 360;
  run.context.clearRect(0, 0, 360, 360);
  run.context.drawImage(atlas, x, y, 360, 360, 0, 0, 360, 360);
}

function animate(run, now) {
  const elapsed = Math.max(0, now - run.start);
  if (run.cancelledAt !== undefined) {
    const remaining = 1 - (now - run.cancelledAt) / 180;
    draw(run, Math.max(0, Math.round(run.cancelFrame * remaining)));
    if (remaining <= 0) {
      run.timeout = setTimeout(reset, 240);
      return;
    }
  } else if (elapsed < holdTime) {
    const progress = elapsed / holdTime;
    draw(run, reduced.matches ? 0 : Math.round(progress * 24));
    run.status.textContent = Math.floor(progress * 100) + '%';
  } else {
    run.completed = true;
    run.status.textContent = label('Quit', '已退出');
    const finish = (elapsed - holdTime) / run.duration;
    if (reduced.matches || finish >= 1) {
      run.timeout = setTimeout(reset, 260);
      return;
    }
    draw(run, 25 + Math.floor(finish * 19));
  }
  run.frame = requestAnimationFrame(time => animate(run, time));
}

async function start(button, input) {
  reset();
  const status = button.querySelector('.status');
  const sample = button.classList.contains('store-demo') ? button : selected;
  const run = {
    button, input, status, hint: status.textContent,
    context: button.querySelector('canvas').getContext('2d'),
    duration: Number(sample.dataset.ms),
    start: performance.now()
  };
  current = run;
  status.textContent = label('Loading…', '加载中…');
  const src = sample.querySelector('img').src.replace('-still.webp', '.webp');
  if (!atlas || atlas.src !== src) {
    atlas = new Image();
    atlas.src = src;
  }
  try {
    await atlas.decode();
  } catch {
    if (current !== run) return;
    atlas = null;
    status.textContent = label('Try again', '请重试');
    run.timeout = setTimeout(reset, 1300);
    return;
  }
  if (current !== run) return;
  // A slow first download should still show the full hold and finish.
  run.start = performance.now();
  button.dataset.state = 'active';
  animate(run, performance.now());
}

function release(input) {
  const run = current;
  if (!run || run.input !== input || run.completed || run.cancelledAt !== undefined) return;
  const now = performance.now();
  if (run.lastFrame !== undefined && now - run.start >= holdTime) return;
  if (run.lastFrame === undefined) {
    reset();
    return;
  }
  run.cancelledAt = now;
  run.cancelFrame = run.lastFrame;
  run.status.textContent = label('Cancelled', '已取消');
}

function bindDemo(button) {
  button.addEventListener('pointerdown', event => {
    if (!event.isPrimary || event.button !== 0) return;
    button.setPointerCapture(event.pointerId);
    start(button, event.pointerId);
  });
  for (const type of ['pointerup', 'pointercancel', 'lostpointercapture']) {
    button.addEventListener(type, event => release(event.pointerId));
  }
  button.addEventListener('keydown', event => {
    if (event.key !== ' ' && event.key !== 'Enter') return;
    event.preventDefault();
    if (!event.repeat) start(button, event.key);
  });
  button.addEventListener('keyup', event => release(event.key));
  button.addEventListener('blur', () => {
    if (current?.button === button && typeof current.input === 'string') reset();
  });
  button.addEventListener('contextmenu', event => event.preventDefault());
}
document.querySelectorAll('.demo').forEach(bindDemo);
window.addEventListener('blur', reset);
document.addEventListener('visibilitychange', reset);

readout.textContent = selected.textContent.trim();
for (const sample of document.querySelectorAll('.sample')) {
  sample.addEventListener('click', () => {
    selected.setAttribute('aria-pressed', 'false');
    selected = sample;
    sample.setAttribute('aria-pressed', 'true');
    still.src = sample.querySelector('img').src;
    readout.textContent = sample.textContent.trim();
    if (preview.getBoundingClientRect().bottom < preview.clientHeight * 0.75) {
      preview.scrollIntoView({block: 'start'});
    }
    if (reduced.matches) reset();
    else start(preview, 'preview');
  });
}

const grid = document.querySelector('.store-grid');
const catalogURL = new URL(grid.dataset.catalog, location.href);

function storeCard({effect, author}) {
  if (!/^community\.[a-z0-9-]{1,70}$/.test(effect.id) || effect.schemaVersion !== 1) {
    throw new Error('Unsupported community effect');
  }
  const card = document.querySelector('#store-item').content.cloneNode(true);
  const name = chinese && effect.nameZh ? effect.nameZh : effect.name;
  card.querySelector('h3').textContent = name;
  card.querySelector('.store-title span').textContent = '@' + author;
  const button = card.querySelector('.store-demo');
  button.setAttribute('aria-label', label('Hold to preview ', '按住预览') + name);
  button.dataset.ms = Math.round(effect.burstDuration * 1000);
  button.querySelector('img').src = new URL(effect.id + '-still.webp', catalogURL);
  bindDemo(button);

  const open = card.querySelector('.open-app');
  open.href = 'holdquit://store/' + effect.id;
  open.setAttribute('aria-label', open.textContent + ' ' + name);
  const edit = card.querySelector('.edit-effect');
  edit.href = './editor/?effect=' + encodeURIComponent(effect.id);
  edit.setAttribute('aria-label', edit.textContent + ' ' + name);
  const download = card.querySelector('.download-json');
  const file = new Blob([JSON.stringify(effect, null, 2) + '\n'], {type: 'application/json'});
  download.href = URL.createObjectURL(file);
  download.download = effect.id + '.json';
  download.setAttribute('aria-label', label('Download JSON for ', '下载动画 JSON · ') + name);
  return card;
}

async function loadStore() {
  grid.setAttribute('aria-busy', 'true');
  try {
    const response = await fetch(catalogURL);
    if (!response.ok) throw new Error('Catalog unavailable');
    const catalog = await response.json();
    if (catalog.version !== 1 || !catalog.items?.length || catalog.items.length > 128) {
      throw new Error('Unsupported store catalog');
    }
    grid.replaceChildren(...catalog.items.map(storeCard));
  } catch {
    const retry = document.createElement('button');
    retry.className = 'action watch';
    retry.textContent = label('Reload store', '重新加载商店');
    retry.addEventListener('click', loadStore);
    grid.replaceChildren(retry);
  } finally {
    grid.setAttribute('aria-busy', 'false');
  }
}

loadStore();
