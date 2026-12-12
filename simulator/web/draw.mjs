export const WORLD_WIDTH = 960;
export const WORLD_HEIGHT = 570;

function shape(ctx, points, fill, stroke, width = 1) {
  ctx.beginPath();
  ctx.moveTo(...points[0]);
  for (const point of points.slice(1)) ctx.lineTo(...point);
  if (fill) {
    ctx.closePath();
    ctx.fillStyle = fill;
    ctx.fill();
  }
  if (stroke) {
    ctx.strokeStyle = stroke;
    ctx.lineWidth = width;
    ctx.stroke();
  }
}

function line(ctx, points, color, width = 1) {
  shape(ctx, points, null, color, width);
}

function oval(ctx, x, y, rx, ry, fill, rotation = 0) {
  ctx.beginPath();
  ctx.ellipse(x, y, rx, ry, rotation, 0, Math.PI * 2);
  ctx.fillStyle = fill;
  ctx.fill();
}

function rounded(ctx, x, y, width, height, radius, fill) {
  ctx.beginPath();
  ctx.roundRect(x, y, width, height, radius);
  ctx.fillStyle = fill;
  ctx.fill();
}

function linear(ctx, y1, y2, from, to) {
  const gradient = ctx.createLinearGradient(0, y1, 0, y2);
  gradient.addColorStop(0, from);
  gradient.addColorStop(1, to);
  return gradient;
}

// The glasshouse is drawn from the central aisle. Its end wall and
// successive roof frames share a vanishing point at (480, 262).
function architecture(ctx, { light, temperature }) {
  const day = Math.min(1, light / 6400);
  const warm = temperature / 60;
  ctx.fillStyle = linear(ctx, 0, 315,
    `hsl(${210 - warm * 28} 39% ${37 + 31 * day}%)`, day < .35 ? '#bfcfcf' : '#fff3cb');
  ctx.fillRect(0, 0, 960, 570);
  const halo = ctx.createRadialGradient(719, 100, 13, 719, 100, 176);
  halo.addColorStop(0, '#fffada');
  halo.addColorStop(1, '#ffefa400');
  ctx.globalAlpha = day;
  ctx.fillStyle = halo;
  ctx.fillRect(530, 0, 400, 294);
  oval(ctx, 719, 100, 33, 33, '#fffde0');
  ctx.globalAlpha = 1;
  for (const [x, y, s] of [[110, 92, 1], [384, 132, .75], [797, 139, .84], [519, 56, .48]]) {
    for (let i = 0; i < 8; i++) oval(ctx, x + (i - 4) * 30 * s, y - Math.sin(i * .48) * 13,
      51 * s, (10 + Math.sin(i * .48) * 14) * s, '#fffce821');
  }
  for (let k = 0; k < 3; k++) {
    const ridge = [[0, 360]];
    for (let x = 0; x <= 960; x += 8) {
      const y = 182 + k * 39 + 25 * Math.sin(x * .014 + 2 * k) +
        14 * Math.cos(x * .027 + k) + Math.cos(x * .11) * 3;
      ridge.push([x, y]);
    }
    shape(ctx, [...ridge, [960, 360]], ['#98b8ad', '#759d88', '#527e65'][k]);
  }
  for (let i = 0; i < 58; i++) {
    const x = i * 17 + 17 * Math.cos(i);
    const h = 41 + 54 * (.5 + .5 * Math.sin(i * 1.23));
    oval(ctx, x, 294 - h / 2, 7 + i % 8, h / 2, i % 3 ? '#426e5c' : '#345e50');
  }
  ctx.fillStyle = '#c0dbcc47';
  ctx.fillRect(0, 0, 960, 344);
  ctx.fillStyle = linear(ctx, 330, 570, '#8d9b85', '#c4bd9f');
  ctx.fillRect(0, 330, 960, 240);
  for (const y of [342, 358, 381, 416, 468, 548]) line(ctx, [[0, y], [960, y]], '#666f5c', 2);
  for (const x of [34, 189, 333, 480, 627, 771, 926]) {
    line(ctx, [[480 + (x - 480) * .22, 330], [x, 570]], '#70765f', 2);
  }
  for (let i = 0; i < 550; i++) {
    const x = (i * 133.71) % 960, y = 331 + (i * 41.2) % 240;
    line(ctx, [[x, y], [x + 1 + i % 6, y]], i % 2 ? '#fffdde48' : '#23382730');
  }
  const frame = (points, width = 5) => {
    line(ctx, points, '#294e44', width);
    line(ctx, points.map(([x, y]) => [x + 1, y - width * .25]), '#9bb6a3', width * .21);
  };
  for (const x of [204, 273, 342, 411, 480, 549, 618, 687, 756]) {
    const y = 59 + .39 * Math.abs(x - 480);
    frame([[x, y], [x, 330]], 4);
    frame([[x, y], [480 + (x - 480) * 2.9, 262 + (y - 262) * 2.9]], 5);
  }
  for (const y of [167, 236, 309, 330]) {
    frame([[0, 262 + (y - 262) * 1.74], [204, y], [756, y], [960, 262 + (y - 262) * 1.74]], 5);
  }
  for (const scale of [1, 1.29, 1.72, 2.3]) {
    const x = 480 - 276 * scale, y = 262 - 95 * scale, floor = 262 + 68 * scale;
    frame([[x, floor], [x, y], [480, 262 - 203 * scale], [960 - x, y], [960 - x, floor]], 8 * scale);
    frame([[x, y], [960 - x, y]], scale * 4);
    for (const side of [1, -1]) {
      const post = 480 - 276 * scale * side;
      frame([[post, y + 50 * scale], [post + 83 * scale * side, y - 32 * scale]], 4 * scale);
    }
  }
  // Sliding doors, glass reflections and cast shadows.
  shape(ctx, [[431, 197], [529, 197], [529, 329], [431, 329]], '#cde4cd85', '#335c50', 6);
  frame([[480, 197], [480, 329]], 4);
  rounded(ctx, 468, 257, 5, 22, 2, '#254337');
  for (const x of [0, 82, 366, 394, 606, 811]) {
    shape(ctx, [[x, 171], [x + 22, 171], [x - 59, 306], [x - 81, 306]], '#ffffff20');
  }
  for (const y of [366, 409, 471, 549]) {
    shape(ctx, [[0, y], [960, y - 56], [960, y - 47], [0, y + 11]], '#29483a3a');
  }
  if (day > .3) {
    ctx.globalAlpha = day * .23;
    for (const x of [636, 740, 881]) {
      shape(ctx, [[x, 0], [x + 69, 0], [x - 231, 480], [x - 330, 480]], '#fff6bc');
    }
    ctx.globalAlpha = 1;
  }
  ctx.fillStyle = `rgba(14, 34, 62, ${(1 - day) * .48})`;
  ctx.fillRect(0, 0, 960, 570);
}

