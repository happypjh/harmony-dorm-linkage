import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  ActionCommand, ActionDecision, AppSnapshot, Condition, DecisionOutcome, DeviceChange, DeviceState,
  DeviceType, EnvField, EnvState, ExecutionRecord, ExecutionResult, MAX_ACTIONS, MAX_CONDITIONS,
  MAX_LOGS, OperatorType, Rule, RuleAction, Scenario, SCHEMA_VERSION
} from '../model/Models';
import {
  copyDevice, copyDevices, copyEnv, copyRule, copyRules, createDefaultDevices, createDefaultEnv,
  createDefaultRules, envFromScenario, getScenarios, levelMeta
} from '../model/Defaults';
import { evaluate, validateEnv, validateRule } from '../domain/RuleEngine';
import { AppRepository } from '../storage/AppRepository';
import {
  commandText, conditionText, decisionOutcomeColor, decisionOutcomeText, deviceBadgeColor,
  deviceShortName, deviceStateText, envText, formatTime, ruleActionSummary, ruleConditionSummary,
  sceneDescription, sceneName
} from '../common/Formatters';

interface OperatorChoice {
  label: string;
  value: OperatorType;
}

const OPERATOR_CHOICES: OperatorChoice[] = [
  { label: '≥', value: OperatorType.GTE },
  { label: '>', value: OperatorType.GT },
  { label: '≤', value: OperatorType.LTE },
  { label: '<', value: OperatorType.LT },
  { label: '=', value: OperatorType.EQ },
  { label: '≠', value: OperatorType.NE }
];

const BG: string = '#F3F1EA';
const CARD: string = '#FFFDF8';
const INK: string = '#1F2A24';
const MUTED: string = '#6D756E';
const GREEN: string = '#1F5C4A';
const GREEN_SOFT: string = '#E6F0EB';
const AMBER: string = '#D89B32';
const RED: string = '#B84A3A';

@Entry
@Component
struct Index {
  @State private ready: boolean = false;
  @State private activeTab: number = 0;
  @State private env: EnvState = createDefaultEnv();
  @State private draftEnv: EnvState = createDefaultEnv();
  @State private devices: DeviceState[] = createDefaultDevices();
  @State private rules: Rule[] = createDefaultRules();
  @State private logs: ExecutionRecord[] = [];
  @State private loadNotice: string = '';
  @State private saveError: string = '';

  @State private editorVisible: boolean = false;
  @State private editorOriginalId: string = '';
  @State private editorName: string = '';
  @State private editorEnabled: boolean = true;
  @State private editorPriority: number = 5;
  @State private editorConditions: Condition[] = [];
  @State private editorActions: RuleAction[] = [];
  @State private editorError: string = '';

  private repo: AppRepository | undefined = undefined;
  private pendingSnapshot: AppSnapshot | undefined = undefined;
  private saving: boolean = false;
  private recordSeq: number = 0;
  private scenarios: Scenario[] = [];

  aboutToAppear(): void {
    this.scenarios = getScenarios();
    this.initialize();
  }

  private async initialize(): Promise<void> {
    try {
      this.repo = new AppRepository(getContext(this) as common.UIAbilityContext);
      const loaded = await this.repo.load();
      this.loadSnapshot(loaded.snapshot);
      if (loaded.warning.length > 0) {
        this.loadNotice = loaded.warning;
      }
    } catch (error) {
      this.resetToDefault();
      this.loadNotice = '读取本地数据失败，当前使用默认配置。';
    }
    this.ready = true;
    if (this.logs.length === 0) {
      await this.evaluateAndPersist();
    }
  }

  private loadSnapshot(snapshot: AppSnapshot): void {
    this.env = copyEnv(snapshot.env);
    this.draftEnv = copyEnv(snapshot.env);
    this.devices = copyDevices(snapshot.devices);
    this.rules = copyRules(snapshot.rules);
    this.logs = snapshot.logs.slice(0, MAX_LOGS);
  }

  private resetToDefault(): void {
    this.env = createDefaultEnv();
    this.draftEnv = createDefaultEnv();
    this.devices = createDefaultDevices();
    this.rules = createDefaultRules();
    this.logs = [];
  }

  private buildSnapshot(): AppSnapshot {
    return {
      schemaVersion: SCHEMA_VERSION,
      env: copyEnv(this.env),
      devices: copyDevices(this.devices),
      rules: copyRules(this.rules),
      logs: this.logs.slice(0, MAX_LOGS)
    };
  }

  private async persist(): Promise<void> {
    this.pendingSnapshot = this.buildSnapshot();
    if (this.saving) {
      return;
    }
    this.saving = true;
    try {
      while (this.pendingSnapshot !== undefined) {
        const next: AppSnapshot = this.pendingSnapshot;
        this.pendingSnapshot = undefined;
        const repo: AppRepository | undefined = this.repo;
        if (repo !== undefined) {
          try {
            await repo.save(next);
            this.saveError = '';
          } catch (error) {
            this.saveError = '本地保存失败，当前修改尚未写入磁盘。';
          }
        }
      }
    } finally {
      this.saving = false;
    }
  }

  private retrySave(): void {
    this.saveError = '';
    this.persist();
  }

  private async evaluateAndPersist(): Promise<void> {
    const errors: string[] = validateEnv(this.env);
    if (errors.length > 0) {
      promptAction.showToast({ message: errors[0] });
      return;
    }
    try {
      const result: ExecutionResult = evaluate(this.env, this.devices, this.rules);
      const summaries: string[] = result.matchedRules.map((rule: Rule): string => {
        return `P${rule.priority} ${rule.name} · ${ruleConditionSummary(rule)}`;
      });
      this.recordSeq++;
      const record: ExecutionRecord = {
        id: `log-${Date.now()}-${this.recordSeq}`,
        executedAt: Date.now(),
        sceneName: sceneName(this.env.sceneId),
        envSnapshot: copyEnv(this.env),
        matchedRuleSummaries: summaries,
        decisions: result.decisions,
        changes: result.changes,
        appliedCount: result.appliedCount,
        suppressedCount: result.suppressedCount
      };
      this.devices = copyDevices(result.devices);
      this.logs = [record].concat(this.logs.slice(0, MAX_LOGS - 1));
      await this.persist();
    } catch (error) {
      promptAction.showToast({ message: (error as Error).message });
    }
  }

