const element = id => document.getElementById(id);
const controls = element('controls');
const feedback = element('feedback');
const connection = element('connection');
const custom = element('custom');
const deviceNames = { fan: '排风扇', pump: '灌溉泵', lamp: '补光灯' };
const time = new Intl.DateTimeFormat('zh-CN', {
  hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23'
});
let publishing = false;
let refreshNumber = 0;
let displayed = '';

async function request(path, data) {
  const options = { signal: AbortSignal.timeout(4000) };
  if (data !== undefined) {
    options.method = 'POST';
    options.headers = { 'Content-Type': 'application/json' };
    options.body = JSON.stringify(data);
  }
  const response = await fetch(path, options);
  const body = await response.json();
  if (!response.ok) {
    throw new Error(body.error || '仿真服务请求失败。');
  }
  return body;
}

function stage(id, at, waiting) {
  const item = element(id);
  item.dataset.done = String(at !== null);
  item.querySelector('span').textContent = at ? time.format(new Date(at)) : waiting;
}

function renderRound(round) {
  const { sample, result } = round;
  element('sample-id').textContent = '#' + sample.id.slice(0, 8);
  element('sample-id').title = sample.id;
  element('sample-label').textContent = sample.label;
  for (const [sensor, value] of Object.entries(sample.reading)) {
    element(sensor).textContent = value;
  }
  stage('published-stage', round.publishedAt, '等待发布');
  stage('read-stage', round.readAt, '等待读取');
  stage('result-stage', result?.receivedAt ?? null, '等待回传');
  for (const device of Object.keys(deviceNames)) {
    const status = element(device);
    const running = result?.devices[device];
    status.textContent = result ? (running ? '开启' : '关闭') : '待回传';
    status.dataset.running = String(running === true);
  }
}

function addCell(row, value) {
  const cell = row.insertCell();
  cell.textContent = value;
  return cell;
}

// Use only published samples. A single point does not imply a trend.
function drawTrends(rounds) {
  const samples = rounds.map(round => round.sample.reading).reverse();
  element('scale').textContent = samples.length === 1 ? '仅 1 次采样，发布下一组后可查看变化' :
    `最近 ${samples.length} 次采样 · 各指标独立缩放，最新在右`;
  for (const sensor of ['temperature', 'humidity', 'light']) {
    const chart = element(sensor + '-trend');
    const values = samples.map(reading => reading[sensor]);
    const min = Math.min(...values);
    const span = Math.max(...values) - min;
    const points = values.map((value, i) => [
      values.length === 1 ? 197 : 3 + 194 * i / (values.length - 1),
      span ? 31 - 28 * (value - min) / span : 17
    ]);
    chart.replaceChildren();
    function add(tag, attributes) {
      const child = document.createElementNS('http://www.w3.org/2000/svg', tag);
      for (const [name, value] of Object.entries(attributes)) child.setAttribute(name, value);
      chart.append(child);
    }
    add('path', { d: 'M0 33H200', stroke: '#cdd6cd', 'stroke-dasharray': '3 3' });
    if (points.length > 1) {
      add('polygon', { points: '3,34 ' + points.join(' ') + ' 197,34', fill: 'currentColor', opacity: .08 });
      add('polyline', { points: points.join(' '), stroke: 'currentColor', 'stroke-width': 1.8,
        'stroke-linejoin': 'round', fill: 'none', 'vector-effect': 'non-scaling-stroke' });
    }
    const [cx, cy] = points.at(-1);
    add('circle', { cx, cy, r: 3, fill: 'currentColor' });
  }
}

function renderHistory(rounds) {
  drawTrends(rounds);
  const rows = document.createDocumentFragment();
  for (const { sample, publishedAt, readAt, result } of rounds) {
    const row = document.createElement('tr');
    const title = addCell(row, sample.label);
    const id = document.createElement('span');
    id.className = 'round-id';
    id.textContent = '#' + sample.id.slice(0, 8);
    id.title = sample.id;
    title.append(id);
    const { temperature, humidity, light } = sample.reading;
    addCell(row, `${temperature} °C / ${humidity}% / ${light} lx`);
    if (result) {
      const active = Object.keys(deviceNames).filter(device => result.devices[device]).map(device => deviceNames[device]);
      addCell(row, active.length > 0 ? active.join('、') + '开启' : '设备全部关闭');
    } else {
      addCell(row, readAt ? '已读取，待回传' : '待读取');
    }
    addCell(row, time.format(new Date(publishedAt)));
    rows.append(row);
  }
  element('history').replaceChildren(rows);
}

function updateConnection(online) {
  connection.dataset.state = online ? 'online' : 'offline';
  const caption = online ? '本机服务在线' : '连接中断 · 正在重连';
  if (connection.textContent !== caption) {
    connection.textContent = caption;
  }
}

async function refresh() {
  const number = ++refreshNumber;
  try {
    const { rounds } = await request('/api/state');
    if (number !== refreshNumber) return;
    const next = JSON.stringify(rounds);
    if (next !== displayed) {
      renderRound(rounds[0]);
      if (!publishing && feedback.dataset.error !== 'true') {
        feedback.textContent = rounds[0].result ? '本轮已回传，可在动态温室查看。' :
          '发布后，在手机点「采样并回传」。';
      }
      renderHistory(rounds);
      displayed = next;
    }
    updateConnection(true);
  } catch {
    if (number === refreshNumber) updateConnection(false);
  }
}

async function publish(path, payload) {
  if (publishing) return;
  publishing = true;
  controls.disabled = true;
  refreshNumber++;
  feedback.dataset.error = 'false';
  feedback.textContent = '正在发布…';
  try {
    const sample = await request(path, payload);
    feedback.textContent = `已发布「${sample.label}」。请在应用采样。`;
  } catch (error) {
    feedback.dataset.error = 'true';
    feedback.textContent = error.name === 'Error' ? error.message : '发布失败，请检查本机服务。';
  } finally {
    await refresh();
    publishing = false;
    controls.disabled = false;
  }
}

element('presets').addEventListener('click', event => {
  const button = event.target.closest('button[data-scenario]');
  if (button) publish('/api/scenario', { scenario: button.dataset.scenario });
});

custom.addEventListener('submit', event => {
  event.preventDefault();
  const fields = custom.elements;
  const reading = {
    temperature: fields.temperature.valueAsNumber,
    humidity: fields.humidity.valueAsNumber,
    light: fields.light.valueAsNumber
  };
  publish('/api/sample', { label: fields.label.value, reading });
});

for (const row of custom.querySelectorAll('.adjust')) {
  const [range, number] = row.querySelectorAll('input');
  range.addEventListener('input', () => { number.value = range.value; });
  number.addEventListener('input', () => {
    if (number.validity.valid) range.value = number.value;
  });
}

async function loadPresets() {
  try {
    const presets = await request('/api/scenarios');
    for (const button of document.querySelectorAll('[data-scenario]')) {
      const { temperature, humidity, light } = presets[button.dataset.scenario].reading;
      button.querySelector('span').textContent = `${temperature} °C  /  ${humidity}%  /  ${light} lx`;
    }
  } catch {
    // The publish controls still work if the preview request fails.
    setTimeout(loadPresets, 10000);
  }
}
loadPresets();

async function poll() {
  if (!publishing) await refresh();
  setTimeout(poll, 950);
}

poll();
