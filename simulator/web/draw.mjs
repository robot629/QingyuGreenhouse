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

function surroundings(ctx, light, temperature) {
  const brightness = light / 10000;
  const warmth = temperature / 60;
  ctx.fillStyle = linear(ctx, 0, 390, `hsl(${162 - warmth * 59} 24% ${72 + brightness * 22}%)`, '#e4ead2');
  ctx.fillRect(0, 0, WORLD_WIDTH, WORLD_HEIGHT);
  oval(ctx, 752, 95, 46, 46, `rgba(255, 246, 194, ${0.13 + brightness * 0.69})`);
  oval(ctx, 752, 95, 62, 62, `rgba(255, 246, 194, ${brightness * 0.14})`);
  shape(ctx, [[0, 242], [73, 205], [190, 235], [342, 198], [470, 247], [621, 195], [772, 239],
    [882, 203], [960, 227], [960, 395], [0, 395]], '#c9d7c0');
  shape(ctx, [[0, 273], [118, 243], [239, 274], [400, 261], [565, 284], [719, 245], [864, 278],
    [960, 260], [960, 430], [0, 430]], '#b7cab1');
  ctx.fillStyle = linear(ctx, 314, 570, '#bfceb1', '#a9bc97');
  ctx.fillRect(0, 314, 960, 256);
  for (let index = 0; index < 130; index++) {
    const x = (index * 107 + 13) % 960;
    const y = 325 + (index * 43) % 245;
    const length = 2 + (index % 6) * 2;
    line(ctx, [[x, y], [x + length, y - 2]], index % 2 ? '#a1b48f' : '#bacaa8');
  }
  oval(ctx, 484, 498, 408, 48, '#758d7652');
}

function greenhouse(ctx) {
  const glass = '#dce9d6ba';
  const bar = '#789485';
  shape(ctx, [[102, 493], [852, 493], [852, 509], [102, 509]], '#647f69');
  shape(ctx, [[102, 493], [206, 330], [748, 330], [852, 493]], '#b9c6a6', '#5f8067', 2);
  for (const y of [352, 388, 434, 474]) {
    const inset = (493 - y) * 0.64;
    line(ctx, [[102 + inset, y], [852 - inset, y]], '#a2b496');
  }
  for (const x of [222, 345, 477, 609, 732]) {
    line(ctx, [[x * 0.72 + 134, 330], [x, 493]], '#a2b496');
  }
  shape(ctx, [[206, 330], [206, 165], [480, 63], [748, 165], [748, 330]], glass, bar, 3);
  line(ctx, [[206, 233], [748, 233]], bar, 2);
  line(ctx, [[206, 165], [748, 165]], bar, 3);
  for (const x of [296, 387, 480, 572, 661]) {
    line(ctx, [[x, 165], [x, 330]], bar, 2);
  }
  shape(ctx, [[102, 493], [102, 194], [206, 165], [206, 330]], '#d4e1c7a0');
  shape(ctx, [[748, 330], [748, 165], [852, 194], [852, 493]], '#d4e1c7a0');
  shape(ctx, [[102, 194], [478, 37], [852, 194], [748, 165], [480, 63], [206, 165]], '#f4f5df9c');
  line(ctx, [[102, 194], [206, 165], [480, 63], [748, 165], [852, 194]], bar, 3);
  line(ctx, [[102, 321], [206, 253]], bar, 2);
  line(ctx, [[748, 253], [852, 321]], bar, 2);
  line(ctx, [[155, 411], [155, 178]], bar, 2);
  line(ctx, [[800, 411], [800, 178]], bar, 2);
  line(ctx, [[102, 194], [852, 194]], '#698775', 4);
}

function growLight(ctx, active) {
  if (active) {
    const beam = linear(ctx, 158, 467, '#ffe771d9', '#ffe77100');
    shape(ctx, [[357, 167], [597, 167], [735, 470], [222, 470]], beam);
  }
  line(ctx, [[369, 129], [369, 156]], '#577666', 2);
  line(ctx, [[585, 129], [585, 156]], '#577666', 2);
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
      ctx.lineWidth = 2.2;
      ctx.strokeStyle = `rgba(68, 124, 93, ${0.47 * (1 - position / 285)})`;
      ctx.stroke();
    }
  }
}

