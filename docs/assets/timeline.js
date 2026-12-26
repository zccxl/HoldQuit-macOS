// The same units, limits and interpolation as EffectManifest and Timeline.swift.
export const styles = ['shatter', 'slash', 'hole', 'warp', 'lightning', 'burn', 'dust', 'crt',
  'charge', 'overload', 'flood', 'lock', 'fuse', 'pixel'];
export const kinds = {
  icon: {}, preset: {}, progressRing: {radius: .8, width: .04},
  segments: {radius: .8, width: .047, count: 32, limits: [4, 64]},
  progressBar: {width: .07}, orbits: {radius: .98, count: 3, limits: [1, 12]},
  glow: {radius: 1.2}, sparks: {count: 48, limits: [1, 160]},
  wave: {count: 3, limits: [1, 6]}, shatter: {}
};
export const bodies = ['icon', 'preset', 'shatter'];
export const ranges = {progress: [0, 1], scale: [0, 1.5], opacity: [0, 1], radius: [.1, 1.5], width: [.005, .25]};
export const curves = {
  linear: t => t, easeIn: t => t * t, easeOut: t => t * (2 - t),
  easeInOut: t => t * t * (3 - 2 * t), step: t => t < 1 ? 0 : 1
};

export function properties(type) {
  if (type === 'icon') return ['scale', 'opacity', 'progress'];
  return ['progress', ...['radius', 'width'].filter(key => key in kinds[type])];
}

export function framesFor(layer, property) {
  const track = layer.tracks?.find(item => item.property === property);
  if (track) return track.frames;
  const base = layer[property] ?? kinds[layer.type][property] ?? 1;
  const values = property === 'progress' ? [0, 1] : Array.isArray(base) ? base : [base, base];
  return values.map((value, time) => ({time, value, easing: 'linear'}));
}

export function sample(frames, time) {
  for (let i = 1; i < frames.length; i++) {
    const right = frames[i];
    if (time >= right.time) continue;
    const left = frames[i - 1];
    const ratio = (time - left.time) / (right.time - left.time);
    return left.value + (right.value - left.value) * curves[left.easing](ratio);
  }
  return frames.at(-1).value;
}

const inRange = (x, [min, max]) => Number.isFinite(x) && x >= min && x <= max;
const bytes = text => new TextEncoder().encode(text).length;
function validName(name) {
  if (typeof name !== 'string' || !name.trim() || bytes(name) > 200 || /[\p{Cc}\p{Cf}\p{Cs}]/u.test(name)) return false;
  const characters = Intl.Segmenter ? new Intl.Segmenter().segment(name) : name;
  return Array.from(characters).length <= 40;
}

function validLayer(layer, holding) {
  if (!layer || typeof layer.type !== 'string' || !Object.hasOwn(kinds, layer.type)) return false;
  const type = layer.type;
  const rules = kinds[type];
  if (holding && ['wave', 'shatter'].includes(type)) return false;
  if (type === 'preset' ? !styles.includes(layer.style) : layer.style != null) return false;
  if (layer.count != null && (!rules.limits || !Number.isInteger(layer.count) || !inRange(layer.count, rules.limits))) return false;
  for (const key of ['radius', 'width']) {
    if (layer[key] != null && (!(key in rules) || !inRange(layer[key], ranges[key]))) return false;
  }
  for (const key of ['scale', 'opacity']) {
    const pair = layer[key];
    if (pair != null && (type !== 'icon' || !Array.isArray(pair) || pair.length !== 2 ||
        !pair.every(value => inRange(value, ranges[key])))) return false;
  }
  if (layer.tracks == null) return true;
  if (!Array.isArray(layer.tracks)) return false;
  const available = new Set(properties(type));
  return layer.tracks.every(track => {
    if (!track || !available.delete(track.property)) return false;
    const frames = track.frames;
    return Array.isArray(frames) && inRange(frames.length, [2, 12]) &&
      frames[0]?.time === 0 && frames.at(-1)?.time === 1 &&
      frames.every((frame, i) => frame && inRange(frame.time, [0, 1]) &&
        (!i || Math.fround(frame.time) - Math.fround(frames[i - 1].time) >= Math.fround(.00999)) &&
        inRange(frame.value, ranges[track.property]) &&
        typeof frame.easing === 'string' && Object.hasOwn(curves, frame.easing));
  });
}

export function valid(effect) {
  if (!effect || effect.schemaVersion !== 1 || typeof effect.id !== 'string' ||
      !/^[a-zA-Z][a-zA-Z0-9._-]{0,79}$/.test(effect.id) || !validName(effect.name) ||
      (effect.nameZh != null && !validName(effect.nameZh)) ||
      (effect.color != null && (typeof effect.color !== 'string' || !/^#[0-9a-fA-F]{6}$/.test(effect.color))) ||
      !inRange(effect.burstDuration, [.1, 1.5]) || !inRange(effect.speed ?? 1, [.25, 3]) ||
      !inRange(effect.intensity ?? 1, [0, 2])) return false;
  for (const phase of ['hold', 'burst']) {
    const list = effect[phase];
    if (!Array.isArray(list) || !inRange(list.length, [1, 8]) ||
        !list.every(layer => validLayer(layer, phase === 'hold'))) return false;
    const count = list.filter(layer => bodies.includes(layer.type)).length;
    if (count > 1 || (phase === 'hold' && !count)) return false;
  }
  return bytes(JSON.stringify(effect)) <= 65536;
}

export function serialize(effect) {
  const pretty = JSON.stringify(effect, null, 2);
  return bytes(pretty) <= 65536 ? pretty : JSON.stringify(effect);
}
