import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { AppSnapshot } from '../model/Models';
import { parseSnapshot, serializeSnapshot, SnapshotLoadResult } from '../domain/SnapshotCodec';

export const STORE_NAME: string = 'dorm_linkage_store';
export const SNAPSHOT_KEY: string = 'snapshot';

export class AppRepository {
  private context: common.UIAbilityContext;
  private storeName: string;
  private store: preferences.Preferences | undefined = undefined;

  constructor(context: common.UIAbilityContext, storeName: string = STORE_NAME) {
    this.context = context;
    this.storeName = storeName;
  }

  private async getStore(): Promise<preferences.Preferences> {
    const existing: preferences.Preferences | undefined = this.store;
    if (existing !== undefined) {
      return existing;
    }
    const created: preferences.Preferences = await preferences.getPreferences(this.context, { name: this.storeName });
    this.store = created;
    return created;
  }

  async load(): Promise<SnapshotLoadResult> {
    const store: preferences.Preferences = await this.getStore();
    const value: preferences.ValueType = await store.get(SNAPSHOT_KEY, '');
    if (typeof value !== 'string') {
      return { snapshot: parseSnapshot('').snapshot, restored: false, warning: '本地数据格式异常，已恢复默认配置。' };
    }
    return parseSnapshot(value);
  }

  async save(snapshot: AppSnapshot): Promise<void> {
    const store: preferences.Preferences = await this.getStore();
    await store.put(SNAPSHOT_KEY, serializeSnapshot(snapshot));
    await store.flush();
  }
}
