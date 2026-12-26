import {bodies, curves, framesFor, kinds, properties, ranges, sample, serialize, styles, valid} from './timeline.js';
import {preview} from './preview.js';
import {editorTemplates} from './editor-templates.js';

const $ = id => document.getElementById(id);
const zh = document.documentElement.lang.startsWith('zh');
const t = (en, cn) => zh ? cn : en;
const titles = {
  icon: t('App icon', '应用图标'), preset: t('Preset', '内置预设'), progressRing: t('Progress ring', '环形进度'),
  segments: t('Segments', '分段刻度'), progressBar: t('Progress bar', '横向进度条'), orbits: t('Orbits', '旋转光轨'),
  glow: t('Glow', '光晕'), sparks: t('Sparks', '火花粒子'), wave: t('Waves', '冲击波'), shatter: t('Shatter', '图标碎裂'),
  progress: t('Progress', '动画进度'), scale: t('Scale', '缩放'), opacity: t('Opacity', '透明度'),
  radius: t('Radius', '半径'), width: t('Width', '线宽'), count: t('Count', '数量'),
  linear: t('Linear', '线性'), easeIn: t('Ease in', '缓入'), easeOut: t('Ease out', '缓出'),
  easeInOut: t('Ease in/out', '缓入缓出'), step: t('Step', '阶跃'),
  intensity: t('Glow', '光效强度'), speed: t('Speed', '动效速度'), burstDuration: t('Finish duration', '收尾时长')
};
const styleNames = zh ? ['碎裂', '斩击', '黑洞', '跃迁', '雷击', '燃烧', '消散', '关机', '充能', '过载', '灌注', '锁定', '引信', '像素'] :
  ['Shatter', 'Slash', 'Black Hole', 'Warp', 'Lightning', 'Burn', 'Dust', 'CRT', 'Charge', 'Overload', 'Flood', 'Lock-on', 'Fuse', 'Pixel'];
const icons = {icon: '▣', preset: '✦', progressRing: '◔', segments: '◌', progressBar: '▬',
  orbits: '◎', glow: '☼', sparks: '✳', wave: '◉', shatter: '✧'};
const templates = new Map(editorTemplates.map(item => [item.id, item]));
const draftKey = 'holdquit.editor.v1';
const query = new URLSearchParams(location.search);
const makeID = () => 'local.' + crypto.randomUUID();
const round = n => Math.round(n * 1000) / 1000;
let effect, phase, selected, property, time;
let animation = 0;
let playing = null;
let draftInUse = false;
let requestedID = query.get('effect');
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
const current = () => effect[phase][selected];
const frames = () => framesFor(current(), property);
const frameIndex = list => list.findIndex(frame => Math.abs(frame.time - time) < .0001);
const displayName = value => zh ? value.nameZh ?? value.name : value.name;
const draw = preview($('screen'), refreshPreview);

function status(message, error = false) {
  $('status').textContent = message;
  $('status').classList.toggle('error', error);
}
function save() {
  requestedID = null;
  draftInUse = true;
  if (!valid(effect)) {
    status(t('Check the name and file size (64 KiB max).', '请检查名称和文件大小（上限 64 KiB）。'), true);
    return false;
  }
  try {
    localStorage.setItem(draftKey, JSON.stringify(effect));
    status(t('Saved in this browser', '已保存到此浏览器'));
  } catch {
    status(t('Download to keep your work.', '请下载文件保存作品。'));
  }
  return true;
}

function options(select, keys, value, labels = titles) {
  select.replaceChildren(...keys.map(key => new Option(labels[key], key)));
  select.value = value;
}
function action(title, handler) {
  const button = document.createElement('button');
  button.textContent = title;
  button.onclick = handler;
  return button;
}
function field(parent, title) {
  const label = document.createElement('label');
  label.className = 'field';
  label.textContent = title;
  parent.append(label);
  return label;
}
function slider(parent, title, value, [min, max], step, change, unit = '') {
  const label = field(parent, title);
  const input = document.createElement('input');
  const output = document.createElement('output');
  Object.assign(input, {type: 'range', min, max, step, value});
  input.setAttribute('aria-label', title);
  output.value = round(value) + unit;
  input.oninput = () => {
    output.value = input.value + unit;
    change(input.valueAsNumber);
  };
  label.append(output, input);
}
function hint(parent, message) {
  const p = document.createElement('p');
  p.className = 'hint';
  p.textContent = message;
  parent.append(p);
}

