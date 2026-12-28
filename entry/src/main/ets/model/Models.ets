export const SCHEMA_VERSION: number = 1;
export const MAX_LOGS: number = 30;
export const MAX_CONDITIONS: number = 2;
export const MAX_ACTIONS: number = 4;

export enum DeviceType {
  LIGHT = 'light',
  AC = 'ac',
  FAN = 'fan',
  CURTAIN = 'curtain'
}

export enum EnvField {
  TEMPERATURE = 'temperature',
  LIGHT = 'light',
  OCCUPIED = 'occupied'
}

export enum OperatorType {
  GTE = 'gte',
  GT = 'gt',
  LTE = 'lte',
  LT = 'lt',
  EQ = 'eq',
  NE = 'ne'
}

export enum ActionCommand {
  ON = 'on',
  OFF = 'off'
}

export enum DecisionOutcome {
  APPLIED = 'applied',
  SUPPRESSED = 'suppressed',
  UNCHANGED = 'unchanged',
  CONSISTENT = 'consistent'
}

export interface Condition {
  field: EnvField;
  operator: OperatorType;
  value: number;
}

export interface RuleAction {
  deviceId: string;
  command: ActionCommand;
}

export interface Rule {
  id: string;
  name: string;
  enabled: boolean;
  priority: number;
  conditions: Condition[];
  actions: RuleAction[];
}

export interface EnvState {
  temperature: number;
  light: number;
  occupied: boolean;
  sceneId: string;
}

export interface Scenario {
  id: string;
  name: string;
  description: string;
  temperature: number;
  light: number;
  occupied: boolean;
}

export interface DeviceState {
  id: string;
  name: string;
  type: DeviceType;
  on: boolean;
  level: number;
}

export interface ActionDecision {
  ruleId: string;
  ruleName: string;
  rulePriority: number;
  deviceId: string;
  deviceName: string;
  actionLabel: string;
  outcome: DecisionOutcome;
  reason: string;
}

export interface DeviceChange {
  deviceId: string;
  deviceName: string;
  beforeOn: boolean;
  afterOn: boolean;
}

export interface ExecutionResult {
  matchedRules: Rule[];
  decisions: ActionDecision[];
  changes: DeviceChange[];
  devices: DeviceState[];
  appliedCount: number;
  suppressedCount: number;
  unchangedCount: number;
  consistentCount: number;
}

export interface ExecutionRecord {
  id: string;
  executedAt: number;
  sceneName: string;
  envSnapshot: EnvState;
  matchedRuleSummaries: string[];
  decisions: ActionDecision[];
  changes: DeviceChange[];
  appliedCount: number;
  suppressedCount: number;
}

export interface AppSnapshot {
  schemaVersion: number;
  env: EnvState;
  devices: DeviceState[];
  rules: Rule[];
  logs: ExecutionRecord[];
}
