export const demoReading = { temperature: 26, humidity: 52, light: 3600 };
export const allOff = { fan: false, pump: false, lamp: false };

export function linkedScene(state) {
  const current = state?.sample;
  const result = state?.lastApplied;
  const applied = state?.appliedSample ?? state?.rounds?.find(round => round.sample.id === result?.sampleId)?.sample;
  if (applied && result?.sampleId === applied.id) {
    const pending = current && current.id !== applied.id;
    return {
      label: applied.label,
      reading: applied.reading,
      devices: result.devices,
      status: pending ? `「${current.label}」待回传，当前显示上一轮` : '已同步 · #' + applied.id.slice(0, 8)
    };
  }
  return {
    label: current?.label ?? '正在获取采样',
    reading: current?.reading ?? null,
    devices: allOff,
    status: current ? '等待首次设备回传' : '等待仿真服务'
  };
}
