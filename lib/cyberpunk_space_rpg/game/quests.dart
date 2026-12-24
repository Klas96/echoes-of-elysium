import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../creatures/bonds.dart';
import '../creatures/creature_species.dart';
import '../creatures/interaction.dart';
import 'adventure.dart';
import 'game_state.dart';
import 'progression.dart';
import 'save_service.dart';

enum QuestStatus { locked, available, accepted, done, turnedIn }

@immutable
class QuestDef {
  final String id;
  final String title;
  final String blurb;
  /// Where to do the fieldwork (woods / city).
  final String hint;
  /// Region badge for board/journal (`woods`, `city`, …).
  final String region;
  final int glimmer;
  final String? gearId;
  final String clueId;
  /// Who hands the job out and takes the turn-in (`mira`, `asha`, …).
  final String giver;
  /// Display name for board / objective copy.
  final String giverLabel;
  /// If set, turn-in requires this Bonds item (consumed).
  final String? requiresItem;
  /// How many nest-tagged drone kills complete this job (0 = examine-only).
  final int nestKills;

  /// Drone kills anywhere in [region] that complete this job (0 = none).
  final int regionKills;

  /// Examining this hotspot id (Tiled `examine` object) completes the job.
  final String? examineId;

  /// Board shows the job as LOCKED until any of these story flags is set.
  final List<String> unlockFlags;

  /// Shown while locked.
  final String lockedHint;

  const QuestDef({
    required this.id,
    required this.title,
    required this.blurb,
    required this.hint,
    required this.region,
    required this.glimmer,
    required this.clueId,
    required this.giver,
    required this.giverLabel,
    this.gearId,
    this.requiresItem,
    this.nestKills = 0,
    this.regionKills = 0,
    this.examineId,
    this.unlockFlags = const [],
    this.lockedHint = '',
  });

  int get killTarget => nestKills > 0 ? nestKills : regionKills;

  /// Board badge while accepted, e.g. `IN CITY`.
  String get acceptedBoardLabel => 'IN ${region.toUpperCase()}';

  /// Journal line while accepted, e.g. `in city`.
  String get acceptedJournalLabel => 'in $region';

  /// Board / HUD when fieldwork is finished.
  String get returnToLabel => 'Return to $giverLabel';
}

/// Character-driven jobs — fewer posts, each owned by an NPC (#32).
class Quests {
  Quests._();

  static final revision = ValueNotifier<int>(0);