function leaf(ctx, x, y, angle, length, color) {
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(angle);
  ctx.scale(length, length);
  ctx.beginPath();
  ctx.moveTo(0, 0);
  ctx.bezierCurveTo(.14, -.28, .62, -.35, 1, -.06);
  ctx.bezierCurveTo(.66, .02, .54, .42, 0, 0);
  ctx.fillStyle = color;
  ctx.fill();
  line(ctx, [[0, 0], [.43, -.04], [.81, -.06]], '#e0ea945c', .027);
  ctx.restore();
}

function tomato(ctx, x, y, size, seed) {
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(size, size);
  const tip = 7 * Math.sin(seed);
  line(ctx, [[0, 2], [tip - 3, -26], [tip + 4, -47], [tip, -74]], '#476636', 3);
  const greens = ['#285333', '#457b43', '#759f44', '#96b851', '#38683c'];
  for (let j = 0; j < 14; j++) {
    const yy = -15 - j * 4.45;
    const side = j % 2 ? -1 : 1;
    const stem = tip * (-yy / 71);
    leaf(ctx, stem, yy, (side < 0 ? Math.PI : 0) + side * (.52 * Math.sin(j + seed) - j / 27),
      15 + 15 * (1 + Math.cos(j * 1.6 + seed)) / 2, greens[(j + seed) % greens.length]);
  }
  if (seed % 3 !== 0) {
    for (let j = 0; j < 3; j++) {
      const tx = (seed % 2 ? 9 : -13) + j * 6 - 4;
      const ty = -46 + j % 2 * 9 + seed % 7;
      oval(ctx, tx, ty + 2, 6, 6, '#233f2380');
      oval(ctx, tx, ty, 5.8, 6, j === 1 ? '#e04c26' : '#f98134');
      oval(ctx, tx + 2, ty - 2, 1.5, 1, '#ffda99');
      line(ctx, [[tx - 3, ty - 4], [tx, ty - 6], [tx + 3, ty - 4]], '#355b26', 1.8);
    }
  }
  ctx.restore();
}

