import { ActionCommand, ActionDecision, Condition, DecisionOutcome, DeviceChange, DeviceState, DeviceType, EnvField, EnvState, ExecutionResult, OperatorType, Rule, RuleAction } from '../model/Models';
import { copyDevices } from '../model/Defaults';

function isKnownField(field: EnvField): boolean {
  return field === EnvField.TEMPERATURE || field === EnvField.LIGHT || field === EnvField.OCCUPIED;
}

function isKnownOperator(operator: OperatorType): boolean {
  return operator === OperatorType.GTE || operator === OperatorType.GT || operator === OperatorType.LTE ||
    operator === OperatorType.LT || operator === OperatorType.EQ || operator === OperatorType.NE;
}

function isKnownCommand(command: ActionCommand): boolean {
  return command === ActionCommand.ON || command === ActionCommand.OFF;
}

function isKnownDeviceType(type: DeviceType): boolean {
  return type === DeviceType.LIGHT || type === DeviceType.AC || type === DeviceType.FAN || type === DeviceType.CURTAIN;
}

export function validateEnv(env: EnvState): string[] {
  const errors: string[] = [];
  if (!Number.isFinite(env.temperature) || env.temperature < 16 || env.temperature > 36) {
    errors.push('模拟温度须在 16℃ 至 36℃ 之间');
  }
  if (!Number.isFinite(env.light) || env.light < 0 || env.light > 1000) {
    errors.push('光照须在 0 lx 至 1000 lx 之间');
  }
  if (typeof env.occupied !== 'boolean') {
    errors.push('人体存在状态必须为布尔值');
  }
  return errors;
}

export function compareValue(actual: number, operator: OperatorType, expected: number): boolean {
  if (operator === OperatorType.GTE) {
    return actual >= expected;
  }
  if (operator === OperatorType.GT) {
    return actual > expected;
  }
  if (operator === OperatorType.LTE) {
    return actual <= expected;
  }
  if (operator === OperatorType.LT) {
    return actual < expected;
  }
  if (operator === OperatorType.EQ) {
    return actual === expected;
  }
  if (operator === OperatorType.NE) {
    return actual !== expected;
  }
  return false;
}

export function evaluateCondition(condition: Condition, env: EnvState): boolean {
  let actual: number = 0;
  if (condition.field === EnvField.TEMPERATURE) {
    actual = env.temperature;
  } else if (condition.field === EnvField.LIGHT) {
    actual = env.light;
  } else if (condition.field === EnvField.OCCUPIED) {
    actual = env.occupied ? 1 : 0;
  } else {
    return false;
  }
  return compareValue(actual, condition.operator, condition.value);
}

export function ruleMatches(rule: Rule, env: EnvState): boolean {
  if (rule.conditions.length === 0) {
    return false;
  }
  for (let i = 0; i < rule.conditions.length; i++) {
    if (!evaluateCondition(rule.conditions[i], env)) {
      return false;
    }
  }
  return true;
}

export function validateRule(rule: Rule, devices: DeviceState[]): string[] {
  const errors: string[] = [];
  if (rule.id.trim().length === 0) {
    errors.push('规则编号不能为空');
  }
  if (rule.name.trim().length === 0) {
    errors.push('规则名称不能为空');
  }
  if (rule.name.trim().length > 20) {
    errors.push('规则名称不能超过 20 个字符');
  }
  if (!Number.isFinite(rule.priority) || Math.floor(rule.priority) !== rule.priority || rule.priority < 1 || rule.priority > 9) {
    errors.push('优先级须为 1 至 9 的整数');
  }
  if (rule.conditions.length === 0) {
    errors.push('至少需要一条触发条件');
  }
  if (rule.conditions.length > 2) {
    errors.push('每条规则最多支持两条条件');
  }
  for (let i = 0; i < rule.conditions.length; i++) {
    const condition: Condition = rule.conditions[i];
    if (!isKnownField(condition.field)) {
      errors.push(`条件 ${i + 1} 的环境字段无效`);
      continue;
    }
    if (!isKnownOperator(condition.operator)) {
      errors.push(`条件 ${i + 1} 的比较符无效`);
      continue;
    }
    if (condition.field === EnvField.TEMPERATURE) {
      if (!Number.isFinite(condition.value) || condition.value < 16 || condition.value > 36) {
        errors.push(`条件 ${i + 1} 的温度须在 16℃ 至 36℃ 之间`);
      }
    } else if (condition.field === EnvField.LIGHT) {
      if (!Number.isFinite(condition.value) || condition.value < 0 || condition.value > 1000) {
        errors.push(`条件 ${i + 1} 的光照须在 0 lx 至 1000 lx 之间`);
      }
    } else {
      if (condition.operator !== OperatorType.EQ) {
        errors.push(`条件 ${i + 1} 的“有人/无人”仅支持“等于”判断`);
      }
      if (condition.value !== 0 && condition.value !== 1) {
        errors.push(`条件 ${i + 1} 的“有人/无人”取值须为 0 或 1`);
      }
    }
  }
  if (rule.actions.length === 0) {
    errors.push('至少需要一个执行动作');
  }
  if (rule.actions.length > 4) {
    errors.push('每条规则最多支持四个动作');
  }
  const usedDeviceIds: string[] = [];
  for (let i = 0; i < rule.actions.length; i++) {
    const action: RuleAction = rule.actions[i];
    if (!isKnownCommand(action.command)) {
      errors.push(`动作 ${i + 1} 的控制指令无效`);
    }
    const target: DeviceState | undefined = devices.find((item: DeviceState): boolean => item.id === action.deviceId);
    if (target === undefined) {
      errors.push(`动作 ${i + 1} 指向不存在的设备`);
    }
    if (usedDeviceIds.indexOf(action.deviceId) >= 0) {
      errors.push(`同一规则不能重复控制同一设备（${action.deviceId}）`);
    } else {
      usedDeviceIds.push(action.deviceId);
    }
  }
  return errors;
}

