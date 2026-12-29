import { describe, it, expect } from '@ohos/hypium';
import { ActionCommand, AppSnapshot, Condition, DecisionOutcome, DeviceState, EnvField, EnvState, ExecutionRecord, ExecutionResult, OperatorType, Rule, RuleAction } from '../main/ets/model/Models';
import { createDefaultDevices, createDefaultRules, createDefaultSnapshot } from '../main/ets/model/Defaults';
import { evaluate, validateEnv, validateRule } from '../main/ets/domain/RuleEngine';
import { parseSnapshot, serializeSnapshot } from '../main/ets/domain/SnapshotCodec';

function findDevice(devices: DeviceState[], id: string): DeviceState | undefined {
  return devices.find((item: DeviceState): boolean => item.id === id);
}

function makeLightRule(id: string, name: string, priority: number, command: ActionCommand): Rule {
  return {
    id: id, name: name, enabled: true, priority: priority,
    conditions: [{ field: EnvField.LIGHT, operator: OperatorType.GTE, value: 200 }],
    actions: [{ deviceId: 'light', command: command }]
  };
}

function makeRecord(sequence: number, result: ExecutionResult, env: EnvState): ExecutionRecord {
  const summaries: string[] = result.matchedRules.map((rule: Rule): string => `${rule.name}(P${rule.priority})`);
  return {
    id: `log-${sequence}`,
    executedAt: 1798000000000 + sequence,
    sceneName: '测试场景',
    envSnapshot: env,
    matchedRuleSummaries: summaries,
    decisions: result.decisions,
    changes: result.changes,
    appliedCount: result.appliedCount,
    suppressedCount: result.suppressedCount
  };
}