  static const catalog = <QuestDef>[
    // --- Woods ---
    QuestDef(
      id: 'drone_nest',
      title: 'Quiet the Nest',
      blurb:
          'Asha wants the west-loop nest quiet. Clear the pads and read their field slate.',
      hint: 'Woods · long spur south off the west-loop bend (past Asha\'s west trail).',
      region: 'woods',
      glimmer: 10,
      gearId: 'scrap_plating',
      clueId: 'quest_nest',
      giver: 'asha',
      giverLabel: 'Asha',
      nestKills: 2,
    ),
    QuestDef(
      id: 'moonflower_draft',
      title: 'Moonflower for the Sick',
      blurb:
          'Dao needs a moonflower bloom from the SCENT trail for the sick — and for honest lamps.',
      hint: 'Woods · south-west trail, just west of Asha\'s camp.',
      region: 'woods',
      glimmer: 15,
      gearId: 'lantern_charm',
      clueId: 'quest_moonflower',
      giver: 'dao',
      giverLabel: 'Dao',
      requiresItem: 'moonflower_bloom',
    ),
    QuestDef(
      id: 'friendship_ring',
      title: 'Circle of Friends',
      blurb:
          'Asha says the standing stones at the woods crossroads light for every creature Kaela befriends. Wake all six — the monolith remembers.',
      hint: 'Woods · crossroads ~27,20 · befriend all six woods creatures.',
      region: 'woods',
      glimmer: 30,
      gearId: 'kinship_charm',
      clueId: 'friendship_ring',
      giver: 'asha',
      giverLabel: 'Asha',
    ),
    // --- City ---
    QuestDef(
      id: 'city_east_nest',
      title: 'East Lot Nest',
      blurb:
          'Mira wants the east lot quiet before UEC reinforces the Lantern Gate road.',
      hint: 'City · east lot, south of the Lantern Gate.',
      region: 'city',
      glimmer: 18,
      gearId: 'pulse_optic',
      clueId: 'quest_city_east',
      giver: 'mira',
      giverLabel: 'Mira',
      nestKills: 2,
    ),
    QuestDef(
      id: 'city_west_cache',
      title: 'West Alley Cache',
      blurb:
          'Echo-7 marked a trader cache in the west lane. Recover it before scavengers do.',
      hint: 'City · west lane between Market Row and Echo district.',
      region: 'city',
      glimmer: 22,
      gearId: 'swarm_thrusters',
      clueId: 'quest_city_west',
      giver: 'echo7',
      giverLabel: 'Echo-7',
    ),
    // --- Ruins ---
    QuestDef(
      id: 'ruins_shrine_waymarker',
      title: 'Shrine Waymarker',
      blurb:
          'The Archivist wants a reading from the SW waymarker — an anomaly past the clearing.',
      hint: 'Ruins · SW waymarker past the clearing.',
      region: 'ruins',
      glimmer: 20,
      clueId: 'quest_ruins_shrine',
      giver: 'archivist',
      giverLabel: 'Archivist',
      examineId: 'ruins_dead_end',
      unlockFlags: ['sentinelDefeated', 'visited:ruins'],
      lockedHint: 'Opens once the road to the Ruins is clear.',
    ),
    // --- Core ---
    QuestDef(
      id: 'core_console_reading',
      title: 'Console Reading',
      blurb:
          'The Archivist wants the wipe queue in writing. Read the Core console and bring word back.',
      hint: 'Core · the console by the dais.',
      region: 'core',
      glimmer: 30,
      clueId: 'quest_core_console',
      giver: 'archivist',
      giverLabel: 'Archivist',
      examineId: 'core_console',
      unlockFlags: ['ruins_gate_open', 'visited:core'],
      lockedHint: 'Opens once the sealed gate in the Ruins is open.',
    ),
  ];

  static SaveData get _d => SaveService.data;

  static void _bump({bool now = false}) {
    revision.value++;
    Adventure.revision.value++;
    Bonds.revision.value++;
    GameState.refreshObjective();
    if (now) {
      SaveService.saveNow();
    } else {
      SaveService.requestAutosave();
    }
  }

  static String _accepted(String id) => 'quest:$id:accepted';
  static String _done(String id) => 'quest:$id:done';
  static String _turnedIn(String id) => 'quest:$id:turned_in';
  static String _killFlag(String id, int n) => 'quest:$id:kill$n';

  static QuestDef? def(String id) {
    for (final q in catalog) {
      if (q.id == id) return q;
    }
    return null;
  }

  static List<QuestDef> jobsForGiver(String giver) => [
        for (final q in catalog)
          if (q.giver == giver) q,
      ];

  /// ACCEPT / TURN IN choices for an NPC talk (or Dao panel).
  static List<DialogueChoice> dialogueChoicesFor(String giver) {
    final out = <DialogueChoice>[];
    for (final q in jobsForGiver(giver)) {
      final s = status(q.id);
      if (s == QuestStatus.available) {
        final acceptReplies = q.id == 'friendship_ring'
            ? <String>[
                'Good. The standing stones at the crossroads light for every woods friend you make.',
                'Wake all six — the monolith remembers. The circle will settle with you when it sings.',
              ]
            : <String>[
                'Good. ${q.hint}',
                'When it\'s done, come find me again.',
              ];
        out.add(DialogueChoice(
          label: 'ACCEPT · ${q.title.toUpperCase()}',
          acceptQuest: q.id,
          replyLines: acceptReplies,
        ));
      } else if (s == QuestStatus.done) {
        final blocked =
            q.requiresItem != null && !Bonds.hasItem(q.requiresItem!);
        if (blocked) {
          out.add(DialogueChoice(
            label: 'ABOUT · ${q.title.toUpperCase()}',
            replyLines: const [
              'Bring the moonflower bloom and I\'ll settle up.',
            ],
          ));
        } else {
          final turnInReplies = q.id == 'friendship_ring'
              ? <String>[
                  'You woke the ring. Take the kinship charm — ${q.glimmer} glimmer rides with it.',
                  'The woods are listening. Keep that bead close.',
                ]
              : <String>[
                  'That\'s what I needed. ${q.glimmer} glimmer — thank you.',
                ];
          out.add(DialogueChoice(
            label: 'TURN IN · ${q.title.toUpperCase()}',
            turnInQuest: q.id,
            replyLines: turnInReplies,
          ));
        }
      }
    }
    return out;
  }

