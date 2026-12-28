import { ActionCommand, ActionDecision, Condition, DecisionOutcome, DeviceState, DeviceType, EnvField, EnvState, OperatorType, Rule, RuleAction } from '../model/Models';
import { findScenario } from '../model/Defaults';

export function fieldLabel(field: EnvField): string {
  if (field === EnvField.TEMPERATURE) {
    return '温度';
  }
  if (field === EnvField.LIGHT) {
    return '光照';
  }
  return '有人';
}

export function operatorLabel(operator: OperatorType): string {
  if (operator === OperatorType.GTE) {
    return '≥';
  }
  if (operator === OperatorType.GT) {
    return '>';
  }
  if (operator === OperatorType.LTE) {
    return '≤';
  }
  if (operator === OperatorType.LT) {
    return '<';
  }
  if (operator === OperatorType.EQ) {
    return '=';
  }
  return '≠';
}

export function commandText(command: ActionCommand): string {
  return command === ActionCommand.ON ? '开启' : '关闭';
}

export function conditionText(condition: Condition): string {
  if (condition.field === EnvField.OCCUPIED) {
    return condition.value === 1 ? '有人' : '无人';
  }
  if (condition.field === EnvField.TEMPERATURE) {
    return `${fieldLabel(condition.field)} ${operatorLabel(condition.operator)} ${condition.value}℃`;
  }
  return `${fieldLabel(condition.field)} ${operatorLabel(condition.operator)} ${condition.value} lx`;
}

export function ruleConditionSummary(rule: Rule): string {
  const parts: string[] = rule.conditions.map((item: Condition): string => conditionText(item));
  return parts.join(' 且 ');
}

export function ruleActionSummary(rule: Rule, devices: DeviceState[]): string {
  const parts: string[] = [];
  for (let i = 0; i < rule.actions.length; i++) {
    const action: RuleAction = rule.actions[i];
    const matched: DeviceState | undefined = devices.find((item: DeviceState): boolean => item.id === action.deviceId);
    const name: string = matched === undefined ? action.deviceId : matched.name;
    parts.push(`${name}${commandText(action.command)}`);
  }
  return parts.join('、');
}

export function envText(env: EnvState): string {
  return `${env.temperature}℃ · ${env.light} lx · ${env.occupied ? '有人' : '无人'}`;
}

export function sceneName(sceneId: string): string {
  const scenario = findScenario(sceneId);
  return scenario === undefined ? '自定义环境' : scenario.name;
}

export function sceneDescription(sceneId: string): string {
  const scenario = findScenario(sceneId);
  if (scenario === undefined) {
    return '手动调整的模拟环境，点击应用后会重新计算所有启用规则。';
  }
  return scenario.description;
}

export function deviceShortName(type: DeviceType): string {
  if (type === DeviceType.LIGHT) {
    return '灯';
  }
  if (type === DeviceType.AC) {
    return '空';
  }
  if (type === DeviceType.FAN) {
    return '风';
  }
  return '帘';
}

export function deviceBadgeColor(type: DeviceType): string {
  if (type === DeviceType.LIGHT) {
    return '#D89B32';
  }
  if (type === DeviceType.AC) {
    return '#4F86A8';
  }
  if (type === DeviceType.FAN) {
    return '#3C8C7B';
  }
  return '#8C7A5B';
}

export function deviceStateText(device: DeviceState): string {
  if (device.type === DeviceType.LIGHT) {
    return device.on ? `已开启 · 亮度 ${device.level}%` : `已关闭 · 亮度 ${device.level}%`;
  }
  if (device.type === DeviceType.AC) {
    return device.on ? `运行中 · 目标 ${device.level}℃` : `已关闭 · 目标 ${device.level}℃`;
  }
  if (device.type === DeviceType.FAN) {
    return device.on ? `运行中 · ${device.level} 档` : `已关闭 · ${device.level} 档`;
  }
  return device.on ? '窗帘已拉开' : '窗帘已闭合';
}

export function decisionOutcomeText(outcome: DecisionOutcome): string {
  if (outcome === DecisionOutcome.APPLIED) {
    return '已生效';
  }
  if (outcome === DecisionOutcome.SUPPRESSED) {
    return '被压制';
  }
  if (outcome === DecisionOutcome.UNCHANGED) {
    return '无变化';
  }
  return '一致';
}

export function decisionOutcomeColor(outcome: DecisionOutcome): string {
  if (outcome === DecisionOutcome.APPLIED) {
    return '#1F5C4A';
  }
  if (outcome === DecisionOutcome.SUPPRESSED) {
    return '#B84A3A';
  }
  return '#6D756E';
}

export function changeText(decision: ActionDecision): string {
  return `${decision.ruleName}(P${decision.rulePriority}) → ${decision.deviceName}${decision.actionLabel}`;
}

function twoDigits(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

export function formatTime(timestamp: number): string {
  const date = new Date(timestamp);
  return `${date.getMonth() + 1}月${date.getDate()}日 ${twoDigits(date.getHours())}:${twoDigits(date.getMinutes())}:${twoDigits(date.getSeconds())}`;
}