export default function ruleEngineTest(): void {
  describe('RuleEngineAndSnapshot', () => {
    it('normal_summer_night', 0, () => {
      const env: EnvState = { temperature: 30, light: 150, occupied: true, sceneId: 'summerNight' };
      const result: ExecutionResult = evaluate(env, createDefaultDevices(), createDefaultRules());
      expect(result.matchedRules.length).assertEqual(3);
      expect(result.matchedRules[0].id).assertEqual('R1');
      expect(result.matchedRules[1].id).assertEqual('R3');
      expect(result.matchedRules[2].id).assertEqual('R4');
      expect(result.appliedCount).assertEqual(3);
      expect(result.suppressedCount).assertEqual(0);
      const light = findDevice(result.devices, 'light');
      const ac = findDevice(result.devices, 'ac');
      const fan = findDevice(result.devices, 'fan');
      expect(light === undefined ? false : light.on).assertEqual(true);
      expect(ac === undefined ? false : ac.on).assertEqual(true);
      expect(fan === undefined ? false : fan.on).assertEqual(true);
    });

    it('normal_bright_empty_after_summer', 0, () => {
      const rules: Rule[] = createDefaultRules();
      const devices: DeviceState[] = createDefaultDevices();
      const summer: EnvState = { temperature: 30, light: 150, occupied: true, sceneId: 'summerNight' };
      const first: ExecutionResult = evaluate(summer, devices, rules);
      const env: EnvState = { temperature: 26, light: 600, occupied: false, sceneId: 'brightEmpty' };
      const result: ExecutionResult = evaluate(env, first.devices, rules);
      expect(result.matchedRules.length).assertEqual(3);
      expect(result.matchedRules[0].id).assertEqual('R5');
      expect(result.matchedRules[1].id).assertEqual('R2');
      expect(result.matchedRules[2].id).assertEqual('R6');
      expect(result.decisions[0].outcome).assertEqual(DecisionOutcome.APPLIED);
      expect(result.appliedCount).assertEqual(4);
      expect(result.consistentCount).assertEqual(1);
      const light = findDevice(result.devices, 'light');
      const ac = findDevice(result.devices, 'ac');
      const fan = findDevice(result.devices, 'fan');
      const curtain = findDevice(result.devices, 'curtain');
      expect(light === undefined ? true : light.on).assertEqual(false);
      expect(ac === undefined ? true : ac.on).assertEqual(false);
      expect(fan === undefined ? true : fan.on).assertEqual(false);
      expect(curtain === undefined ? true : curtain.on).assertEqual(false);
    });

    it('boundary_temperature_28', 0, () => {
      const rules: Rule[] = createDefaultRules();
      const devices: DeviceState[] = createDefaultDevices();
      const atLimit: EnvState = { temperature: 28, light: 400, occupied: true, sceneId: 'custom' };
      const justBelow: EnvState = { temperature: 27.99, light: 400, occupied: true, sceneId: 'custom' };
      const hit: ExecutionResult = evaluate(atLimit, devices, rules);
      const miss: ExecutionResult = evaluate(justBelow, devices, rules);
      expect(hit.matchedRules.some((rule: Rule): boolean => rule.id === 'R3')).assertEqual(true);
      expect(miss.matchedRules.some((rule: Rule): boolean => rule.id === 'R3')).assertEqual(false);
      const ac = findDevice(hit.devices, 'ac');
      expect(ac === undefined ? false : ac.on).assertEqual(true);
    });

    it('boundary_light_199_200_300', 0, () => {
      const rules: Rule[] = createDefaultRules();
      const devices: DeviceState[] = createDefaultDevices();
      const env199: EnvState = { temperature: 26, light: 199, occupied: true, sceneId: 'custom' };
      const env200: EnvState = { temperature: 26, light: 200, occupied: true, sceneId: 'custom' };
      const env300: EnvState = { temperature: 26, light: 300, occupied: true, sceneId: 'custom' };
      const r199: ExecutionResult = evaluate(env199, devices, rules);
      const r200: ExecutionResult = evaluate(env200, devices, rules);
      const r300: ExecutionResult = evaluate(env300, devices, rules);
      expect(r199.matchedRules.length).assertEqual(1);
      expect(r199.matchedRules[0].id).assertEqual('R1');
      expect(r200.matchedRules.length).assertEqual(2);
      expect(r200.matchedRules[0].id).assertEqual('R1');
      expect(r200.matchedRules[1].id).assertEqual('R2');
      expect(r200.suppressedCount).assertEqual(1);
      expect(r200.decisions[1].outcome).assertEqual(DecisionOutcome.SUPPRESSED);
      expect(r300.matchedRules.length).assertEqual(1);
      expect(r300.matchedRules[0].id).assertEqual('R2');
    });

    it('boundary_conflict_priority_flip', 0, () => {
      const env: EnvState = { temperature: 26, light: 250, occupied: true, sceneId: 'duskOccupied' };
      const rules: Rule[] = createDefaultRules();
      const first: ExecutionResult = evaluate(env, createDefaultDevices(), rules);
      expect(first.matchedRules[0].id).assertEqual('R1');
      expect(first.devices[0].on).assertEqual(true);
      expect(first.suppressedCount).assertEqual(1);
      expect(first.decisions[1].outcome).assertEqual(DecisionOutcome.SUPPRESSED);
      rules[1].priority = 7;
      const second: ExecutionResult = evaluate(env, createDefaultDevices(), rules);
      expect(second.matchedRules[0].id).assertEqual('R2');
      expect(second.devices[0].on).assertEqual(false);
      expect(second.suppressedCount).assertEqual(1);
      expect(second.decisions[1].outcome).assertEqual(DecisionOutcome.SUPPRESSED);
    });

    it('boundary_equal_priority_keeps_order', 0, () => {
      const env: EnvState = { temperature: 26, light: 250, occupied: true, sceneId: 'custom' };
      const onRule: Rule = makeLightRule('A', '先开灯', 5, ActionCommand.ON);
      const offRule: Rule = makeLightRule('B', '后关灯', 5, ActionCommand.OFF);
      const first: ExecutionResult = evaluate(env, createDefaultDevices(), [onRule, offRule]);
      expect(first.matchedRules[0].id).assertEqual('A');
      expect(first.devices[0].on).assertEqual(true);
      expect(first.suppressedCount).assertEqual(1);
      expect(first.decisions[1].outcome).assertEqual(DecisionOutcome.SUPPRESSED);
      expect(first.decisions[1].reason).assertContain('同优先级但先执行的');
      const second: ExecutionResult = evaluate(env, createDefaultDevices(), [offRule, onRule]);
      expect(second.matchedRules[0].id).assertEqual('B');
      expect(second.devices[0].on).assertEqual(false);
      expect(second.suppressedCount).assertEqual(1);
      expect(second.decisions[1].outcome).assertEqual(DecisionOutcome.SUPPRESSED);
      expect(second.decisions[1].reason).assertContain('同优先级但先执行的');
    });

    it('exception_invalid_rule_fields', 0, () => {
      const bad: Rule = {
        id: 'bad', name: ' ', enabled: true, priority: 10, conditions: [],
        actions: [
          { deviceId: 'ghost', command: ActionCommand.ON },
          { deviceId: 'ghost', command: ActionCommand.OFF }
        ]
      };
      const message: string = validateRule(bad, createDefaultDevices()).join('|');
      expect(message).assertContain('规则名称不能为空');
      expect(message).assertContain('优先级须为 1 至 9 的整数');
      expect(message).assertContain('至少需要一条触发条件');
      expect(message).assertContain('指向不存在的设备');
      expect(message).assertContain('不能重复控制同一设备');
    });

    it('exception_invalid_env_throws', 0, () => {
      expect(() => evaluate(
        { temperature: 40, light: 250, occupied: true, sceneId: 'custom' },
        createDefaultDevices(), createDefaultRules()
      )).assertThrowError('模拟温度须在 16℃ 至 36℃ 之间');
      const lightErrors: string[] = validateEnv({ temperature: 26, light: 1001, occupied: true, sceneId: 'custom' });
      expect(lightErrors.join('|')).assertContain('光照须在 0 lx 至 1000 lx 之间');
    });

    it('normal_snapshot_roundtrip', 0, () => {
      const snapshot: AppSnapshot = createDefaultSnapshot();
      const result: ExecutionResult = evaluate(snapshot.env, snapshot.devices, snapshot.rules);
      snapshot.logs = [makeRecord(1, result, snapshot.env)];
      const raw: string = serializeSnapshot(snapshot);
      const loaded = parseSnapshot(raw);
      expect(loaded.restored).assertEqual(true);
      expect(loaded.warning).assertEqual('');
      expect(loaded.snapshot.rules.length).assertEqual(6);
      expect(loaded.snapshot.logs.length).assertEqual(1);
      expect(loaded.snapshot.env.sceneId).assertEqual('duskOccupied');
      expect(loaded.snapshot.devices.length).assertEqual(4);
    });

    it('boundary_snapshot_logs_are_capped', 0, () => {
      const snapshot: AppSnapshot = createDefaultSnapshot();
      const result: ExecutionResult = evaluate(snapshot.env, snapshot.devices, snapshot.rules);
      const records: ExecutionRecord[] = [];
      for (let i = 0; i < 35; i++) {
        records.push(makeRecord(i, result, snapshot.env));
      }
      snapshot.logs = records;
      const raw: string = serializeSnapshot(snapshot);
      const loaded = parseSnapshot(raw);
      expect(loaded.restored).assertEqual(true);
      expect(loaded.snapshot.logs.length).assertEqual(30);
      expect(loaded.snapshot.logs[0].id).assertEqual('log-0');
    });

    it('exception_corrupt_snapshot_falls_back', 0, () => {
      const loaded = parseSnapshot('{broken json');
      expect(loaded.restored).assertEqual(false);
      expect(loaded.warning).assertContain('损坏');
      expect(loaded.snapshot.rules.length).assertEqual(6);
      expect(loaded.snapshot.logs.length).assertEqual(0);
    });

    it('exception_invalid_snapshot_falls_back', 0, () => {
      const snapshot: AppSnapshot = createDefaultSnapshot();
      snapshot.env.temperature = 99;
      snapshot.rules[0].priority = 0;
      const raw: string = JSON.stringify(snapshot);
      const loaded = parseSnapshot(raw);
      expect(loaded.restored).assertEqual(false);
      expect(loaded.warning).assertContain('校验失败');
      expect(loaded.snapshot.env.temperature).assertEqual(26);
      expect(loaded.snapshot.rules[0].priority).assertEqual(5);
    });
  });
}