function plant(ctx, x, y, size, index, breeze) {
  const bend = breeze * Math.sin(index * 1.2) * size;
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(size, size);
  const tip = bend / size;
  line(ctx, [[0, 2], [tip * 0.5, -13], [tip, -29]], '#457d4f', 2.3);
  const color = index % 3 ? '#639760' : '#79a967';
  oval(ctx, -8 + tip * 0.35, -13, 11, 5, '#4f8655', 0.48);
  oval(ctx, 9 + tip * 0.5, -18, 11, 5, color, -0.45);
  oval(ctx, -6 + tip * 0.8, -23, 8, 4, color, 0.64);
  oval(ctx, 2 + tip, -28, 5, 3, '#8db676', -0.75);
  ctx.restore();
}

function bed(ctx, left, right, y, scale, humidity, breeze) {
  const width = right - left;
  const depth = 33 * scale;
  const top = [[left + 19, y - depth], [right - 19, y - depth], [right, y], [left, y]];
  shape(ctx, [[left, y], [right, y], [right - 7, y + 21 * scale], [left + 7, y + 21 * scale]], '#826b4c');
  line(ctx, [[left + 6, y + 10 * scale], [right - 6, y + 10 * scale]], '#af9166', 2);
  shape(ctx, top, '#b49b73', '#907852', 2);
  const soil = `hsl(33 27% ${44 - humidity * 0.22}%)`;
  shape(ctx, [[left + 23, y - depth + 4], [right - 23, y - depth + 4], [right - 7, y - 4], [left + 7, y - 4]], soil);
  for (let index = 0; index < 7; index++) {
    const x = left + width * (0.14 + index * 0.12);
    plant(ctx, x, y - depth * 0.61, scale * 0.86, index, breeze);
  }
  for (let index = 0; index < 6; index++) {
    const x = left + width * (0.20 + index * 0.12);
    plant(ctx, x, y - 6, scale, index + 1, breeze);
  }
}

function irrigation(ctx, active, time) {
  line(ctx, [[781, 381], [773, 264], [744, 250], [435, 250]], '#708e87', 4);
  if (active) line(ctx, [[779, 373], [771, 264], [744, 250], [435, 250]], '#67acc0', 2);
  for (const x of [434, 515, 599, 684]) {
    rounded(ctx, x - 6, 246, 12, 8, 3, '#3f6768');
    if (!active) continue;
    for (let i = 0; i < 10; i++) {
      const phase = ((time * 0.001 + i * 0.124 + x * 0.015) % 1);
      const dx = (i % 5 - 2) * 9 * phase;
      const y = 258 + phase * 104;
      oval(ctx, x + dx, y, 1.4 + phase * 1.6, 3.5, `rgba(54, 142, 183, ${0.9 - phase * 0.4})`, dx * -0.02);
    }
  }
  oval(ctx, 780, 413, 43, 11, '#637e7269');
  rounded(ctx, 737, 378, 84, 32, 8, active ? '#428695' : '#6c8c83');
  rounded(ctx, 751, 372, 53, 7, 4, '#3c655f');
  rounded(ctx, 745, 396, 69, 11, 4, '#396368');
  oval(ctx, 803, 386, 3, 3, active ? '#c8f5ed' : '#abbdb1');
}

export function drawGreenhouse(ctx, reading, devices, time) {
  ctx.lineJoin = 'round';
  ctx.lineCap = 'round';
  surroundings(ctx, reading.light, reading.temperature);
  greenhouse(ctx);
  growLight(ctx, devices.lamp);
  fan(ctx, devices.fan, time);
  const breeze = devices.fan ? Math.sin(time * 0.008) * 3.5 : 0;
  bed(ctx, 213, 465, 373, 0.76, reading.humidity, breeze);
  bed(ctx, 489, 738, 373, 0.76, reading.humidity, breeze);
  bed(ctx, 161, 464, 436, 1, reading.humidity, breeze);
  bed(ctx, 489, 795, 436, 1, reading.humidity, breeze);
  irrigation(ctx, devices.pump, time);
  line(ctx, [[102, 495], [102, 194], [478, 37], [852, 194], [852, 495]], '#426856', 8);
  line(ctx, [[102, 194], [852, 194]], '#426856', 5);
  line(ctx, [[108, 194], [478, 45], [846, 194]], '#90aa8d', 2);
  line(ctx, [[102, 493], [852, 493]], '#4a705a', 5);
}
