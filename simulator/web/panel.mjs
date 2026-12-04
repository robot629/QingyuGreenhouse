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

function renderHistory(rounds) {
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

async function poll() {
  if (!publishing) await refresh();
  setTimeout(poll, 950);
}

poll();