  private applyDraftEnv(): void {
    const next: EnvState = copyEnv(this.draftEnv);
    const errors: string[] = validateEnv(next);
    if (errors.length > 0) {
      promptAction.showToast({ message: errors[0] });
      return;
    }
    this.env = next;
    this.evaluateAndPersist();
  }

  private selectScenario(scenario: Scenario): void {
    const next: EnvState = envFromScenario(scenario);
    this.env = copyEnv(next);
    this.draftEnv = copyEnv(next);
    this.evaluateAndPersist();
  }

  private changeDraftTemperature(value: number): void {
    const next: EnvState = copyEnv(this.draftEnv);
    next.temperature = Math.round(value);
    next.sceneId = 'custom';
    this.draftEnv = next;
  }

  private changeDraftLight(value: number): void {
    const next: EnvState = copyEnv(this.draftEnv);
    next.light = Math.round(value);
    next.sceneId = 'custom';
    this.draftEnv = next;
  }

  private changeDraftOccupied(value: boolean): void {
    const next: EnvState = copyEnv(this.draftEnv);
    next.occupied = value;
    next.sceneId = 'custom';
    this.draftEnv = next;
  }

  private manualToggle(deviceId: string): void {
    this.devices = this.devices.map((item: DeviceState): DeviceState => {
      const next: DeviceState = copyDevice(item);
      if (next.id === deviceId) {
        next.on = !next.on;
      }
      return next;
    });
    this.persist();
  }

  private canNudgeLevel(device: DeviceState, direction: number): boolean {
    const meta = levelMeta(device.type);
    const next: number = device.level + direction * meta.step;
    return next >= meta.min && next <= meta.max;
  }

  private nudgeLevel(device: DeviceState, direction: number): void {
    if (!this.canNudgeLevel(device, direction)) {
      return;
    }
    const meta = levelMeta(device.type);
    const target: number = device.level + direction * meta.step;
    this.devices = this.devices.map((item: DeviceState): DeviceState => {
      const next: DeviceState = copyDevice(item);
      if (next.id === device.id) {
        next.level = target;
      }
      return next;
    });
    this.persist();
  }

  private levelText(device: DeviceState): string {
    return `${device.level}${levelMeta(device.type).suffix}`;
  }