  static QuestStatus status(String id) {
    if (_d.flag(_turnedIn(id))) return QuestStatus.turnedIn;
    if (_d.flag(_done(id))) return QuestStatus.done;
    if (_d.flag(_accepted(id))) return QuestStatus.accepted;
    final q = def(id);
    if (q != null && q.unlockFlags.isNotEmpty && !q.unlockFlags.any(_d.flag)) {
      return QuestStatus.locked;
    }
    return QuestStatus.available;
  }

  /// Kill progress for drone jobs (0 for others).
  static int kills(String id) {
    final q = def(id);
    if (q == null) return 0;
    var n = 0;
    for (var i = 1; i <= q.killTarget; i++) {
      if (_d.flag(_killFlag(id, i))) n++;
    }
    return n;
  }

  static bool get anyActive =>
      catalog.any((q) => status(q.id) == QuestStatus.accepted || status(q.id) == QuestStatus.done);

  static int get turnedInCount =>
      catalog.where((q) => status(q.id) == QuestStatus.turnedIn).length;

  static List<QuestDef> get activeJobs => [
        for (final q in catalog)
          if (status(q.id) == QuestStatus.accepted || status(q.id) == QuestStatus.done) q,
      ];

  /// First active job line (tests / board). HUD jobs use [instructionFor] per job.
  static String? get objectiveHint {
    for (final q in catalog) {
      final s = status(q.id);
      if (s == QuestStatus.accepted) {
        if (q.id == 'friendship_ring') {
          return 'Job: ${q.title} (${Bonds.befriendedCount}/${Bonds.total}) — ${q.hint}';
        }
        final t = q.killTarget;
        final progress = t > 0 ? ' (${kills(q.id)}/$t)' : '';
        return 'Job: ${q.title}$progress — ${q.hint}';
      }
      if (s == QuestStatus.done) {
        return 'Job ready: ${q.returnToLabel} — "${q.title}"';
      }
    }
    return null;
  }

  /// Side-job instruction for the HUD JOBS panel (never the main objective).
  static String instructionFor(QuestDef q) {
    final s = status(q.id);
    if (s == QuestStatus.done) {
      if (q.requiresItem != null && !Bonds.hasItem(q.requiresItem!)) {
        return 'Bring the moonflower bloom to ${q.giverLabel}.';
      }
      return q.returnToLabel;
    }
    if (q.id == 'friendship_ring') {
      return '${q.hint}  ${Bonds.befriendedCount}/${Bonds.total}';
    }
    if (q.killTarget > 0) {
      return '${q.hint}  ${kills(q.id)}/${q.killTarget}';
    }
    return q.hint;
  }

  static bool accept(String id) {
    if (status(id) != QuestStatus.available) return false;
    _d.setFlag(_accepted(id));
    // Fieldwork done early (e.g. nest cleared before talking to Asha)
    // should land straight on turn-in.
    _completeIfFieldworkMet(id);
    _bump();
    return true;
  }

  static String _examinedFlag(String examineId) => 'quest:$examineId:examined';