function beds(ctx, humidity) {
  for (let row = 0; row < 3; row++) {
    const y = [358, 417, 507][row], s = [.73, 1.09, 1.58][row];
    const inner = [427, 401, 361][row], outer = [167, 55, -72][row];
    for (let side = 0; side < 2; side++) {
      ctx.save();
      if (side) { ctx.translate(960, 0); ctx.scale(-1, 1); }
      const top = [[outer + 37 * s, y - 38 * s], [inner + 12 * s, y - 38 * s], [inner, y], [outer, y]];
      shape(ctx, top, `hsl(30 32% ${40 - humidity * .22}%)`, '#694c31', 5);
      const base = y + 35 * s;
      shape(ctx, [[outer, y], [inner, y], [inner, base], [outer, base]],
        linear(ctx, y, base, '#b8824f', '#805737'));
      shape(ctx, [[inner, y], [inner + 12 * s, y - 38 * s], [inner + 12 * s, base - 38 * s], [inner, base]], '#62422c');
      line(ctx, [[outer, y + 16 * s], [inner, y + 16 * s]], '#71452e', 2);
      line(ctx, [[outer, y + 2], [inner, y + 2]], '#e3af72', 4);
      for (let x = inner - 19 * s; x > outer; x -= 129 * s) {
        rounded(ctx, x - 5 * s, y, 11 * s, 36 * s, 2, '#3f5145');
        for (const dy of [6, 29]) oval(ctx, x, y + s * dy, s * 1.7, s * 1.7, '#cccca1');
      }
      for (let j = 0; j < 10; j++) {
        const x = outer + (inner - outer) * (.12 + .083 * j);
        const seed = 19 * side + 11 * row + j;
        tomato(ctx, x, y - s * (14 + 7 * (j % 2)), s * (.71 + .32 * Math.abs(Math.cos(seed * 1.8))), seed);
      }
      for (let j = 0; j < 57; j++) {
        const x = outer + (inner - outer) * (.04 + .016 * j);
        leaf(ctx, x, y - 3 * s, -1.4 + 1.48 * Math.cos(j * 3.5), s * (10 + j % 11),
          ['#638135', '#91a94a', '#375e35'][j % 3]);
      }
      ctx.restore();
    }
  }
}
function growLight(ctx, active) {
  if (active) {
    const beam = linear(ctx, 158, 467, '#ffef92ed', '#ffda5333');
    shape(ctx, [[357, 167], [597, 167], [735, 470], [222, 470]], beam);
  }
  line(ctx, [[369, 81], [369, 156]], '#577666', 2);
  line(ctx, [[585, 81], [585, 156]], '#577666', 2);
  rounded(ctx, 351, 151, 252, 13, 5, '#3c594e');
  rounded(ctx, 357, 161, 240, 7, 3, active ? '#ffeb83' : '#a3aa94');
  if (active) {
    ctx.save();
    ctx.shadowColor = '#ffdc50';
    ctx.shadowBlur = 20;
    rounded(ctx, 363, 163, 228, 4, 2, '#fff8b5');
    ctx.restore();
  }
}

function fan(ctx, active, time) {
  rounded(ctx, 227, 201, 101, 106, 14, '#8ca596');
  rounded(ctx, 232, 205, 91, 96, 12, '#627e72');
  oval(ctx, 277, 253, 41, 41, '#304b41');
  ctx.save();
  ctx.translate(277, 253);
  ctx.rotate(active ? time * 0.009 : 0.12);
  for (let blade = 0; blade < 4; blade++) {
    ctx.rotate(Math.PI / 2);
    ctx.beginPath();
    ctx.moveTo(4, -2);
    ctx.bezierCurveTo(12, -18, 13, -36, 26, -29);
    ctx.bezierCurveTo(39, -20, 20, -3, 6, 5);
    ctx.fillStyle = active ? '#b4ddbd' : '#a4b8a8';
    ctx.fill();
  }
  ctx.restore();
  oval(ctx, 277, 253, 8, 8, '#638678');
  oval(ctx, 277, 253, 3, 3, '#cedbc8');
  oval(ctx, 310, 290, 3, 3, active ? '#c9f5a6' : '#c0c9b7');
  if (active) {
    for (let index = 0; index < 6; index++) {
      const position = (time * 0.13 + index * 54) % 274;
      const x = 309 + position;
      const y = 231 + (index % 3) * 17 + Math.sin(position * 0.019) * 6;
      ctx.beginPath();
      ctx.moveTo(x, y);
      ctx.quadraticCurveTo(x + 19, y - 8, x + 35, y - 3);
      ctx.lineWidth = 3;
      ctx.strokeStyle = `rgba(225, 255, 255, ${0.96 * (1 - position / 285)})`;
      ctx.stroke();
    }
  }
}