  private activeRuleCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].enabled) {
        count++;
      }
    }
    return count;
  }

  private openNewRule(): void {
    this.editorOriginalId = '';
    this.editorName = '';
    this.editorEnabled = true;
    this.editorPriority = 5;
    this.editorConditions = [{ field: EnvField.TEMPERATURE, operator: OperatorType.GTE, value: 28 }];
    this.editorActions = [{ deviceId: 'ac', command: ActionCommand.ON }];
    this.editorError = '';
    this.editorVisible = true;
  }

  private openEditRule(rule: Rule): void {
    this.editorOriginalId = rule.id;
    this.editorName = rule.name;
    this.editorEnabled = rule.enabled;
    this.editorPriority = rule.priority;
    this.editorConditions = rule.conditions.map((item: Condition): Condition => {
      return { field: item.field, operator: item.operator, value: item.value };
    });
    this.editorActions = rule.actions.map((item: RuleAction): RuleAction => {
      return { deviceId: item.deviceId, command: item.command };
    });
    this.editorError = '';
    this.editorVisible = true;
  }

  private closeEditor(): void {
    this.editorVisible = false;
    this.editorError = '';
  }

  private nextRuleId(): string {
    let maxNumber: number = 0;
    for (let i = 0; i < this.rules.length; i++) {
      const existingId: string = this.rules[i].id;
      if (existingId.charAt(0) === 'R') {
        const suffix: string = existingId.substring(1);
        const parsed: number = Number(suffix);
        if (suffix.length > 0 && Number.isInteger(parsed) && parsed > maxNumber) {
          maxNumber = parsed;
        }
      }
    }
    let candidateNumber: number = maxNumber + 1;
    let candidate: string = `R${candidateNumber}`;
    while (this.rules.some((rule: Rule): boolean => rule.id === candidate)) {
      candidateNumber++;
      candidate = `R${candidateNumber}`;
    }
    return candidate;
  }

  private async saveEditor(): Promise<void> {
    const id: string = this.editorOriginalId.length > 0 ? this.editorOriginalId : this.nextRuleId();
    const candidate: Rule = {
      id: id,
      name: this.editorName.trim(),
      enabled: this.editorEnabled,
      priority: this.editorPriority,
      conditions: this.editorConditions.map((item: Condition): Condition => {
        return { field: item.field, operator: item.operator, value: item.value };
      }),
      actions: this.editorActions.map((item: RuleAction): RuleAction => {
        return { deviceId: item.deviceId, command: item.command };
      })
    };
    const errors: string[] = validateRule(candidate, this.devices);
    if (errors.length > 0) {
      this.editorError = errors.join('；');
      return;
    }
    const exists: boolean = this.rules.some((rule: Rule): boolean => rule.id === id);
    if (exists) {
      this.rules = this.rules.map((rule: Rule): Rule => rule.id === id ? candidate : copyRule(rule));
    } else {
      this.rules = this.rules.concat([candidate]);
    }
    this.editorVisible = false;
    this.editorError = '';
    await this.evaluateAndPersist();
    promptAction.showToast({ message: exists ? '规则已更新，联动结果已刷新' : '规则已添加，联动结果已刷新' });
  }

  private async toggleRule(ruleId: string, enabled: boolean): Promise<void> {
    this.rules = this.rules.map((rule: Rule): Rule => {
      const next: Rule = copyRule(rule);
      if (next.id === ruleId) {
        next.enabled = enabled;
      }
      return next;
    });
    await this.evaluateAndPersist();
  }

  private confirmDeleteRule(rule: Rule): void {
    AlertDialog.show({
      title: '删除规则',
      message: `确定删除「${rule.name}」吗？已产生的执行日志会保留。`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: RED,
        action: () => {
          this.deleteRule(rule.id);
        }
      }
    });
  }

  private async deleteRule(ruleId: string): Promise<void> {
    this.rules = this.rules.filter((rule: Rule): boolean => rule.id !== ruleId);
    await this.evaluateAndPersist();
    promptAction.showToast({ message: '规则已删除，历史日志已保留' });
  }

  private editorSetConditionField(index: number, field: EnvField): void {
    this.editorConditions = this.editorConditions.map((item: Condition, current: number): Condition => {
      if (current !== index) {
        return { field: item.field, operator: item.operator, value: item.value };
      }
      if (field === EnvField.OCCUPIED) {
        return { field: field, operator: OperatorType.EQ, value: 1 };
      }
      if (field === EnvField.TEMPERATURE) {
        return { field: field, operator: OperatorType.GTE, value: 28 };
      }
      return { field: field, operator: OperatorType.LT, value: 300 };
    });
  }

  private editorSetConditionOperator(index: number, operator: OperatorType): void {
    this.editorConditions = this.editorConditions.map((item: Condition, current: number): Condition => {
      if (current !== index) {
        return { field: item.field, operator: item.operator, value: item.value };
      }
      return { field: item.field, operator: operator, value: item.value };
    });
  }

  private editorSetOccupiedValue(index: number, value: number): void {
    this.editorConditions = this.editorConditions.map((item: Condition, current: number): Condition => {
      if (current !== index) {
        return { field: item.field, operator: item.operator, value: item.value };
      }
      return { field: EnvField.OCCUPIED, operator: OperatorType.EQ, value: value };
    });
  }

  private editorNudgeCondition(index: number, direction: number): void {
    const condition: Condition = this.editorConditions[index];
    if (condition.field === EnvField.OCCUPIED) {
      return;
    }
    const isTemperature: boolean = condition.field === EnvField.TEMPERATURE;
    const step: number = isTemperature ? 1 : 50;
    const min: number = isTemperature ? 16 : 0;
    const max: number = isTemperature ? 36 : 1000;
    const nextValue: number = Math.max(min, Math.min(max, condition.value + direction * step));
    this.editorConditions = this.editorConditions.map((item: Condition, current: number): Condition => {
      if (current !== index) {
        return { field: item.field, operator: item.operator, value: item.value };
      }
      return { field: item.field, operator: item.operator, value: nextValue };
    });
  }

  private editorThresholdText(condition: Condition): string {
    if (condition.field === EnvField.TEMPERATURE) {
      return `${condition.value}℃`;
    }
    return `${condition.value} lx`;
  }

  private editorAddCondition(): void {
    if (this.editorConditions.length >= MAX_CONDITIONS) {
      return;
    }
    this.editorConditions = this.editorConditions.concat([
      { field: EnvField.LIGHT, operator: OperatorType.LT, value: 300 }
    ]);
  }

  private editorRemoveCondition(index: number): void {
    if (this.editorConditions.length <= 1) {
      return;
    }
    this.editorConditions = this.editorConditions.filter((item: Condition, current: number): boolean => current !== index);
  }

  private editorSetActionDevice(index: number, deviceId: string): void {
    this.editorActions = this.editorActions.map((item: RuleAction, current: number): RuleAction => {
      if (current !== index) {
        return { deviceId: item.deviceId, command: item.command };
      }
      return { deviceId: deviceId, command: item.command };
    });
  }

  private editorSetActionCommand(index: number, command: ActionCommand): void {
    this.editorActions = this.editorActions.map((item: RuleAction, current: number): RuleAction => {
      if (current !== index) {
        return { deviceId: item.deviceId, command: item.command };
      }
      return { deviceId: item.deviceId, command: command };
    });
  }

  private editorAddAction(): void {
    if (this.editorActions.length >= MAX_ACTIONS) {
      return;
    }
    const candidateIds: string[] = ['light', 'ac', 'fan', 'curtain'];
    let nextDeviceId: string = '';
    for (let i = 0; i < candidateIds.length; i++) {
      const inUse: boolean = this.editorActions.some((item: RuleAction): boolean => item.deviceId === candidateIds[i]);
      if (!inUse) {
        nextDeviceId = candidateIds[i];
        break;
      }
    }
    if (nextDeviceId.length === 0) {
      return;
    }
    this.editorActions = this.editorActions.concat([{ deviceId: nextDeviceId, command: ActionCommand.ON }]);
  }

  private editorRemoveAction(index: number): void {
    if (this.editorActions.length <= 1) {
      return;
    }
    this.editorActions = this.editorActions.filter((item: RuleAction, current: number): boolean => current !== index);
  }

  @Builder
  private titleBlock(title: string, subtitle: string) {
    Column({ space: 2 }) {
      Text(title)
        .fontSize(27)
        .fontWeight(FontWeight.Bold)
        .fontColor(INK)
      Text(subtitle)
        .fontSize(11)
        .fontColor(MUTED)
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
  }

  @Builder
  private noticeBar(message: string, retry: boolean) {
    Column() {
      Row({ space: 10 }) {
        Text(message)
          .fontSize(12)
          .fontColor(retry ? '#8A3A2D' : '#6A5424')
          .lineHeight(18)
          .layoutWeight(1)
        Text(retry ? '重试' : '知道了')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(retry ? RED : '#8A6B2F')
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .onClick(() => {
            if (retry) {
              this.retrySave();
            } else {
              this.loadNotice = '';
            }
          })
      }
      .width('100%')
      .padding(12)
      .backgroundColor(retry ? '#FBE6E1' : '#FFF2D6')
      .borderRadius(12)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 8 })
  }

  @Builder
  private loadingView() {
    Column({ space: 12 }) {
      LoadingProgress()
        .width(38)
        .height(38)
        .color(GREEN)
      Text('正在恢复本地配置…')
        .fontSize(13)
        .fontColor(MUTED)
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private dashboardPage() {
    Scroll() {
      Column({ space: 16 }) {
        Row() {
          this.titleBlock('联动实验室', '栖居联动 · 智能宿舍')
          Text('Mock 环境')
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(GREEN)
            .backgroundColor(GREEN_SOFT)
            .padding({ left: 9, right: 9, top: 6, bottom: 6 })
            .borderRadius(10)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        this.heroCard()
        this.scenarioSection()
        this.environmentSection()
        this.deviceSection()
        this.latestSection()
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 30 })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor(BG)
    .scrollBar(BarState.Off)
  }

  @Builder
  private heroCard() {
    Column({ space: 12 }) {
      Row() {
        Text('RULE-DRIVEN DORM')
          .fontSize(10)
          .letterSpacing(1)
          .fontColor('#B9D5C8')
          .layoutWeight(1)
        Text(`${this.activeRuleCount()}/${this.rules.length} 条规则启用`)
          .fontSize(10)
          .fontColor('#D5E6DD')
      }
      .width('100%')

      Text(sceneName(this.env.sceneId))
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .width('100%')
      Text(sceneDescription(this.env.sceneId))
        .fontSize(12)
        .fontColor('#D5E6DD')
        .lineHeight(19)
        .width('100%')
      Row({ space: 8 }) {
        Text(`命中 ${this.logs.length > 0 ? this.logs[0].matchedRuleSummaries.length : 0} 条规则`)
          .fontSize(11)
          .fontColor('#E9F5EF')
          .backgroundColor('#2E6E5A')
          .padding({ left: 9, right: 9, top: 5, bottom: 5 })
          .borderRadius(9)
        if (this.logs.length > 0 && this.logs[0].suppressedCount > 0) {
          Text(`冲突 ${this.logs[0].suppressedCount} 处`)
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFE4AA')
            .backgroundColor('#73521C')
            .padding({ left: 9, right: 9, top: 5, bottom: 5 })
            .borderRadius(9)
        }
        if (this.logs.length > 0 && this.logs[0].appliedCount > 0) {
          Text(`生效 ${this.logs[0].appliedCount} 项`)
            .fontSize(11)
            .fontColor('#E9F5EF')
            .backgroundColor('#2E6E5A')
            .padding({ left: 9, right: 9, top: 5, bottom: 5 })
            .borderRadius(9)
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(18)
    .backgroundColor(GREEN)
    .borderRadius(22)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private scenarioSection() {
    Column({ space: 10 }) {
      Row() {
        Text('场景演练')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
          .layoutWeight(1)
        Text('一键切换模拟环境')
          .fontSize(11)
          .fontColor(MUTED)
      }
      .width('100%')

      Row({ space: 8 }) {
        ForEach(this.scenarios, (item: Scenario) => {
          Column({ space: 4 }) {
            Text(item.name)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.env.sceneId === item.id ? '#FFFFFF' : INK)
            Text(`${item.temperature}℃ · ${item.light} lx`)
              .fontSize(10)
              .fontColor(this.env.sceneId === item.id ? '#CDE2D7' : MUTED)
            Text(item.occupied ? '有人' : '无人')
              .fontSize(10)
              .fontColor(this.env.sceneId === item.id ? '#FFE4AA' : '#987B42')
          }
          .layoutWeight(1)
          .padding({ top: 10, bottom: 10, left: 4, right: 4 })
          .backgroundColor(this.env.sceneId === item.id ? GREEN : CARD)
          .borderRadius(14)
          .alignItems(HorizontalAlign.Center)
          .onClick(() => {
            this.selectScenario(item);
          })
        }, (item: Scenario): string => item.id)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private environmentSection() {
    Column({ space: 10 }) {
      Row() {
        Text('模拟环境')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
          .layoutWeight(1)
        Text('调整后点击执行')
          .fontSize(11)
          .fontColor(MUTED)
      }
      .width('100%')

      Row() {
        Text('温度')
          .fontSize(13)
          .fontColor('#49544D')
          .layoutWeight(1)
        Text(`${this.draftEnv.temperature}℃`)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(GREEN)
      }
      .width('100%')
      Slider({ value: this.draftEnv.temperature, min: 16, max: 36, step: 1 })
        .selectedColor(GREEN)
        .trackColor('#E5E1D7')
        .blockColor(GREEN)
        .onChange((value: number) => {
          this.changeDraftTemperature(value);
        })

      Row() {
        Text('光照')
          .fontSize(13)
          .fontColor('#49544D')
          .layoutWeight(1)
        Text(`${this.draftEnv.light} lx`)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(GREEN)
      }
      .width('100%')
      Slider({ value: this.draftEnv.light, min: 0, max: 1000, step: 50 })
        .selectedColor(GREEN)
        .trackColor('#E5E1D7')
        .blockColor(GREEN)
        .onChange((value: number) => {
          this.changeDraftLight(value);
        })

      Row() {
        Column({ space: 2 }) {
          Text('人体存在')
            .fontSize(13)
            .fontColor('#49544D')
          Text('用于“有人 / 无人”条件判断')
            .fontSize(10)
            .fontColor(MUTED)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.draftEnv.occupied })
          .selectedColor(GREEN)
          .onChange((isOn: boolean) => {
            this.changeDraftOccupied(isOn);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Button('应用环境并执行联动')
        .width('100%')
        .height(42)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(GREEN)
        .fontColor('#FFFFFF')
        .borderRadius(13)
        .onClick(() => {
          this.applyDraftEnv();
        })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(CARD)
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private deviceSection() {
    Column({ space: 10 }) {
      Row() {
        Text('设备状态')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
          .layoutWeight(1)
        Text('手动调试并立即保存')
          .fontSize(11)
          .fontColor(MUTED)
      }
      .width('100%')

      if (this.devices.length === 4) {
        Row({ space: 10 }) {
          ForEach(this.devices.slice(0, 2), (device: DeviceState) => {
            Column() {
              this.deviceCard(device);
            }
            .layoutWeight(1)
          }, (device: DeviceState): string => `${device.id}_${device.on}_${device.level}`)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        Row({ space: 10 }) {
          ForEach(this.devices.slice(2, 4), (device: DeviceState) => {
            Column() {
              this.deviceCard(device);
            }
            .layoutWeight(1)
          }, (device: DeviceState): string => `${device.id}_${device.on}_${device.level}`)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private deviceCard(device: DeviceState) {
    Column({ space: 6 }) {
      Row() {
        Text(deviceShortName(device.type))
          .width(30)
          .height(30)
          .lineHeight(30)
          .textAlign(TextAlign.Center)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor(deviceBadgeColor(device.type))
          .borderRadius(10)
        Blank()
        Text(device.on ? 'ON' : 'OFF')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(device.on ? GREEN : '#8B918A')
          .backgroundColor(device.on ? '#E2F1EA' : '#F0EEE8')
          .padding({ left: 6, right: 6, top: 3, bottom: 3 })
          .borderRadius(8)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(device.name)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(INK)
        .width('100%')
      Text(deviceStateText(device))
        .fontSize(11)
        .fontColor(MUTED)
        .lineHeight(15)
        .height(30)
        .width('100%')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Row({ space: 5 }) {
        Button(device.type === DeviceType.CURTAIN ? (device.on ? '闭合' : '拉开') : (device.on ? '关闭' : '开启'))
          .fontSize(11)
          .height(28)
          .padding(0)
          .layoutWeight(1)
          .backgroundColor(device.on ? '#F1E8D9' : GREEN)
          .fontColor(device.on ? '#785B32' : '#FFFFFF')
          .borderRadius(9)
          .onClick(() => {
            this.manualToggle(device.id);
          })
        if (device.type !== DeviceType.CURTAIN) {
          Button('−')
            .width(24)
            .height(28)
            .padding(0)
            .fontSize(15)
            .backgroundColor('#EFEAE0')
            .fontColor('#5B4B2E')
            .borderRadius(8)
            .enabled(this.canNudgeLevel(device, -1))
            .opacity(this.canNudgeLevel(device, -1) ? 1 : 0.35)
            .onClick(() => {
              this.nudgeLevel(device, -1);
            })
          Text(this.levelText(device))
            .width(36)
            .fontSize(11)
            .fontColor('#5A665E')
            .textAlign(TextAlign.Center)
          Button('+')
            .width(24)
            .height(28)
            .padding(0)
            .fontSize(15)
            .backgroundColor('#EFEAE0')
            .fontColor('#5B4B2E')
            .borderRadius(8)
            .enabled(this.canNudgeLevel(device, 1))
            .opacity(this.canNudgeLevel(device, 1) ? 1 : 0.35)
            .onClick(() => {
              this.nudgeLevel(device, 1);
            })
        } else {
          Text('仅支持开合')
            .fontSize(10)
            .fontColor('#9A9F99')
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(12)
    .backgroundColor(CARD)
    .borderRadius(18)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private latestSection() {
    Column({ space: 10 }) {
      Row() {
        Text('最近一次联动')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
          .layoutWeight(1)
        Text('查看完整日志 →')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(GREEN)
          .onClick(() => {
            this.activeTab = 2;
          })
      }
      .width('100%')

      if (this.logs.length > 0) {
        this.latestCard(this.logs[0]);
      } else {
        Text('还没有执行记录。调整模拟环境后点击“应用环境并执行联动”。')
          .fontSize(12)
          .fontColor(MUTED)
          .lineHeight(19)
          .width('100%')
          .padding(14)
          .backgroundColor(CARD)
          .borderRadius(18)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private latestCard(record: ExecutionRecord) {
    Column({ space: 9 }) {
      Row() {
        Text(record.sceneName)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
          .layoutWeight(1)
        Text(formatTime(record.executedAt))
          .fontSize(10)
          .fontColor(MUTED)
      }
      .width('100%')
      Text(envText(record.envSnapshot))
        .fontSize(11)
        .fontColor('#5A665E')
      Row({ space: 8 }) {
        Text(`命中 ${record.matchedRuleSummaries.length}`)
          .fontSize(10)
          .fontColor('#3D4C44')
          .backgroundColor('#F0EEE7')
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(8)
        Text(`生效 ${record.appliedCount}`)
          .fontSize(10)
          .fontColor(GREEN)
          .backgroundColor('#E2F1EA')
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(8)
        Text(`压制 ${record.suppressedCount}`)
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(record.suppressedCount > 0 ? '#9A4D3D' : MUTED)
          .backgroundColor(record.suppressedCount > 0 ? '#FBE6E1' : '#F0EEE7')
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(8)
      }
      .width('100%')
      if (record.suppressedCount > 0) {
        Text(`发现 ${record.suppressedCount} 处冲突，已按优先级保留先执行的动作。可到“执行日志”查看判定依据。`)
          .fontSize(11)
          .fontColor('#99561F')
          .lineHeight(18)
          .width('100%')
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD)
    .borderRadius(18)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private ruleCenterPage() {
    Scroll() {
      Column({ space: 14 }) {
        Row({ space: 10 }) {
          this.titleBlock('规则编排', '优先级高者先执行，同级按列表顺序')
          Button('+ 新建')
            .height(36)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .backgroundColor(GREEN)
            .fontColor('#FFFFFF')
            .borderRadius(12)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              this.openNewRule();
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Column({ space: 4 }) {
          Text('执行规则')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(GREEN)
          Text('先比较优先级（P9 最高），优先级相同时比较列表顺序。同一设备出现不同指令时，先执行的生效，后执行的在日志中标记为“被压制”。')
            .fontSize(11)
            .fontColor('#526159')
            .lineHeight(17)
            .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor(GREEN_SOFT)
        .borderRadius(14)
        .alignItems(HorizontalAlign.Start)

        if (this.rules.length === 0) {
          Column({ space: 10 }) {
            Text('暂无规则')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(INK)
            Text('没有规则时执行联动不会改变设备。先创建一条规则，再回到总览演练。')
              .fontSize(12)
              .fontColor(MUTED)
              .lineHeight(19)
              .textAlign(TextAlign.Center)
            Button('创建第一条规则')
              .height(36)
              .fontSize(13)
              .backgroundColor(GREEN)
              .fontColor('#FFFFFF')
              .borderRadius(12)
              .onClick(() => {
                this.openNewRule();
              })
          }
          .width('100%')
          .padding(24)
          .backgroundColor(CARD)
          .borderRadius(18)
        } else {
          ForEach(this.rules, (rule: Rule) => {
            this.ruleCard(rule);
          }, (rule: Rule): string => JSON.stringify(rule))
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 30 })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor(BG)
    .scrollBar(BarState.Off)
  }

  @Builder
  private ruleCard(rule: Rule) {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Text(`P${rule.priority}`)
          .width(36)
          .height(36)
          .lineHeight(36)
          .textAlign(TextAlign.Center)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor(rule.enabled ? GREEN : '#A6ADA7')
          .borderRadius(10)
        Column({ space: 2 }) {
          Text(rule.name)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(INK)
          Text(`编号 ${rule.id}`)
            .fontSize(10)
            .fontColor('#8A918B')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: rule.enabled })
          .selectedColor(GREEN)
          .onChange((isOn: boolean) => {
            if (isOn !== rule.enabled) {
              this.toggleRule(rule.id, isOn);
            }
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Column({ space: 4 }) {
        Text(`当 ${ruleConditionSummary(rule)}`)
          .fontSize(12)
          .fontColor(rule.enabled ? '#35423B' : '#959D97')
          .lineHeight(18)
          .width('100%')
        Text(`→ ${ruleActionSummary(rule, this.devices)}`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(rule.enabled ? GREEN : '#959D97')
          .lineHeight(18)
          .width('100%')
      }
      .width('100%')
      .padding(10)
      .backgroundColor('#F4F2EB')
      .borderRadius(12)
      .alignItems(HorizontalAlign.Start)

      Row({ space: 8 }) {
        Button('编辑')
          .layoutWeight(1)
          .height(34)
          .fontSize(12)
          .backgroundColor('#E9E4D8')
          .fontColor('#5B4B2E')
          .borderRadius(10)
          .onClick(() => {
            this.openEditRule(rule);
          })
        Button('删除')
          .layoutWeight(1)
          .height(34)
          .fontSize(12)
          .backgroundColor('#F8E8E2')
          .fontColor(RED)
          .borderRadius(10)
          .onClick(() => {
            this.confirmDeleteRule(rule);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD)
    .borderRadius(18)
    .opacity(rule.enabled ? 1 : 0.86)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private logsPage() {
    Scroll() {
      Column({ space: 14 }) {
        Column({ space: 2 }) {
          Text('执行日志')
            .fontSize(27)
            .fontWeight(FontWeight.Bold)
            .fontColor(INK)
          Text('最近 30 条 · 保存触发条件、动作顺序与冲突判定')
            .fontSize(11)
            .fontColor(MUTED)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        if (this.logs.length === 0) {
          Column({ space: 10 }) {
            Text('还没有执行记录')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(INK)
            Text('完成一次环境应用后，命中的规则、执行顺序和冲突压制都会记录在这里。')
              .fontSize(12)
              .fontColor(MUTED)
              .lineHeight(19)
              .textAlign(TextAlign.Center)
            Button('去设置环境')
              .height(36)
              .fontSize(13)
              .backgroundColor(GREEN)
              .fontColor('#FFFFFF')
              .borderRadius(12)
              .onClick(() => {
                this.activeTab = 0;
              })
          }
          .width('100%')
          .padding(24)
          .backgroundColor(CARD)
          .borderRadius(18)
        } else {
          ForEach(this.logs, (record: ExecutionRecord) => {
            this.logCard(record);
          }, (record: ExecutionRecord): string => record.id)
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 30 })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor(BG)
    .scrollBar(BarState.Off)
  }

  @Builder
  private logCard(record: ExecutionRecord) {
    Column({ space: 10 }) {
      Row() {
        Column({ space: 2 }) {
          Text(record.sceneName)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(INK)
          Text(formatTime(record.executedAt))
            .fontSize(10)
            .fontColor(MUTED)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        if (record.suppressedCount > 0) {
          Text(`${record.suppressedCount} 处冲突`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#9A4D3D')
            .backgroundColor('#FBE6E1')
            .padding({ left: 8, right: 8, top: 5, bottom: 5 })
            .borderRadius(9)
        } else {
          Text('无冲突')
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(GREEN)
            .backgroundColor('#E2F1EA')
            .padding({ left: 8, right: 8, top: 5, bottom: 5 })
            .borderRadius(9)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(envText(record.envSnapshot))
        .fontSize(11)
        .fontColor('#556158')
        .padding({ left: 9, right: 9, top: 5, bottom: 5 })
        .backgroundColor('#F0EEE7')
        .borderRadius(8)

      Column({ space: 4 }) {
        Text('命中规则（按执行顺序）')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(MUTED)
        if (record.matchedRuleSummaries.length === 0) {
          Text('没有规则命中，设备状态保持不变。')
            .fontSize(11)
            .fontColor('#7B837D')
            .lineHeight(17)
            .width('100%')
        } else {
          ForEach(record.matchedRuleSummaries, (summary: string, index: number) => {
            Text(`${index + 1}. ${summary}`)
              .fontSize(11)
              .fontColor('#35423B')
              .lineHeight(18)
              .width('100%')
          }, (summary: string, index: number): string => `${record.id}_rule_${index}`)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Divider()
        .color('#ECE8DE')

      Column({ space: 7 }) {
        Text('动作判定')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(MUTED)
        ForEach(record.decisions, (item: ActionDecision, index: number) => {
          Column({ space: 3 }) {
            Row({ space: 6 }) {
              Text(decisionOutcomeText(item.outcome))
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(decisionOutcomeColor(item.outcome))
                .backgroundColor(item.outcome === DecisionOutcome.APPLIED ? '#E2F1EA' : (item.outcome === DecisionOutcome.SUPPRESSED ? '#FBE6E1' : '#F0EEE8'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(7)
              Text(`${item.ruleName}(P${item.rulePriority})`)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(INK)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(`${item.deviceName} · ${item.actionLabel}`)
                .fontSize(11)
                .fontColor('#35423B')
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            Text(item.reason)
              .fontSize(10)
              .fontColor(item.outcome === DecisionOutcome.SUPPRESSED ? '#9A4D3D' : '#7A827C')
              .lineHeight(16)
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }, (item: ActionDecision, index: number): string => `${record.id}_dec_${index}`)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      if (record.changes.length > 0) {
        Column({ space: 4 }) {
          Text('设备变化')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(MUTED)
          ForEach(record.changes, (change: DeviceChange, index: number) => {
            Text(`${change.deviceName}：${change.beforeOn ? '开启' : '关闭'} → ${change.afterOn ? '开启' : '关闭'}`)
              .fontSize(11)
              .fontColor(GREEN)
              .width('100%')
          }, (change: DeviceChange, index: number): string => `${record.id}_chg_${index}`)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(CARD)
    .borderRadius(18)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private editorOverlay() {
    Column() {
      Row() {
        Text('取消')
          .fontSize(14)
          .fontColor(MUTED)
          .padding(8)
          .onClick(() => {
            this.closeEditor();
          })
        Text(this.editorOriginalId.length > 0 ? '编辑规则' : '新建规则')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('保存')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(GREEN)
          .padding(8)
          .onClick(() => {
            this.saveEditor();
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 14, bottom: 10 })
      .backgroundColor(CARD)
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 14 }) {
          if (this.editorError.length > 0) {
            Text(this.editorError)
              .fontSize(12)
              .fontColor('#8A3A2D')
              .lineHeight(18)
              .width('100%')
              .padding(12)
              .backgroundColor('#FBE6E1')
              .borderRadius(12)
          }

          Column({ space: 7 }) {
            Text('规则名称')
              .fontSize(12)
              .fontColor(MUTED)
              .width('100%')
            TextInput({ text: this.editorName, placeholder: '例如：午休节能' })
              .height(44)
              .fontSize(15)
              .backgroundColor(CARD)
              .borderRadius(12)
              .padding({ left: 12, right: 12 })
              .maxLength(20)
              .onChange((value: string) => {
                this.editorName = value;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Row({ space: 8 }) {
            Text('优先级')
              .fontSize(13)
              .fontColor('#49544D')
              .layoutWeight(1)
            Button('−')
              .width(32)
              .height(30)
              .padding(0)
              .fontSize(16)
              .backgroundColor('#EFEAE0')
              .fontColor('#5B4B2E')
              .borderRadius(9)
              .enabled(this.editorPriority > 1)
              .opacity(this.editorPriority > 1 ? 1 : 0.35)
              .onClick(() => {
                this.editorPriority = Math.max(1, this.editorPriority - 1);
              })
            Text(`P${this.editorPriority}`)
              .width(38)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(GREEN)
              .textAlign(TextAlign.Center)
            Button('+')
              .width(32)
              .height(30)
              .padding(0)
              .fontSize(16)
              .backgroundColor('#EFEAE0')
              .fontColor('#5B4B2E')
              .borderRadius(9)
              .enabled(this.editorPriority < 9)
              .opacity(this.editorPriority < 9 ? 1 : 0.35)
              .onClick(() => {
                this.editorPriority = Math.min(9, this.editorPriority + 1);
              })
          }
          .width('100%')
          .padding(12)
          .backgroundColor(CARD)
          .borderRadius(14)
          .alignItems(VerticalAlign.Center)

          Row() {
            Column({ space: 2 }) {
              Text('启用规则')
                .fontSize(13)
                .fontColor('#49544D')
              Text('停用后不参与任何联动计算')
                .fontSize(10)
                .fontColor(MUTED)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.editorEnabled })
              .selectedColor(GREEN)
              .onChange((isOn: boolean) => {
                this.editorEnabled = isOn;
              })
          }
          .width('100%')
          .padding(12)
          .backgroundColor(CARD)
          .borderRadius(14)
          .alignItems(VerticalAlign.Center)

          Row() {
            Text('触发条件')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(INK)
              .layoutWeight(1)
            Text('全部满足（AND）')
              .fontSize(11)
              .fontColor(MUTED)
          }
          .width('100%')

          ForEach(this.editorConditions, (condition: Condition, index: number) => {
            this.editorConditionCard(condition, index);
          }, (condition: Condition, index: number): string => `${index}_${condition.field}_${condition.operator}_${condition.value}`)

          if (this.editorConditions.length < MAX_CONDITIONS) {
            Button('+ 添加条件')
              .width('100%')
              .height(36)
              .fontSize(12)
              .backgroundColor(GREEN_SOFT)
              .fontColor(GREEN)
              .borderRadius(12)
              .onClick(() => {
                this.editorAddCondition();
              })
          }

          Row() {
            Text('执行动作')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(INK)
              .layoutWeight(1)
            Text('按规则顺序执行')
              .fontSize(11)
              .fontColor(MUTED)
          }
          .width('100%')
          .padding({ top: 4 })

          ForEach(this.editorActions, (action: RuleAction, index: number) => {
            this.editorActionCard(action, index);
          }, (action: RuleAction, index: number): string => `${index}_${action.deviceId}_${action.command}`)

          if (this.editorActions.length < MAX_ACTIONS) {
            Button('+ 添加动作')
              .width('100%')
              .height(36)
              .fontSize(12)
              .backgroundColor(GREEN_SOFT)
              .fontColor(GREEN)
              .borderRadius(12)
              .onClick(() => {
                this.editorAddAction();
              })
          }

          Text('提示：同一设备被多条规则控制且指令相反时，先执行的高优先级规则生效。')
            .fontSize(11)
            .fontColor(MUTED)
            .lineHeight(18)
            .width('100%')
            .padding({ bottom: 20 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 52 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(BG)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(BG)
  }

  @Builder
  private editorConditionCard(condition: Condition, index: number) {
    Column({ space: 8 }) {
      Row() {
        Text(`条件 ${index + 1}`)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor('#49544D')
          .layoutWeight(1)
        if (this.editorConditions.length > 1) {
          Text('移除')
            .fontSize(11)
            .fontColor(RED)
            .padding({ left: 8, top: 2, bottom: 2 })
            .onClick(() => {
              this.editorRemoveCondition(index);
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 6 }) {
        Button('温度')
          .layoutWeight(1)
          .height(30)
          .padding(0)
          .fontSize(12)
          .backgroundColor(condition.field === EnvField.TEMPERATURE ? GREEN : '#F1EEE6')
          .fontColor(condition.field === EnvField.TEMPERATURE ? '#FFFFFF' : '#5A665E')
          .borderRadius(9)
          .onClick(() => {
            this.editorSetConditionField(index, EnvField.TEMPERATURE);
          })
        Button('光照')
          .layoutWeight(1)
          .height(30)
          .padding(0)
          .fontSize(12)
          .backgroundColor(condition.field === EnvField.LIGHT ? GREEN : '#F1EEE6')
          .fontColor(condition.field === EnvField.LIGHT ? '#FFFFFF' : '#5A665E')
          .borderRadius(9)
          .onClick(() => {
            this.editorSetConditionField(index, EnvField.LIGHT);
          })
        Button('有人')
          .layoutWeight(1)
          .height(30)
          .padding(0)
          .fontSize(12)
          .backgroundColor(condition.field === EnvField.OCCUPIED ? GREEN : '#F1EEE6')
          .fontColor(condition.field === EnvField.OCCUPIED ? '#FFFFFF' : '#5A665E')
          .borderRadius(9)
          .onClick(() => {
            this.editorSetConditionField(index, EnvField.OCCUPIED);
          })
      }
      .width('100%')

      if (condition.field === EnvField.OCCUPIED) {
        Row({ space: 6 }) {
          Button('有人')
            .layoutWeight(1)
            .height(30)
            .padding(0)
            .fontSize(12)
            .backgroundColor(condition.value === 1 ? GREEN : '#F1EEE6')
            .fontColor(condition.value === 1 ? '#FFFFFF' : '#5A665E')
            .borderRadius(9)
            .onClick(() => {
              this.editorSetOccupiedValue(index, 1);
            })
          Button('无人')
            .layoutWeight(1)
            .height(30)
            .padding(0)
            .fontSize(12)
            .backgroundColor(condition.value === 0 ? GREEN : '#F1EEE6')
            .fontColor(condition.value === 0 ? '#FFFFFF' : '#5A665E')
            .borderRadius(9)
            .onClick(() => {
              this.editorSetOccupiedValue(index, 0);
            })
        }
        .width('100%')
      } else {
        Row({ space: 4 }) {
          ForEach(OPERATOR_CHOICES, (choice: OperatorChoice) => {
            Button(choice.label)
              .layoutWeight(1)
              .height(30)
              .padding(0)
              .fontSize(13)
              .backgroundColor(condition.operator === choice.value ? GREEN : '#F1EEE6')
              .fontColor(condition.operator === choice.value ? '#FFFFFF' : '#5A665E')
              .borderRadius(9)
              .onClick(() => {
                this.editorSetConditionOperator(index, choice.value);
              })
          }, (choice: OperatorChoice): string => choice.value)
        }
        .width('100%')

        Row({ space: 8 }) {
          Text('阈值')
            .fontSize(12)
            .fontColor(MUTED)
            .layoutWeight(1)
          Button('−')
            .width(30)
            .height(30)
            .padding(0)
            .fontSize(15)
            .backgroundColor('#EFEAE0')
            .fontColor('#5B4B2E')
            .borderRadius(9)
            .onClick(() => {
              this.editorNudgeCondition(index, -1);
            })
          Text(this.editorThresholdText(condition))
            .width(86)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(INK)
            .textAlign(TextAlign.Center)
          Button('+')
            .width(30)
            .height(30)
            .padding(0)
            .fontSize(15)
            .backgroundColor('#EFEAE0')
            .fontColor('#5B4B2E')
            .borderRadius(9)
            .onClick(() => {
              this.editorNudgeCondition(index, 1);
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(CARD)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private editorActionCard(action: RuleAction, index: number) {
    Column({ space: 8 }) {
      Row() {
        Text(`动作 ${index + 1}`)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor('#49544D')
          .layoutWeight(1)
        if (this.editorActions.length > 1) {
          Text('移除')
            .fontSize(11)
            .fontColor(RED)
            .padding({ left: 8, top: 2, bottom: 2 })
            .onClick(() => {
              this.editorRemoveAction(index);
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 5 }) {
        ForEach(this.devices, (device: DeviceState) => {
          Button(device.name)
            .layoutWeight(1)
            .height(30)
            .padding(0)
            .fontSize(11)
            .backgroundColor(action.deviceId === device.id ? GREEN : '#F1EEE6')
            .fontColor(action.deviceId === device.id ? '#FFFFFF' : '#5A665E')
            .borderRadius(9)
            .onClick(() => {
              this.editorSetActionDevice(index, device.id);
            })
        }, (device: DeviceState): string => device.id)
      }
      .width('100%')

      Row({ space: 6 }) {
        Button('开启')
          .layoutWeight(1)
          .height(30)
          .padding(0)
          .fontSize(12)
          .backgroundColor(action.command === ActionCommand.ON ? GREEN : '#F1EEE6')
          .fontColor(action.command === ActionCommand.ON ? '#FFFFFF' : '#5A665E')
          .borderRadius(9)
          .onClick(() => {
            this.editorSetActionCommand(index, ActionCommand.ON);
          })
        Button('关闭')
          .layoutWeight(1)
          .height(30)
          .padding(0)
          .fontSize(12)
          .backgroundColor(action.command === ActionCommand.OFF ? '#7E5A32' : '#F1EEE6')
          .fontColor(action.command === ActionCommand.OFF ? '#FFFFFF' : '#5A665E')
          .borderRadius(9)
          .onClick(() => {
            this.editorSetActionCommand(index, ActionCommand.OFF);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(CARD)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private navItem(index: number, number: string, label: string) {
    Column({ space: 2 }) {
      Text(number)
        .fontSize(9)
        .letterSpacing(1)
        .fontColor(this.activeTab === index ? GREEN : '#9DA49E')
      Text(label)
        .fontSize(12)
        .fontWeight(this.activeTab === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.activeTab === index ? GREEN : '#7A837C')
    }
    .layoutWeight(1)
    .height(52)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.activeTab === index ? GREEN_SOFT : '#00FFFFFF')
    .borderRadius(14)
    .margin({ left: 4, right: 4 })
    .onClick(() => {
      this.activeTab = index;
    })
  }

  @Builder
  private bottomNav() {
    Row() {
      this.navItem(0, '01', '总览');
      this.navItem(1, '02', '规则');
      this.navItem(2, '03', '日志');
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 8, bottom: 12 })
    .backgroundColor(CARD)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        if (this.loadNotice.length > 0) {
          this.noticeBar(this.loadNotice, false);
        }
        if (this.saveError.length > 0) {
          this.noticeBar(this.saveError, true);
        }
        if (!this.ready) {
          this.loadingView();
        } else if (this.activeTab === 0) {
          this.dashboardPage();
        } else if (this.activeTab === 1) {
          this.ruleCenterPage();
        } else {
          this.logsPage();
        }
        if (this.ready) {
          this.bottomNav();
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(BG)

      if (this.editorVisible) {
        this.editorOverlay();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(BG)
  }
}
