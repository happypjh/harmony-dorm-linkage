import { AppSnapshot, DeviceState, DeviceType, MAX_LOGS, Rule, SCHEMA_VERSION } from '../model/Models';
import { copySnapshot, createDefaultSnapshot } from '../model/Defaults';
import { isDeviceType, validateEnv, validateRule } from './RuleEngine';

export interface SnapshotLoadResult {
  snapshot: AppSnapshot;
  restored: boolean;
  warning: string;
}

export function validateSnapshot(snapshot: AppSnapshot): string[] {
  const errors: string[] = [];
  if (snapshot.schemaVersion !== SCHEMA_VERSION) {
    errors.push('数据版本不受支持');
    return errors;
  }
  if (snapshot.env === undefined || snapshot.env === null) {
    errors.push('环境数据缺失');
  } else {
    const envErrors: string[] = validateEnv(snapshot.env);
    for (let i = 0; i < envErrors.length; i++) {
      errors.push(envErrors[i]);
    }
    if (typeof snapshot.env.sceneId !== 'string') {
      errors.push('场景编号无效');
    }
  }

  if (!Array.isArray(snapshot.devices)) {
    errors.push('设备数据不是数组');
  } else {
    if (snapshot.devices.length !== 4) {
      errors.push('设备数据必须包含四类设备');
    }
    const ids: string[] = [];
    let hasLight: boolean = false;
    let hasAc: boolean = false;
    let hasFan: boolean = false;
    let hasCurtain: boolean = false;
    for (let i = 0; i < snapshot.devices.length; i++) {
      const device: DeviceState = snapshot.devices[i];
      if (typeof device.id !== 'string' || device.id.length === 0 || ids.indexOf(device.id) >= 0) {
        errors.push('设备编号为空或重复');
      } else {
        ids.push(device.id);
      }
      if (typeof device.name !== 'string' || device.name.length === 0) {
        errors.push('设备名称无效');
      }
      if (!isDeviceType(device.type)) {
        errors.push('设备类型无效');
      } else if (device.type === DeviceType.LIGHT) {
        hasLight = true;
      } else if (device.type === DeviceType.AC) {
        hasAc = true;
      } else if (device.type === DeviceType.FAN) {
        hasFan = true;
      } else {
        hasCurtain = true;
      }
      if (typeof device.on !== 'boolean' || !Number.isFinite(device.level)) {
        errors.push('设备运行状态无效');
      }
    }
    if (!hasLight || !hasAc || !hasFan || !hasCurtain) {
      errors.push('设备数据未覆盖四类设备');
    }
  }

  if (!Array.isArray(snapshot.rules)) {
    errors.push('规则数据不是数组');
  } else {
    const ruleIds: string[] = [];
    for (let i = 0; i < snapshot.rules.length; i++) {
      const rule: Rule = snapshot.rules[i];
      if (rule === undefined || rule === null) {
        errors.push('规则数据包含空项');
        continue;
      }
      if (ruleIds.indexOf(rule.id) >= 0) {
        errors.push('规则编号重复');
      } else {
        ruleIds.push(rule.id);
      }
      if (typeof rule.enabled !== 'boolean') {
        errors.push(`规则 ${rule.id} 的启用状态无效`);
      }
      const ruleErrors: string[] = validateRule(rule, snapshot.devices);
      for (let j = 0; j < ruleErrors.length; j++) {
        errors.push(`规则 ${rule.id}：${ruleErrors[j]}`);
      }
    }
  }

  if (!Array.isArray(snapshot.logs)) {
    errors.push('日志数据不是数组');
  } else {
    for (let i = 0; i < snapshot.logs.length; i++) {
      const log = snapshot.logs[i];
      if (log === undefined || log === null || typeof log.executedAt !== 'number' ||
        log.envSnapshot === undefined || log.envSnapshot === null ||
        !Array.isArray(log.matchedRuleSummaries) || !Array.isArray(log.decisions) || !Array.isArray(log.changes)) {
        errors.push('日志数据不完整');
        break;
      }
    }
  }
  return errors;
}

export function serializeSnapshot(snapshot: AppSnapshot): string {
  const copy: AppSnapshot = copySnapshot(snapshot);
  copy.logs = copy.logs.slice(0, MAX_LOGS);
  return JSON.stringify(copy);
}

export function parseSnapshot(raw: string): SnapshotLoadResult {
  if (raw.trim().length === 0) {
    return { snapshot: createDefaultSnapshot(), restored: false, warning: '' };
  }
  try {
    const parsed: AppSnapshot = JSON.parse(raw) as AppSnapshot;
    const errors: string[] = validateSnapshot(parsed);
    if (errors.length > 0) {
      return {
        snapshot: createDefaultSnapshot(),
        restored: false,
        warning: `本地数据校验失败，已恢复默认配置：${errors[0]}`
      };
    }
    const copy: AppSnapshot = copySnapshot(parsed);
    copy.logs = copy.logs.slice(0, MAX_LOGS);
    return { snapshot: copy, restored: true, warning: '' };
  } catch (error) {
    return {
      snapshot: createDefaultSnapshot(),
      restored: false,
      warning: '本地数据格式损坏，已恢复默认配置。'
    };
  }
}