function refreshPreview() {
  if (!effect) return;
  const part = playing?.part ?? phase;
  const progress = playing?.progress ?? time;
  $('screen').classList.toggle('has-preset', effect[part].some(layer => layer.type === 'preset'));
  draw(effect, part, progress);
  $('clock').textContent = $(part).textContent + '  ·  ' + Math.round(progress * 100) + '%';
}
function stop() {
  cancelAnimationFrame(animation);
  playing = null;
  $('play').textContent = t('▶  Play effect', '▶  播放动画');
}
function play() {
  if (playing) {
    stop();
    refreshPreview();
    return;
  }
  const started = performance.now();
  $('play').textContent = t('■  Stop', '■  停止');
  function step(now) {
    const elapsed = (now - started) / 1000;
    const hold = .85;
    if (elapsed >= hold + effect.burstDuration) {
      stop();
      refreshPreview();
      return;
    }
    playing = elapsed < hold ? {part: 'hold', progress: elapsed / hold} :
      {part: 'burst', progress: (elapsed - hold) / effect.burstDuration};
    refreshPreview();
    animation = requestAnimationFrame(step);
  }
  step(started);
}
$('play').onclick = play;

function renderGlobal() {
  $('name').value = displayName(effect);
  $('auto').disabled = !effect.color;
  $('color').value = effect.color ?? '#8f80ff';
  $('adjustments').replaceChildren();
  for (const [key, limits, unit] of [['intensity', [0, 2], '×'], ['speed', [.25, 3], '×'], ['burstDuration', [.1, 1.5], ' s']]) {
    slider($('adjustments'), titles[key], effect[key] ?? 1, limits, .05, value => {
      effect[key] = value;
      save();
      refreshPreview();
    }, unit);
  }
}

function allowed(index) {
  const hasBody = effect[phase].some((layer, i) => i !== index && bodies.includes(layer.type));
  return Object.keys(kinds).filter(kind => {
    if (phase === 'hold' && ['wave', 'shatter'].includes(kind)) return false;
    return bodies.includes(kind) ? !hasBody : phase === 'burst' || hasBody;
  });
}

function renderLayers() {
  const layers = effect[phase];
  const layer = current();
  for (const part of ['hold', 'burst']) $(part).setAttribute('aria-pressed', phase === part);
  $('count').textContent = layers.length + ' / 8';
  $('layers').replaceChildren(...layers.map((item, i) => {
    const button = action(titles[item.type], () => selectLayer(i));
    button.setAttribute('aria-pressed', selected === i);
    button.dataset.icon = icons[item.type];
    if (item.tracks?.length) button.className = 'tracked';
    return button;
  }));
  options($('add'), allowed(-1), '');
  $('add').disabled = layers.length >= 8;
  $('up').disabled = selected === 0;
  $('down').disabled = selected === layers.length - 1;
  $('remove').disabled = layers.length === 1 || (phase === 'hold' && bodies.includes(layer.type));
  options($('type'), allowed(selected), layer.type);
  const panel = $('parameters');
  panel.replaceChildren();
  if (layer.type === 'preset') {
    const style = document.createElement('select');
    options(style, styles, layer.style, Object.fromEntries(styles.map((key, i) => [key, styleNames[i]])));
    style.onchange = () => {
      layer.style = style.value;
      save();
      refreshPreview();
    };
    field(panel, t('Style', '样式')).append(style);
  }
  const defaults = kinds[layer.type];
  for (const key of ['radius', 'width', 'count']) {
    if (!(key in defaults) || layer.tracks?.some(track => track.property === key)) continue;
    const step = {radius: .01, width: .005, count: 1}[key];
    slider(panel, titles[key], layer[key] ?? defaults[key], ranges[key] ?? defaults.limits, step, value => {
      layer[key] = value;
      save();
      if (property === key) renderFrame();
      renderCurve();
      refreshPreview();
    });
  }
  options($('property'), properties(layer.type), property);
}