  /// After accept, mark done when prior kills / examines already satisfy the job.
  static void _completeIfFieldworkMet(String id) {
    final q = def(id);
    if (q == null) return;
    if (!_d.flag(_accepted(id))) return;
    if (_d.flag(_done(id)) || _d.flag(_turnedIn(id))) return;
    if (q.id == 'friendship_ring' && Bonds.befriendedCount >= creatureOrder.length) {
      complete(id);
      return;
    }
    if (q.killTarget > 0 && kills(id) >= q.killTarget) {
      complete(id);
      return;
    }
    final ex = q.examineId;
    if (ex != null && _d.flag(_examinedFlag(ex))) complete(id);
  }

  /// Woods friendship ring: when all six creatures are befriended, settle the
  /// Circle of Friends job (auto-accept + turn-in) so the reward is immediate.
  ///
  /// Returns true the first time rewards are granted.
  static bool onCreatureBefriended({bool celebrate = true}) {
    const id = 'friendship_ring';
    if (Bonds.befriendedCount < creatureOrder.length) {
      if (status(id) == QuestStatus.accepted) _bump();
      return false;
    }
    if (status(id) == QuestStatus.turnedIn) return false;

    if (!_d.flag(_accepted(id))) _d.setFlag(_accepted(id));
    if (!_d.flag(_done(id))) _d.setFlag(_done(id));
    final rewarded = turnIn(id);
    if (rewarded) {
      Progression.grantXp(40, reason: 'The woods remember every friend.', float: celebrate);
      if (celebrate) {
        final gear = Progression.catalog['kinship_charm']?.name ?? 'Kinship Charm';
        GameToast.show(
          'FRIENDSHIP RING COMPLETE',
          body: '$gear · +${def(id)!.glimmer} glimmer · Crossroads circle lit',
          color: const Color(0xFFE8D0FF),
          seconds: 4.8,
        );
      }
    }
    return rewarded;
  }

  static bool complete(String id) {
    if (!_d.flag(_accepted(id))) return false;
    if (_d.flag(_done(id)) || _d.flag(_turnedIn(id))) return false;
    _d.setFlag(_done(id));
    _bump();
    return true;
  }

  static bool turnIn(String id) {
    final q = def(id);
    if (q == null) return false;
    if (status(id) != QuestStatus.done) return false;
    if (q.requiresItem != null) {
      if (!Bonds.hasItem(q.requiresItem!)) return false;
      Bonds.useItem(q.requiresItem!);
    }
    _d.setFlag(_turnedIn(id));
    Adventure.discover(q.clueId);
    if (q.glimmer > 0) Bonds.addGlimmer(q.glimmer);
    if (q.gearId != null) Progression.grantGear(q.gearId!);
    _bump(now: true);
    return true;
  }

  /// Nest-tagged drones call this with their quest id.
  static void onNestDroneKilled(String questId) {
    final q = def(questId);
    if (q == null || q.nestKills <= 0) return;
    _countKill(q);
  }

  /// Destroying a nest spawn pad also quietens the nest (same kill bucket).
  /// Avoids softlock if pads go down before the job is accepted.
  static void onNestPadDestroyed(String questId) {
    onNestDroneKilled(questId);
  }

  /// Every drone kill: advances "clear N drones in <region>" jobs.
  static void onDroneKilled(String regionId) {
    for (final q in catalog) {
      if (q.regionKills > 0 && q.region == regionId) _countKill(q);
    }
  }

  /// An examine hotspot was used: remember it, and complete once accepted.
  static void onExamined(String examineId) {
    _d.setFlag(_examinedFlag(examineId));
    for (final q in catalog) {
      if (q.examineId == examineId && _d.flag(_accepted(q.id))) {
        complete(q.id);
      }
    }
  }

  static void _countKill(QuestDef q) {
    final questId = q.id;
    if (_d.flag(_done(questId)) || _d.flag(_turnedIn(questId))) return;
    // Record kills even before accept — clearing the nest early still counts.
    for (var i = 1; i <= q.killTarget; i++) {
      if (!_d.flag(_killFlag(questId, i))) {
        _d.setFlag(_killFlag(questId, i));
        if (i >= q.killTarget && _d.flag(_accepted(questId))) {
          complete(questId);
        } else {
          _bump();
        }
        return;
      }
    }
  }
}
