import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/creatures/bonds.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/adventure.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/progression.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/game_state.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/quests.dart';
import 'package:cyberpunk_space_rpg/cyberpunk_space_rpg/game/save_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SaveService.data = SaveData();
    Bonds.revision.value = 0;
    Adventure.revision.value = 0;
    Progression.revision.value = 0;
    Quests.revision.value = 0;
  });

  test('catalog is character-driven jobs with givers', () {
    expect(Quests.catalog, hasLength(7));
    expect(
      Quests.catalog.map((q) => q.id).toSet(),
      {
        'drone_nest',
        'moonflower_draft',
        'friendship_ring',
        'city_east_nest',
        'city_west_cache',
        'ruins_shrine_waymarker',
        'core_console_reading',
      },
    );
    expect(Quests.def('drone_nest')!.giver, 'asha');
    expect(Quests.def('friendship_ring')!.giver, 'asha');
    expect(Quests.def('friendship_ring')!.gearId, 'kinship_charm');
    expect(Quests.def('moonflower_draft')!.giver, 'dao');
    expect(Quests.def('city_east_nest')!.giver, 'mira');
    expect(Quests.def('city_west_cache')!.giver, 'echo7');
    expect(Quests.jobsForGiver('archivist'), hasLength(2));
    expect(Quests.jobsForGiver('asha'), hasLength(2));
  });

  test('accept → complete → turnIn is idempotent', () {
    expect(Quests.status('drone_nest'), QuestStatus.available);
    expect(Quests.accept('drone_nest'), isTrue);
    expect(Quests.accept('drone_nest'), isFalse);
    expect(Quests.status('drone_nest'), QuestStatus.accepted);

    expect(Quests.complete('drone_nest'), isTrue);
    expect(Quests.complete('drone_nest'), isFalse);
    expect(Quests.status('drone_nest'), QuestStatus.done);
    expect(Quests.objectiveHint, contains('Asha'));

    final before = Bonds.glimmer;
    expect(Quests.turnIn('drone_nest'), isTrue);
    expect(Quests.turnIn('drone_nest'), isFalse);
    expect(Quests.status('drone_nest'), QuestStatus.turnedIn);
    expect(Bonds.glimmer, before + 10);
    expect(Adventure.hasClue('quest_nest'), isTrue);
  });

  test('nest completes after two drone kills', () {
    Quests.accept('drone_nest');
    Quests.onNestDroneKilled('drone_nest');
    expect(Quests.status('drone_nest'), QuestStatus.accepted);
    Quests.onNestDroneKilled('drone_nest');
    expect(Quests.status('drone_nest'), QuestStatus.done);
  });

  test('nest kills before accept still count on accept', () {
    Quests.onNestDroneKilled('drone_nest');
    Quests.onNestDroneKilled('drone_nest');
    expect(Quests.status('drone_nest'), QuestStatus.available);
    expect(Quests.kills('drone_nest'), 2);
    expect(Quests.accept('drone_nest'), isTrue);
    expect(Quests.status('drone_nest'), QuestStatus.done);
  });

  test('nest pad destroy counts toward the same kill bucket', () {
    Quests.onNestPadDestroyed('drone_nest');
    expect(Quests.kills('drone_nest'), 1);
    Quests.accept('drone_nest');
    expect(Quests.status('drone_nest'), QuestStatus.accepted);
    Quests.onNestPadDestroyed('drone_nest');
    expect(Quests.status('drone_nest'), QuestStatus.done);
  });

  test('examine before accept completes on accept', () {
    Quests.onExamined('core_console');
    expect(Quests.status('core_console_reading'), QuestStatus.locked);
    SaveService.data.setFlag('ruins_gate_open');
    expect(Quests.accept('core_console_reading'), isTrue);
    expect(Quests.status('core_console_reading'), QuestStatus.done);
  });

  test('city east nest uses its own kill counter', () {
    Quests.accept('city_east_nest');
    Quests.onNestDroneKilled('city_east_nest');
    expect(Quests.status('city_east_nest'), QuestStatus.accepted);
    Quests.onNestDroneKilled('city_east_nest');
    expect(Quests.status('city_east_nest'), QuestStatus.done);
  });

  test('moonflower turn-in requires bloom item', () {
    Quests.accept('moonflower_draft');
    Quests.complete('moonflower_draft');
    expect(Quests.turnIn('moonflower_draft'), isFalse);
    Bonds.giveItem('moonflower_bloom');
    expect(Quests.turnIn('moonflower_draft'), isTrue);
    expect(Bonds.hasItem('moonflower_bloom'), isFalse);
    expect(Adventure.hasClue('quest_moonflower'), isTrue);
  });

  test('ending coda mentions jobs when two turned in', () {
    Quests.accept('city_east_nest');
    Quests.complete('city_east_nest');
    Quests.turnIn('city_east_nest');
    Quests.accept('drone_nest');
    Quests.complete('drone_nest');
    Quests.turnIn('drone_nest');
    expect(Adventure.endingCoda, contains('Lantern Town'));
  });

  test('cut jobs are gone from the catalog', () {
    for (final id in [
      'courier_pack',
      'city_se_patrol',
      'ruins_landing_rubbing',
      'ruins_lattice_sweep',
      'core_static',
    ]) {
      expect(Quests.def(id), isNull);
    }
  });

  test('dialogueChoicesFor offers accept then turn-in at the giver', () {
    final accept = Quests.dialogueChoicesFor('asha');
    expect(accept.map((c) => c.acceptQuest).toSet(), {
      'drone_nest',
      'friendship_ring',
    });
    expect(accept.every((c) => c.turnInQuest == null), isTrue);

    Quests.accept('drone_nest');
    Quests.accept('friendship_ring');
    expect(Quests.dialogueChoicesFor('asha'), isEmpty);

    Quests.complete('drone_nest');
    final turnIn = Quests.dialogueChoicesFor('asha');
    expect(turnIn, hasLength(1));
    expect(turnIn.single.turnInQuest, 'drone_nest');
    expect(turnIn.single.acceptQuest, isNull);
  });

  test('friendship ring auto-settles when all six creatures are friends', () {
    expect(Quests.status('friendship_ring'), QuestStatus.available);
    expect(Quests.onCreatureBefriended(celebrate: false), isFalse);

    Quests.accept('friendship_ring');
    expect(Quests.status('friendship_ring'), QuestStatus.accepted);
    expect(Quests.objectiveHint, contains('0/6'));

    Bonds.befriend('glowmoth');
    Quests.onCreatureBefriended(celebrate: false);
    expect(Quests.status('friendship_ring'), QuestStatus.accepted);
    expect(Quests.objectiveHint, contains('1/6'));

    for (final id in [
      'vinefox',
      'stoneturtle',
      'puffcap',
      'brookling',
      'hushdeer',
    ]) {
      Bonds.befriend(id);
    }
    final beforeGlimmer = Bonds.glimmer;
    final beforeXp = Progression.xp;
    final beforeLevel = Progression.level;
    expect(Quests.onCreatureBefriended(celebrate: false), isTrue);
    expect(Quests.status('friendship_ring'), QuestStatus.turnedIn);
    expect(Quests.onCreatureBefriended(celebrate: false), isFalse);
    expect(Bonds.glimmer, beforeGlimmer + 30);
    expect(Progression.inventory, contains('kinship_charm'));
    expect(Adventure.hasClue('friendship_ring'), isTrue);
    expect(
      Progression.xp > beforeXp || Progression.level > beforeLevel,
      isTrue,
    );
  });

  test('friendship ring rewards even if the job was never accepted', () {
    for (final id in [
      'glowmoth',
      'vinefox',
      'stoneturtle',
      'puffcap',
      'brookling',
      'hushdeer',
    ]) {
      Bonds.befriend(id);
    }
    expect(Quests.onCreatureBefriended(celebrate: false), isTrue);
    expect(Quests.status('friendship_ring'), QuestStatus.turnedIn);
    expect(Progression.inventory, contains('kinship_charm'));
  });

  test('side jobs do not replace the main HUD objective', () {
    GameState.resetMap1();
    GameState.onNpcTalk('gaia');
    expect(GameState.objective.value, contains('find Asha'));
    expect(Quests.accept('moonflower_draft'), isTrue);
    expect(GameState.objective.value, contains('find Asha'));
    expect(GameState.objective.value, isNot(contains('Moonflower')));
    expect(Quests.instructionFor(Quests.def('moonflower_draft')!),
        contains('south-west trail'));

    GameState.resetMap5();
    expect(GameState.objective.value, contains('Mira\'s stall'));
    expect(Quests.accept('city_east_nest'), isTrue);
    expect(GameState.objective.value, contains('Mira\'s stall'));
    expect(GameState.objective.value, isNot(contains('East Lot Nest')));
    expect(Quests.instructionFor(Quests.def('city_east_nest')!),
        contains('east lot'));

    SaveService.data.setFlag('portalUnlocked:world');
    SaveService.data.fragments = 2;
    GameState.resetMap1();
    expect(Quests.accept('drone_nest'), isTrue);
    expect(GameState.objective.value, startsWith('Mission: take the south-east meadow road'));
    expect(GameState.objective.value, isNot(contains('Quiet the Nest')));
  });
}