function renderCurve() {
  const canvas = $('curve');
  const width = canvas.clientWidth, height = canvas.clientHeight;
  const ratio = Math.min(3, devicePixelRatio);
  canvas.width = width * ratio;
  canvas.height = height * ratio;
  const ctx = canvas.getContext('2d');
  ctx.scale(ratio, ratio);
  const [min, max] = ranges[property];
  const list = frames();
  const y = value => 10 + (height - 20) * (1 - (value - min) / (max - min));
  ctx.lineWidth = 1;
  ctx.strokeStyle = '#e9e7f1';
  ctx.beginPath();
  for (let i = 0; i <= 4; i++) {
    const x = i * width / 4;
    ctx.moveTo(x, 0);
    ctx.lineTo(x, height);
    ctx.moveTo(0, i * height / 4);
    ctx.lineTo(width, i * height / 4);
  }
  ctx.stroke();
  ctx.beginPath();
  ctx.moveTo(0, y(list[0].value));
  for (let i = 1; i <= width; i++) ctx.lineTo(i, y(sample(list, i / width)));
  ctx.strokeStyle = '#6945ee';
  ctx.lineWidth = 2.5;
  ctx.stroke();
  ctx.lineTo(width, height);
  ctx.lineTo(0, height);
  ctx.fillStyle = '#7044ec10';
  ctx.fill();
  ctx.fillStyle = '#6a5ca1';
  ctx.fillRect(width * time, 0, 1, height);
  $('markers').replaceChildren(...list.map((frame, i) => {
    const button = action('', () => scrub(frame.time));
    button.style.left = frame.time * 100 + '%';
    button.style.top = y(frame.value) + 'px';
    button.setAttribute('aria-pressed', i === frameIndex(list));
    button.title = titles[property] + ' · ' + round(frame.time * 100) + '% · ' + round(frame.value);
    button.setAttribute('aria-label', button.title);
    return button;
  }));
  $('scrub').value = time * 100;
  $('key').disabled = list.length >= 12 || list.some(frame => Math.abs(frame.time - time) < .00999);
  $('reset').disabled = !current().tracks?.some(track => track.property === property);
}

function setFrames(list, redraw = true) {
  const layer = current();
  const tracks = (layer.tracks ?? []).filter(track => track.property !== property);
  if (list) tracks.push({property, frames: list});
  if (tracks.length) layer.tracks = tracks;
  else delete layer.tracks;
  save();
  stop();
  renderCurve();
  renderLayers();
  refreshPreview();
  if (redraw) renderFrame();
}

function renderFrame() {
  const panel = $('frame');
  panel.replaceChildren();
  const list = frames();
  const i = frameIndex(list);
  if (i < 0) {
    hint(panel, t('Choose a diamond to edit its value, or add a keyframe at the playhead.',
      '点菱形修改数值，或在当前时间添加关键帧。'));
    return;
  }
  const frame = list[i];
  slider(panel, titles[property], frame.value, ranges[property], property === 'width' ? .001 : .01, value => {
    frame.value = value;
    setFrames(list, false);
  });
  if (i < list.length - 1) {
    const select = document.createElement('select');
    options(select, Object.keys(curves), frame.easing);
    select.onchange = () => {
      frame.easing = select.value;
      setFrames(list, false);
    };
    field(panel, t('Easing to next frame', '到下一帧的缓动')).append(select);
  }
  if (i > 0 && i < list.length - 1) {
    const low = Math.ceil((list[i - 1].time + .00999) * 100);
    const high = Math.floor((list[i + 1].time - .00999) * 100);
    if (low < high) {
      slider(panel, t('Time', '时间'), round(frame.time * 100), [low, high], 1, value => {
        frame.time = time = value / 100;
        setFrames(list, false);
      }, '%');
    }
    const remove = action(t('Remove keyframe', '删除关键帧'), () => {
      list.splice(i, 1);
      setFrames(list);
    });
    remove.id = 'delete';
    panel.append(remove);
  }
}

function scrub(value) {
  stop();
  time = value;
  renderCurve();
  renderFrame();
  refreshPreview();
}
function selectLayer(index, keepProperty = false) {
  selected = index;
  if (!keepProperty) property = current().tracks?.[0]?.property ?? properties(current().type)[0];
  renderLayers();
  scrub(time);
}
function selectPhase(next) {
  phase = next;
  time = phase === 'hold' ? .65 : .19;
  selectLayer(Math.max(0, effect[phase].findIndex(layer => bodies.includes(layer.type))));
}
function move(delta) {
  const layers = effect[phase];
  const next = selected + delta;
  if (!layers[next]) return;
  [layers[selected], layers[next]] = [layers[next], layers[selected]];
  selectLayer(next, true);
  save();
}
function changeType(type, add) {
  if (!allowed(add ? -1 : selected).includes(type)) return;
  const layer = {type};
  if (type === 'preset') layer.style = 'charge';
  if (type === 'icon' && phase === 'burst') Object.assign(layer, {scale: [1, .02], opacity: [1, 0]});
  const layers = effect[phase];
  if (add) layers.push(layer);
  else layers[selected] = layer;
  selectLayer(add ? layers.length - 1 : selected);
  save();
}