function irrigation(ctx, active, time) {
  const pipe = [[874, 438], [874, 233], [846, 216], [575, 216]];
  line(ctx, pipe, '#234941', 9);
  line(ctx, pipe, active ? '#6bd5ff' : '#90a89e', 3);
  for (const x of [579, 648, 717, 786]) {
    rounded(ctx, x - 5, 211, 10, 19, 2, '#234842');
    rounded(ctx, x - 9, 226, 18, 5, 2, active ? '#72dfff' : '#a7b9ad');
    if (!active) continue;
    for (let i = 0; i < 22; i++) {
      const phase = (time * .00137 + i * .317 + x * .002) % 1;
      const dx = Math.sin(i * 7.12) * 42 * phase;
      const y = 234 + phase * 19 + phase * phase * (x > 717 ? 133 : 111);
      line(ctx, [[x + dx * .88, y - 6 * phase], [x + dx, y]], '#d2f9ff', 2);
      oval(ctx, x + dx, y, 1.7, 2.8, '#68d2ff');
    }
  }
  rounded(ctx, 781, 436, 122, 52, 6, '#213e39');
  rounded(ctx, 788, 441, 93, 40, 6, active ? '#2983a2' : '#6e8581');
  for (let x = 798; x < 872; x += 8) line(ctx, [[x, 448], [x, 474]], '#254d4b', 3);
  oval(ctx, 890, 451, 5, 5, active ? '#99edff' : '#95a399');
}

function tag(ctx, x, y, targetX, targetY, text, active) {
  line(ctx, [[x, y], [x, targetY], [targetX, targetY]], '#faf9ec', 1.7);
  oval(ctx, targetX, targetY, 5, 5, '#fffdf4');
  oval(ctx, targetX, targetY, 3, 3, active ? '#ef7f35' : '#254b3c');
  rounded(ctx, x - 48, y - 18, 96, 36, 5, active ? '#ffae68' : '#14392ff2');
  ctx.fillStyle = active ? '#102f25' : '#f7f7ef';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.font = 'bold 18px "Microsoft YaHei", sans-serif';
  ctx.fillText(text, x, y + 1);
}

// Cache the thousands of static leaves and roof sections between motor frames.
const backgrounds = new WeakMap();
export function drawGreenhouse(ctx, reading, devices, time, annotations = true) {
  const { width, height } = ctx.canvas;
  const key = [width, height, reading.temperature, reading.humidity, reading.light, devices.lamp].join('/');
  let layer = backgrounds.get(ctx);
  if (!layer || layer.key !== key) {
    const canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    const bg = canvas.getContext('2d');
    bg.scale(width / WORLD_WIDTH, height / WORLD_HEIGHT);
    bg.lineJoin = 'round';
    bg.lineCap = 'round';
    architecture(bg, reading);
    beds(bg, reading.humidity);
    bg.fillStyle = `rgba(8, 27, 52, ${Math.max(0, 1 - reading.light / 5200) * .32})`;
    bg.fillRect(0, 0, WORLD_WIDTH, WORLD_HEIGHT);
    growLight(bg, devices.lamp);
    layer = { canvas, key };
    backgrounds.set(ctx, layer);
  }
  ctx.lineJoin = 'round';
  ctx.lineCap = 'round';
  ctx.drawImage(layer.canvas, 0, 0, WORLD_WIDTH, WORLD_HEIGHT);
  fan(ctx, devices.fan, time);
  irrigation(ctx, devices.pump, time);
  if (annotations) {
    tag(ctx, 129, 188, 227, 251, '排风扇', devices.fan);
    tag(ctx, 482, 70, 482, 150, '补光灯', devices.lamp);
    tag(ctx, 736, 525, 781, 459, '灌溉泵', devices.pump);
  }
}