interface IndexedRule {
  rule: Rule;
  index: number;
}

interface DeviceClaim {
  deviceId: string;
  rule: Rule;
}

function findClaim(claims: DeviceClaim[], deviceId: string): DeviceClaim | undefined {
  for (let i = 0; i < claims.length; i++) {
    if (claims[i].deviceId === deviceId) {
      return claims[i];
    }
  }
  return undefined;
}

export function evaluate(env: EnvState, devices: DeviceState[], rules: Rule[]): ExecutionResult {
  const envErrors: string[] = validateEnv(env);
  if (envErrors.length > 0) {
    throw new Error(envErrors[0]);
  }

  const candidates: IndexedRule[] = [];
  for (let i = 0; i < rules.length; i++) {
    if (rules[i].enabled && ruleMatches(rules[i], env)) {
      candidates.push({ rule: rules[i], index: i });
    }
  }
  candidates.sort((left: IndexedRule, right: IndexedRule): number => {
    if (left.rule.priority !== right.rule.priority) {
      return right.rule.priority - left.rule.priority;
    }
    return left.index - right.index;
  });

  const matchedRules: Rule[] = candidates.map((item: IndexedRule): Rule => item.rule);
  const working: DeviceState[] = copyDevices(devices);
  const decisions: ActionDecision[] = [];
  const changes: DeviceChange[] = [];
  const claims: DeviceClaim[] = [];
  let appliedCount: number = 0;
  let suppressedCount: number = 0;
  let unchangedCount: number = 0;
  let consistentCount: number = 0;

  for (let r = 0; r < candidates.length; r++) {
    const rule: Rule = candidates[r].rule;
    for (let a = 0; a < rule.actions.length; a++) {
      const action: RuleAction = rule.actions[a];
      const targetIndex: number = working.findIndex((item: DeviceState): boolean => item.id === action.deviceId);
      const actionLabel: string = action.command === ActionCommand.ON ? '开启' : '关闭';
      if (targetIndex < 0) {
        decisions.push({
          ruleId: rule.id, ruleName: rule.name, rulePriority: rule.priority,
          deviceId: action.deviceId, deviceName: action.deviceId, actionLabel: actionLabel,
          outcome: DecisionOutcome.SUPPRESSED, reason: '目标设备不存在，动作未执行'
        });
        suppressedCount++;
        continue;
      }
      const current: DeviceState = working[targetIndex];
      const targetOn: boolean = action.command === ActionCommand.ON;
      const claim: DeviceClaim | undefined = findClaim(claims, action.deviceId);
      if (claim !== undefined) {
        if (current.on === targetOn) {
          decisions.push({
            ruleId: rule.id, ruleName: rule.name, rulePriority: rule.priority,
            deviceId: current.id, deviceName: current.name, actionLabel: actionLabel,
            outcome: DecisionOutcome.CONSISTENT,
            reason: `与已生效的「${claim.rule.name}」(P${claim.rule.priority}) 结论一致`
          });
          consistentCount++;
        } else {
          decisions.push({
            ruleId: rule.id, ruleName: rule.name, rulePriority: rule.priority,
            deviceId: current.id, deviceName: current.name, actionLabel: actionLabel,
            outcome: DecisionOutcome.SUPPRESSED,
            reason: `${claim.rule.priority > rule.priority ? '与更高优先的' : '与同优先级但先执行的'}「${claim.rule.name}」(P${claim.rule.priority}) 冲突，本动作被压制`
          });
          suppressedCount++;
        }
        continue;
      }

      claims.push({ deviceId: action.deviceId, rule: rule });
      if (current.on === targetOn) {
        decisions.push({
          ruleId: rule.id, ruleName: rule.name, rulePriority: rule.priority,
          deviceId: current.id, deviceName: current.name, actionLabel: actionLabel,
          outcome: DecisionOutcome.UNCHANGED, reason: `${current.name}已处于${actionLabel}状态`
        });
        unchangedCount++;
        continue;
      }

      const nextDevice: DeviceState = {
        id: current.id, name: current.name, type: current.type, on: targetOn, level: current.level
      };
      working[targetIndex] = nextDevice;
      changes.push({
        deviceId: current.id, deviceName: current.name, beforeOn: current.on, afterOn: targetOn
      });
      decisions.push({
        ruleId: rule.id, ruleName: rule.name, rulePriority: rule.priority,
        deviceId: current.id, deviceName: current.name, actionLabel: actionLabel,
        outcome: DecisionOutcome.APPLIED, reason: `${current.name}${current.on ? '开启' : '关闭'} → ${actionLabel}`
      });
      appliedCount++;
    }
  }

  return {
    matchedRules: matchedRules,
    decisions: decisions,
    changes: changes,
    devices: working,
    appliedCount: appliedCount,
    suppressedCount: suppressedCount,
    unchangedCount: unchangedCount,
    consistentCount: consistentCount
  };
}

export function isDeviceType(type: DeviceType): boolean {
  return isKnownDeviceType(type);
}