$('hold').onclick = () => selectPhase('hold');
$('burst').onclick = () => selectPhase('burst');
$('up').onclick = () => move(-1);
$('down').onclick = () => move(1);
$('remove').onclick = () => {
  effect[phase].splice(selected, 1);
  selectLayer(Math.min(selected, effect[phase].length - 1));
  save();
};
$('type').onchange = event => changeType(event.target.value, false);
$('add').onchange = event => changeType(event.target.value, true);
$('property').onchange = event => {
  property = event.target.value;
  scrub(time);
};
$('key').onclick = () => {
  const list = frames();
  const index = list.findIndex(frame => frame.time > time);
  list.splice(index, 0, {time, value: round(sample(list, time)), easing: 'linear'});
  setFrames(list);
};
$('reset').onclick = () => setFrames(null);
$('scrub').oninput = event => scrub(event.target.valueAsNumber / 100);
const plot = document.querySelector('.plot');
function seek(event) {
  const rect = plot.getBoundingClientRect();
  scrub(Math.max(0, Math.min(1, Math.round((event.clientX - rect.left) * 100 / rect.width) / 100)));
}
plot.onpointerdown = event => {
  if (event.target.closest('button')) return;
  plot.setPointerCapture(event.pointerId);
  seek(event);
};
plot.onpointermove = event => {
  if (plot.hasPointerCapture(event.pointerId)) seek(event);
};
$('name').oninput = event => {
  effect.name = event.target.value;
  delete effect.nameZh;
  save();
};
$('color').oninput = event => {
  effect.color = event.target.value;
  $('auto').disabled = false;
  save();
  refreshPreview();
};
$('auto').onclick = () => {
  delete effect.color;
  renderGlobal();
  refreshPreview();
  save();
};

function load(value, copy = false) {
  effect = structuredClone(value);
  if (copy) effect.id = makeID();
  renderGlobal();
  selectPhase('hold');
}
function replace(value, fromTemplate = false) {
  if (draftInUse && !confirm(t('Replace the current draft? Download it first to keep a copy.',
    '替换当前草稿？如需保留，请先下载。'))) return;
  load(value, true);
  if (save() && fromTemplate) {
    draftInUse = false;
    if (!reducedMotion.matches) play();
  }
  query.delete('effect');
  history.replaceState(null, '', location.pathname + (query.size ? '?' + query : ''));
}
$('template').onchange = event => {
  const template = templates.get(event.target.value);
  event.target.value = '';
  if (template) replace(template, true);
};
$('import').onclick = () => $('file').click();
$('file').onchange = async event => {
  const file = event.target.files[0];
  if (!file) return;
  event.target.value = '';
  try {
    if (file.size > 65536) throw new Error();
    const value = JSON.parse(await file.text());
    if (!valid(value)) throw new Error();
    replace(value);
  } catch {
    status(t('Invalid effect. Import a HoldQuit JSON file up to 64 KiB.', '请导入有效的 HoldQuit JSON 文件，最大 64 KiB。'), true);
  }
};
$('download').onclick = () => {
  if (!save()) return;
  const url = URL.createObjectURL(new Blob([serialize(effect)], {type: 'application/json'}));
  const link = document.createElement('a');
  link.href = url;
  link.download = effect.id + '.json';
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 30000);
};
$('copy').onclick = async () => {
  if (!save()) return;
  try {
    await navigator.clipboard.writeText(serialize(effect));
    status(t('JSON copied', '已复制 JSON'));
  } catch {
    status(t('Clipboard unavailable. Download JSON instead.', '无法使用剪贴板，请下载 JSON。'), true);
  }
};
$('language').onclick = event => {
  const locale = zh ? 'en' : 'zh';
  try { localStorage.setItem('holdquit.locale', locale); } catch {}
  const url = new URL(event.currentTarget.href);
  url.search = location.search;
  url.searchParams.set('lang', locale);
  event.currentTarget.href = url;
};

let draft;
try {
  const value = JSON.parse(localStorage.getItem(draftKey));
  if (valid(value)) draft = value;
} catch {}
function addGroup(label, effects) {
  const group = document.createElement('optgroup');
  group.label = label;
  for (const item of effects) group.append(new Option(displayName(item), item.id));
  $('template').append(group);
}

addGroup(t('Editor templates', '编辑器模板'), editorTemplates);
load(draft ?? templates.get('pulse'), !draft);
draftInUse = Boolean(draft);
new ResizeObserver(renderCurve).observe(plot);

const builtIn = templates.get(requestedID);
if (builtIn) replace(builtIn, true);
try {
  const response = await fetch(new URL('../community/catalog.json', import.meta.url));
  if (!response.ok) throw new Error();
  const catalog = await response.json();
  const community = [];
  for (const {effect: item} of catalog.items) {
    if (!valid(item) || templates.has(item.id)) continue;
    templates.set(item.id, item);
    community.push(item);
  }
  if (community.length) addGroup(t('Community Store', '动画商店'), community);
  const requested = community.find(item => item.id === requestedID);
  if (requested) replace(requested, true);
} catch {
  status(t('Community templates unavailable.', '暂时无法加载社区模板。'), true);
}
