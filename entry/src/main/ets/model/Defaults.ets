import { ActionCommand, AppSnapshot, Condition, DeviceState, DeviceType, EnvField, EnvState, OperatorType, Rule, RuleAction, Scenario, SCHEMA_VERSION } from './Models';

export interface LevelMeta {
  min: number;
  max: number;
  step: number;
  suffix: string;
}

export function copyEnv(source: EnvState): EnvState {
  return {
    temperature: source.temperature,
    light: source.light,
    occupied: source.occupied,
    sceneId: source.sceneId
  };
}

export function copyDevice(source: DeviceState): DeviceState {
  return {
    id: source.id,
    name: source.name,
    type: source.type,
    on: source.on,
    level: source.level
  };
}

export function copyDevices(source: DeviceState[]): DeviceState[] {
  return source.map((item: DeviceState): DeviceState => copyDevice(item));
}

export function copyRule(source: Rule): Rule {
  const conditions: Condition[] = source.conditions.map((item: Condition): Condition => {
    return { field: item.field, operator: item.operator, value: item.value };
  });
  const actions: RuleAction[] = source.actions.map((item: RuleAction): RuleAction => {
    return { deviceId: item.deviceId, command: item.command };
  });
  return {
    id: source.id,
    name: source.name,
    enabled: source.enabled,
    priority: source.priority,
    conditions: conditions,
    actions: actions
  };
}

export function copyRules(source: Rule[]): Rule[] {
  return source.map((item: Rule): Rule => copyRule(item));
}

export function copySnapshot(source: AppSnapshot): AppSnapshot {
  return {
    schemaVersion: source.schemaVersion,
    env: copyEnv(source.env),
    devices: copyDevices(source.devices),
    rules: copyRules(source.rules),
    logs: source.logs.slice()
  };
}

export function levelMeta(type: DeviceType): LevelMeta {
  if (type === DeviceType.LIGHT) {
    return { min: 10, max: 100, step: 10, suffix: '%' };
  }
  if (type === DeviceType.AC) {
    return { min: 16, max: 30, step: 1, suffix: '℃' };
  }
  if (type === DeviceType.FAN) {
    return { min: 1, max: 3, step: 1, suffix: '档' };
  }
  return { min: 0, max: 100, step: 25, suffix: '%' };
}

export function createDefaultEnv(): EnvState {
  return { temperature: 26, light: 250, occupied: true, sceneId: 'duskOccupied' };
}

export function createDefaultDevices(): DeviceState[] {
  return [
    { id: 'light', name: '照明灯', type: DeviceType.LIGHT, on: false, level: 80 },
    { id: 'ac', name: '空调', type: DeviceType.AC, on: false, level: 26 },
    { id: 'fan', name: '风扇', type: DeviceType.FAN, on: false, level: 2 },
    { id: 'curtain', name: '窗帘', type: DeviceType.CURTAIN, on: true, level: 100 }
  ];
}

export function createDefaultRules(): Rule[] {
  return [
    {
      id: 'R1',
      name: '有人学习',
      enabled: true,
      priority: 5,
      conditions: [
        { field: EnvField.OCCUPIED, operator: OperatorType.EQ, value: 1 },
        { field: EnvField.LIGHT, operator: OperatorType.LT, value: 300 }
      ],
      actions: [{ deviceId: 'light', command: ActionCommand.ON }]
    },
    {
      id: 'R2',
      name: '日光节电',
      enabled: true,
      priority: 3,
      conditions: [
        { field: EnvField.LIGHT, operator: OperatorType.GTE, value: 200 }
      ],
      actions: [{ deviceId: 'light', command: ActionCommand.OFF }]
    },
    {
      id: 'R3',
      name: '高温制冷',
      enabled: true,
      priority: 5,
      conditions: [
        { field: EnvField.OCCUPIED, operator: OperatorType.EQ, value: 1 },
        { field: EnvField.TEMPERATURE, operator: OperatorType.GTE, value: 28 }
      ],
      actions: [{ deviceId: 'ac', command: ActionCommand.ON }]
    },
    {
      id: 'R4',
      name: '高温通风',
      enabled: true,
      priority: 4,
      conditions: [
        { field: EnvField.TEMPERATURE, operator: OperatorType.GTE, value: 30 }
      ],
      actions: [{ deviceId: 'fan', command: ActionCommand.ON }]
    },
    {
      id: 'R5',
      name: '无人节能',
      enabled: true,
      priority: 6,
      conditions: [
        { field: EnvField.OCCUPIED, operator: OperatorType.EQ, value: 0 }
      ],
      actions: [
        { deviceId: 'light', command: ActionCommand.OFF },
        { deviceId: 'ac', command: ActionCommand.OFF },
        { deviceId: 'fan', command: ActionCommand.OFF }
      ]
    },
    {
      id: 'R6',
      name: '强光遮阳',
      enabled: true,
      priority: 2,
      conditions: [
        { field: EnvField.LIGHT, operator: OperatorType.GTE, value: 600 }
      ],
      actions: [{ deviceId: 'curtain', command: ActionCommand.OFF }]
    }
  ];
}

export function createDefaultSnapshot(): AppSnapshot {
  return {
    schemaVersion: SCHEMA_VERSION,
    env: createDefaultEnv(),
    devices: createDefaultDevices(),
    rules: createDefaultRules(),
    logs: []
  };
}

export function getScenarios(): Scenario[] {
  return [
    {
      id: 'summerNight',
      name: '夏夜有人',
      description: '30℃、150 lx 且有人：有人学习、高温制冷与高温通风同时命中。',
      temperature: 30,
      light: 150,
      occupied: true
    },
    {
      id: 'brightEmpty',
      name: '明亮空房',
      description: '26℃、600 lx 且无人：无人节能、日光节电与强光遮阳参与联动。',
      temperature: 26,
      light: 600,
      occupied: false
    },
    {
      id: 'duskOccupied',
      name: '傍晚有人',
      description: '26℃、250 lx 且有人：有人学习与日光节电同时命中，演示优先级冲突。',
      temperature: 26,
      light: 250,
      occupied: true
    }
  ];
}

export function findScenario(id: string): Scenario | undefined {
  const all: Scenario[] = getScenarios();
  for (let i = 0; i < all.length; i++) {
    if (all[i].id === id) {
      return all[i];
    }
  }
  return undefined;
}

export function envFromScenario(scenario: Scenario): EnvState {
  return {
    temperature: scenario.temperature,
    light: scenario.light,
    occupied: scenario.occupied,
    sceneId: scenario.id
  };
}
