import { allOff, demoReading, linkedScene } from './scene-model.mjs';
import { drawGreenhouse, WORLD_HEIGHT, WORLD_WIDTH } from './draw.mjs';

const element = id => document.getElementById(id);
const canvas = element('greenhouse');
const context = canvas.getContext('2d');
const motionPreference = matchMedia('(prefers-reduced-motion: reduce)');
const deviceRows = [...element('devices').querySelectorAll('li')];
const sensors = ['temperature', 'humidity', 'light'];
const demoDevices = { ...allOff };
let connected = null;
let manual = false;
let scene = linkedScene(null);
let live = scene;
let frame = null;

function setText(node, text) {
  if (node.textContent !== text) node.textContent = text;
}

function scheduleDraw() {
  if (context && frame === null) frame = requestAnimationFrame(paint);
}

function paint(time) {
  frame = null;
  context.setTransform(canvas.width / WORLD_WIDTH, 0, 0, canvas.height / WORLD_HEIGHT, 0, 0);
  const { reading, devices } = scene;
  drawGreenhouse(context, reading ?? demoReading, devices, motionPreference.matches ? 0 : time, element('annotations').checked);
  if (!motionPreference.matches && (devices.fan || devices.pump)) scheduleDraw();
}

function render() {
  const previous = scene;
  scene = manual ? {
    label: '手动演示', reading: demoReading, devices: demoDevices, status: '用设备开关观察温室变化'
  } : live;
  const badge = element('connection');
  badge.dataset.state = manual ? 'manual' : connected === false ? 'offline' : 'linked';
  setText(badge, manual ? '手动演示' : connected === false ? '连接中断' : connected ? '仿真服务在线' : '正在连接');
  setText(element('sample-label'), scene.label);
  setText(element('sample-status'), !manual && connected === false ? '保留最近读取的场景' : scene.status);
  for (const sensor of sensors) setText(element(sensor), String(scene.reading?.[sensor] ?? '—'));
  for (const row of deviceRows) {
    const active = scene.devices[row.dataset.device];
    const action = active ? '关闭' : '开启';
    row.dataset.active = String(active);
    setText(row.querySelector('.device-value'), active ? '开启' : '关闭');
    const button = row.querySelector('button');
    button.hidden = !manual;
    setText(button, action);
    button.setAttribute('aria-label', action + row.querySelector('.device-name').textContent);
  }
  if (manual || previous.reading !== scene.reading || previous.devices !== scene.devices) scheduleDraw();
}

function selectMode(useManual) {
  manual = useManual;
  element('linked-mode').setAttribute('aria-pressed', String(!manual));
  element('manual-mode').setAttribute('aria-pressed', String(manual));
  element('console-link').hidden = manual;
  setText(element('mode-note'), manual ? '这些开关只改变当前展示。' : '在采样控制台发布读数，再到应用点「采样并回传」。');
  render();
}

element('linked-mode').addEventListener('click', () => selectMode(false));
element('manual-mode').addEventListener('click', () => selectMode(true));
for (const row of deviceRows) {
  row.querySelector('button').addEventListener('click', () => {
    if (!manual) return;
    const device = row.dataset.device;
    demoDevices[device] = !demoDevices[device];
    render();
  });
}

element('annotations').addEventListener('change', scheduleDraw);
const viewport = canvas.parentElement;
const expand = element('expand');
// A modal still fills the available window in embedded browsers that
// expose the Fullscreen API but reject requests from the host.
const enlarged = document.createElement('dialog');
enlarged.setAttribute('aria-label', '温室视图');
document.body.append(enlarged);
const originalParent = viewport.parentElement;
function resizeView() {
  const large = enlarged.open || document.fullscreenElement === viewport;
  expand.title = large ? '退出全屏' : '放大温室视图';
  expand.setAttribute('aria-label', expand.title);
  scheduleDraw();
}
enlarged.addEventListener('close', () => {
  originalParent.insertBefore(viewport, element('sample-label').parentElement);
  resizeView();
  expand.focus({ preventScroll: true });
});
expand.addEventListener('click', async () => {
  if (enlarged.open) {
    enlarged.close();
    return;
  }
  if (document.fullscreenElement === viewport) {
    await document.exitFullscreen();
    return;
  }
  if (document.fullscreenEnabled) {
    try {
      await viewport.requestFullscreen();
      return;
    } catch {
      // Continue with the window-sized viewer.
    }
  }
  enlarged.append(viewport);
  enlarged.showModal();
  resizeView();
});
document.addEventListener('fullscreenchange', resizeView);
motionPreference.addEventListener('change', scheduleDraw);
if (context) {
  new ResizeObserver(entries => {
    const { width, height } = entries[0].contentRect;
    const density = Math.min(devicePixelRatio, 2);
    const pixelsWide = Math.max(1, Math.round(width * density));
    const pixelsHigh = Math.max(1, Math.round(height * density));
    if (canvas.width === pixelsWide && canvas.height === pixelsHigh) return;
    canvas.width = pixelsWide;
    canvas.height = pixelsHigh;
    scheduleDraw();
  }).observe(canvas);
  scheduleDraw();
}

async function poll() {
  if (!document.hidden) {
    try {
      const response = await fetch('/api/state', { signal: AbortSignal.timeout(3500) });
      if (!response.ok) throw new Error('State request failed');
      live = linkedScene(await response.json());
      connected = true;
    } catch {
      connected = false;
    }
    if (!manual) render();
  }
  setTimeout(poll, 850);
}

poll();
