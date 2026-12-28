import { describe, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { common, UIAbility } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { AppRepository, SNAPSHOT_KEY } from '../../../main/ets/storage/AppRepository';
import { createDefaultSnapshot } from '../../../main/ets/model/Defaults';

const TEST_STORE: string = 'dorm_linkage_device_test';

async function testContext(): Promise<common.UIAbilityContext> {
  const delegator = abilityDelegatorRegistry.getAbilityDelegator();
  const ability: UIAbility = await delegator.getCurrentTopAbility();
  return ability.context;
}

export default function persistenceTest(): void {
  describe('PreferencesPersistence', () => {
    it('preferences_save_and_reload_after_repository_recreated', 0, async () => {
      const context: common.UIAbilityContext = await testContext();
      const first: AppRepository = new AppRepository(context, TEST_STORE);
      const snapshot = createDefaultSnapshot();
      snapshot.env.temperature = 30;
      snapshot.env.light = 150;
      snapshot.env.sceneId = 'summerNight';
      snapshot.devices[0].on = true;
      snapshot.rules[1].priority = 7;
      await first.save(snapshot);

      const second: AppRepository = new AppRepository(context, TEST_STORE);
      const loaded = await second.load();
      expect(loaded.restored).assertEqual(true);
      expect(loaded.warning).assertEqual('');
      expect(loaded.snapshot.env.temperature).assertEqual(30);
      expect(loaded.snapshot.env.light).assertEqual(150);
      expect(loaded.snapshot.env.sceneId).assertEqual('summerNight');
      expect(loaded.snapshot.devices[0].on).assertEqual(true);
      expect(loaded.snapshot.rules[1].priority).assertEqual(7);
    });

    it('preferences_corrupt_payload_falls_back_safely', 0, async () => {
      const context: common.UIAbilityContext = await testContext();
      const store = await preferences.getPreferences(context, { name: TEST_STORE });
      await store.put(SNAPSHOT_KEY, '{not-valid-json');
      await store.flush();
      const repo: AppRepository = new AppRepository(context, TEST_STORE);
      const loaded = await repo.load();
      expect(loaded.restored).assertEqual(false);
      expect(loaded.warning).assertContain('损坏');
      expect(loaded.snapshot.rules.length).assertEqual(6);
      expect(loaded.snapshot.logs.length).assertEqual(0);
    });
  });
}
