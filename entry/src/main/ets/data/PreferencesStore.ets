import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { decodeSnapshot } from '../domain/GreenhouseEngine';
import { initialSnapshot, Snapshot } from '../domain/Models';

const STORE = 'qingyu_greenhouse';
const SNAPSHOT = 'snapshot';

export class PreferencesStore {
  private prefs: preferences.Preferences | undefined;

  private readonly context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  private async open(): Promise<preferences.Preferences> {
    if (!this.prefs) {
      this.prefs = await preferences.getPreferences(this.context, { name: STORE });
    }
    return this.prefs;
  }

  async load(): Promise<Snapshot> {
    const prefs = await this.open();
    const raw = await prefs.get(SNAPSHOT, '');
    if (raw === '') {
      return initialSnapshot();
    }
    if (typeof raw !== 'string') {
      throw new Error('快照格式无效');
    }
    return decodeSnapshot(raw);
  }

  async save(state: Snapshot): Promise<void> {
    const prefs = await this.open();
    const previous = await prefs.get(SNAPSHOT, '');
    try {
      await prefs.put(SNAPSHOT, JSON.stringify(state));
      await prefs.flush();
    } catch (_) {
      await prefs.put(SNAPSHOT, previous);
      throw new Error('存档写入失败，请重试');
    }
  }
}
