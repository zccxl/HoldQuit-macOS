import {kinds, sample} from './timeline.js';

const turn = 2 * Math.PI;
const top = -Math.PI / 2;
const clamp = v => Math.max(0, Math.min(1, v));
const hash = i => (Math.sin(i * 73 + 17) * 3971) % 1 / 2 + .5;
const point = (angle, radius) => [Math.cos(angle) * radius, Math.sin(angle) * radius];

export function preview(canvas, redraw) {
  const ctx = canvas.getContext('2d');
  function asset(path) {
    const image = new Image();
    image.onload = redraw;
    image.src = new URL(path, import.meta.url);
    return image;
  }
  const icon = asset('holdquit.png');
  const sprites = new Map();

  function preset(style, holding, p) {
    if (!sprites.has(style)) {
      if (sprites.size >= 2) sprites.delete(sprites.keys().next().value);
      sprites.set(style, asset('fx/' + style + '.webp'));
    }
    const image = sprites.get(style);
    if (!image.naturalWidth) return;
    const frame = holding ? Math.round(p * 24) : 25 + Math.min(18, Math.floor(p * 19));
    ctx.drawImage(image, frame % 7 * 360, Math.floor(frame / 7) * 360, 360, 360, -196, -196, 392, 392);
  }

  function arc(radius, width, color, start = 0, end = turn) {
    ctx.beginPath();
    ctx.arc(0, 0, radius, start, end);
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.stroke();
  }

  function line(a, b, width, color) {
    ctx.beginPath();
    ctx.moveTo(...a);
    ctx.lineTo(...b);
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.stroke();
  }

  function light(x, y, radius, color, amount) {
    if (amount <= 0) return;
    ctx.save();
    ctx.globalAlpha *= clamp(amount);
    ctx.globalCompositeOperation = 'lighter';
    const halo = ctx.createRadialGradient(x, y, 0, x, y, radius);
    halo.addColorStop(0, color);
    halo.addColorStop(.3, color + '55');
    halo.addColorStop(1, color + '00');
    ctx.fillStyle = halo;
    ctx.fillRect(x - radius, y - radius, radius * 2, radius * 2);
    ctx.restore();
  }

  function fragment(p) {
    if (!icon.naturalWidth || p >= 1) return;
    const tile = icon.naturalWidth / 8;
    ctx.globalAlpha *= 1 - p * p;
    for (let i = 0; i < 64; i++) {
      const x = i % 8, y = Math.floor(i / 8);
      const distance = 13 + p * (10 + hash(i) * 18);
      ctx.save();
      ctx.translate((x - 3.5) * distance, (y - 3.5) * distance + p * p * 55);
      ctx.rotate((hash(i) - .5) * p * turn);
      ctx.drawImage(icon, x * tile, y * tile, tile, tile, -6.5, -6.5, 13, 13);
      ctx.restore();
    }
  }

  function draw(layer, effect, holding, time) {
    const base = kinds[layer.type];
    const color = effect.color ?? '#8F80FF';
    const glow = effect.intensity ?? 1;
    const speed = effect.speed ?? 1;
    const count = layer.count ?? base.count;
    const values = {};
    for (const track of layer.tracks ?? []) values[track.property] = sample(track.frames, time);
    const p = values.progress ?? time;
    const radius = (values.radius ?? layer.radius ?? base.radius) * 100;
    const width = (values.width ?? layer.width ?? base.width) * 100;
    const lerp = pair => pair ? pair[0] + (pair[1] - pair[0]) * p : 1;
    if (!holding && !['icon', 'preset', 'shatter'].includes(layer.type)) ctx.globalAlpha *= clamp((1 - time) / .32);
    switch (layer.type) {
      case 'preset':
        preset(layer.style, holding, p);
        break;
      case 'icon': {
        const size = (values.scale ?? lerp(layer.scale)) * 110;
        ctx.globalAlpha *= values.opacity ?? lerp(layer.opacity);
        light(0, 0, 120, color, (.1 + .3 * p) * glow);
        if (icon.naturalWidth && size > 0) ctx.drawImage(icon, -size / 2, -size / 2, size, size);
        break;
      }
      case 'glow':
        light(0, 0, radius, color, (holding ? p : 1 - p) * glow);
        break;
      case 'progressRing': {
        arc(radius, width, '#ffffff25');
        if (!p) break;
        const angle = top + p * turn;
        const [x, y] = point(angle, radius);
        ctx.shadowColor = color;
        ctx.shadowBlur = glow * 14;
        arc(radius, width, color, top, angle);
        light(x, y, 32, color, glow);
        light(x, y, 8, '#ffffff', 1);
        break;
      }
      case 'progressBar':
        line([-78, 78], [78, 78], width + 4, '#ffffff24');
        if (p) {
          line([-78, 78], [156 * p - 78, 78], width, color);
          light(156 * p - 78, 78, 20, color, glow);
        }
        break;
      case 'orbits':
        for (let i = 0; i < count; i++) {
          const angle = top + turn * (i / count + p * .7 * speed);
          const r = radius + 6 * Math.sin(2 * angle);
          const [x, y] = point(angle, r);
          const from = angle - .6 - p * .8;
          const gradient = ctx.createLinearGradient(...point(from, r), x, y);
          gradient.addColorStop(0, color + '00');
          gradient.addColorStop(1, color);
          arc(r, 2, gradient, from, angle);
          light(x, y, 21, color, glow);
          light(x, y, 8, '#ffffff', 1);
        }
        break;
      case 'segments':
        for (let i = 0; i < count; i++) {
          const angle = top + turn * i / count;
          const lit = i + 1 <= p * count;
          const length = lit ? 14 + 8 * Math.sin(5 * angle + p * 10 * speed) : 10;
          const a = point(angle, radius);
          if (lit) light(...a, 24, color, .6 * glow);
          line(a, point(angle, radius + length), width, lit ? color : '#ffffff30');
        }
        break;
      case 'wave':
        for (let i = 0; i < count; i++) {
          const v = clamp((p - i * .13) * speed);
          if (!v || v >= 1) continue;
          ctx.save();
          ctx.globalAlpha *= clamp(1 - v * 1.3);
          arc(20 + 148 * v * (2 - v), 5 * (1 - v), color);
          ctx.restore();
        }
        break;
      case 'sparks':
        for (let i = 0; i < count; i++) {
          const angle = i * 2.4 + hash(i) * .12;
          if (holding) {
            const age = (hash(i) + time * speed * 1.8) % 1;
            light(...point(angle, 62 + age * 75), 4, color, p * (1 - age) * glow);
          } else {
            const v = 1 - (1 - p) ** (3 * speed);
            const r = 19 + v * (43 + hash(i) * 104);
            ctx.save();
            ctx.globalAlpha *= clamp((.9 - p) * 1.2) * Math.min(1, glow);
            line(point(angle, r - 2 - 14 * Math.sin(Math.PI * v)), point(angle, r), 1.7, i % 3 ? color : '#ffffff');
            light(...point(angle, r), 10, color, glow);
            ctx.restore();
          }
        }
        break;
      case 'shatter':
        fragment(p);
        break;
    }
  }

  return (effect, phase, time) => {
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    ctx.translate(canvas.width / 2, canvas.height / 2);
    ctx.scale(canvas.width / 390, canvas.width / 390);
    ctx.lineCap = 'round';
    for (const layer of effect[phase]) {
      ctx.save();
      draw(layer, effect, phase === 'hold', time);
      ctx.restore();
    }
  };
}
