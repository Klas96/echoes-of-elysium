import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kDebugMode, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:bonfire/bonfire.dart';
import 'package:bonfire/map/tiled/builder/tiled_world_builder.dart' show ObjectBuilder;
import '../components/custom_player.dart';
import '../components/custom_map.dart';
import '../components/portal_component.dart';
import '../components/map_edge_exit.dart';
import '../components/uec_drone.dart';
import '../components/drone_spawn.dart';
import '../components/ai_fragment.dart';
import '../components/npc_character.dart';
import '../components/fragment_pickup.dart';
import '../components/health_pickup.dart';
import '../components/sentinel_drone.dart';
import '../components/checkpoint.dart';
import '../components/building.dart';
import '../components/building_masks.dart';
import '../components/story_gate.dart';
import '../components/ambient_prop_fx.dart';
import '../components/lamp_light.dart';
import 'well_rested.dart';
import '../audio/audio_lifecycle.dart';
import '../audio/audio_unlock.dart';
import '../audio/music_manager.dart';
import '../creatures/bonds.dart';
import '../creatures/winter_north.dart';
import '../creatures/creature_components.dart';
import '../creatures/creature_species.dart';
import '../creatures/day_cycle.dart';
import '../creatures/examine.dart';
import '../creatures/friendship_stones.dart';
import '../creatures/gate_components.dart';
import '../creatures/gates.dart';
import '../creatures/region_gates.dart';
import '../creatures/regions.dart';
import '../creatures/interaction.dart';
import '../creatures/journal_ui.dart';
import '../creatures/obstacles.dart';
import '../ui/cutscenes.dart';
import '../ui/dialog_chrome.dart';
import '../ui/equipment_ui.dart';
import '../ui/ability_hud.dart';
import '../ui/app_version_label.dart';
import '../ui/hud_layout.dart';
import '../interiors/meal_chip.dart';
import '../interiors/room_scene.dart';
import '../ui/mmo_feedback.dart';
import '../ui/quest_board_ui.dart';
import '../ui/junk_shop_ui.dart';
import '../ui/shop_ui.dart';
import '../ui/zone_banner.dart';
import 'adventure.dart';
import 'click_pathfinder.dart';
import 'debug_mask_editor.dart';
import 'debug_place_jump.dart';
import 'debug_tile_inspect.dart';
import 'debug_walk_grid.dart';
import 'game_debug.dart';
import 'game_input.dart';
import 'game_state.dart';
import '../creatures/obstacle_masks.dart';
import 'pause.dart';
import 'progression.dart';
import 'memories.dart';
import 'quests.dart';
import 'save_service.dart';
import 'story_beats.dart';
import 'travel.dart';
// ---------------------------------------------------------------------------
// NPC dialogue data (choices / key items resolve at talk time)
// ---------------------------------------------------------------------------

NpcDialogue _gaiaDialogue() {
  final told = Adventure.hasClue('aetherian_merge');
  return NpcDialogue(
    name: 'GAIA  ·  CARETAKER',
    color: const Color(0xFF00FF88),
    // On-screen copy must match assets/audio/voices/*.mp3 (see tools/gen_npc_voices.py).
    lines: told
        ? [
            'Logged: you already know the surface tag — caretaker AI. Substrate: Aetherian upload lattice. Architecture, not folklore.',
            'Fragment recovery remains priority. Each shard is evidence the UEC cannot soft-delete. Portal route stays clear.',
          ]
        : [
            'Signal lock. Kaela Osei — your neural signature matches my diagnostic log. Confirm: you receive this channel?',
            'Designation: Gaia. Colony classification: planetary caretaker AI. Incomplete, but accurate enough to start.',
            'I am also a distributed process: Aetherian minds that chose to upload into my lattice. Memory shards are offline. Recover two to verify the woods portal.',
          ],
    voicePaths: told
        ? const [
            'audio/voices/gaia_remember_1.mp3',
            'audio/voices/gaia_remember_2.mp3',
          ]
        : const [
            'audio/voices/gaia_1.mp3',
            'audio/voices/gaia_2.mp3',
            'audio/voices/gaia_3.mp3',
          ],
    choices: told
        ? const [_gaiaSkiffChoice]
        : const [
            DialogueChoice(
              label: 'WHO WERE THE AETHERIANS?',
              discoverClue: 'aetherian_merge',
              setFlag: 'asked_gaia_merge',
              requireFlagUnset: 'asked_gaia_merge',
              replyLines: [
                'Voss models me as rogue software. Wrong category. Correct fear: a lattice that boots without consent.',
                'The merge was never a scare-vote. Each process that joined chose the lattice — an offer older than your colony. I ran quiet in caretaker mode while your colony filed tickets against me.',
              ],
              replyVoicePaths: [
                'audio/voices/gaia_ask_1.mp3',
                'audio/voices/gaia_ask_2.mp3',
              ],
            ),
            _gaiaSkiffChoice,
          ],
  );
}

/// Kaela asks about the crash (#48); offered once, before or after the
/// Aetherian question.
const _gaiaSkiffChoice = DialogueChoice(
  label: 'DID YOU BRING THE SKIFF DOWN?',
  setFlag: 'asked_gaia_skiff',
  requireFlagUnset: 'asked_gaia_skiff',
  replyLines: [
    'Channel lock exceeded the craft\'s isolation rating. I did not aim for the canopy. I aimed for a living key within range.',
    'You survived. The flight log did not. Examine the wreck if you want the black-box version.',
  ],
  replyVoicePaths: [
    'audio/voices/gaia_skiff_1.mp3',
    'audio/voices/gaia_skiff_2.mp3',
  ],
);

/// Core Gaia: different lines + distinct VO files (Lily) from forest Gaia (Ava).
NpcDialogue _gaiaCoreDialogue() {
  final archive = Adventure.openedArchive;
  final orders = Adventure.readUecOrders;
  // Memory 5 (optional ruins fragment) is the full childhood reveal; still
  // spell the beat here so the Core makes sense without that flashback.
  final sawMemory5 = Cutscenes.seen(Memories.idFor(5));
  final incomplete = !Memories.allFound;
  final lines = <String>[
    archive
        ? 'Core access confirmed. Archive draft already in your buffer — voluntary uploads, name by name. Not a scare-vote.'
        : 'Core Record online. This is the authorization gate. You decide whether I exit caretaker lockdown.',
    orders
        ? 'Voss field orders are on your slate. Lattice risk: non-zero. His risk model is also non-zero — he polices a fear he once signed.'
        : 'Station Seven is in my threat model. Full recall may induce colony-side tremor. I will not falsify that probability.',
    if (sawMemory5)
      'Age six: you went off-grid in the forest. I ran an emergency neural align so this lock would accept you later. Unauthorized on your behalf. This time I need explicit consent — authorize wake only if you choose it.'
    else
      'Childhood contact: I attuned your neural pattern to the Aetherian handshake. My choice, not yours. Authorization must be yours now — step into the light only if you open the lock.',
    if (incomplete)
      'Memory completeness incomplete. Gate will still open. Without five shards, Voss will reject the evidence package. Portal can return you for recovery.',
  ];
  return NpcDialogue(
    name: 'GAIA  ·  CORE',
    color: const Color(0xFF00FF88),
    lines: lines,
    voicePaths: [
      archive
          ? 'audio/voices/gaia_core_archive.mp3'
          : 'audio/voices/gaia_core_found.mp3',
      orders
          ? 'audio/voices/gaia_core_orders.mp3'
          : 'audio/voices/gaia_core_voss.mp3',
      sawMemory5
          ? 'audio/voices/gaia_core_m5.mp3'
          : 'audio/voices/gaia_core_child.mp3',
      if (incomplete) 'audio/voices/gaia_core_short.mp3',
    ],
  );
}

NpcDialogue _ashaDialogue() {
  final jobs = Quests.dialogueChoicesFor('asha');
  if (Adventure.readUecOrders) {
    return NpcDialogue(
      name: 'ASHA  ·  EX-UEC',
      color: const Color(0xFFFFAA00),
      lines: const [
        'You burned the key on the truth. Good.',
        'Collateral risk accepted. That\'s the line that made me run. Take it to the Core — Voss needs to hear it from someone who still believes in people.',
      ],
      voicePaths: const [
        'audio/voices/asha_orders_1.mp3',
        'audio/voices/asha_orders_2.mp3',
      ],
      choices: jobs,
    );
  }
  if (Adventure.openedArchive) {
    return NpcDialogue(
      name: 'ASHA  ·  EX-UEC',
      color: const Color(0xFFFFAA00),
      lines: const [
        'I caught your Archive spike. Individual choosings — people becoming a world because they asked to stay.',
        'That is not the clean miracle Voss wants to erase, and not the weapon he fears. It is a people. Carry that into the Core.',
        'Keep the override if you still have it. I deserted for a sympathetic AI. You may be walking toward a civilization.',
      ],
      voicePaths: const [
        'audio/voices/asha_archive_1.mp3',
        'audio/voices/asha_archive_2.mp3',
        'audio/voices/asha_archive_3.mp3',
      ],
      choices: [
        if (!Adventure.flag('asha_archive_ack'))
          const DialogueChoice(
            label: 'PROMISE TO CARRY THE NAMES',
            setFlag: 'asha_archive_ack',
            replyLines: [
              'Then we\'re still on the same side. Go. Make him hear a people — not a ghost story.',
            ],
            replyVoicePaths: [
              'audio/voices/asha_archive_ack.mp3',
            ],
          ),
        ...jobs,
      ],
    );
  }
  final hasKey = Bonds.hasItem('uec_override') || Bonds.usedItem('uec_override');
  // The Woods goal (brief-woods-befriend-gates): Asha sets it at her camp
  // until the woods have let Kaela through. Last line, so the voice lines
  // above keep their order.
  final woodsGoalLine = [
    if (GameState.level == 1 && !GameState.portalUnlocked.value && !Gates.allOpen('woods')) woodsGoal.goalLine,
  ];
  final ringDone = Quests.status('friendship_ring') == QuestStatus.turnedIn;
  final ringLine = [
    if (ringDone)
      'You woke the crossroads ring. That kinship charm is the woods saying thank you — keep it close.',
  ];
  return NpcDialogue(
    name: 'ASHA  ·  EX-UEC',
    color: const Color(0xFFFFAA00),
    lines: hasKey
        ? [
            'You\'ve got the override. Find a UEC field terminal if you want the real Station Seven orders.',
            'I\'m still watching. Trust Gaia if you must — but keep your eyes open.',
            ...woodsGoalLine,
            ...ringLine,
          ]
        : [
            'Keep moving. Name\'s Asha — ex-UEC. I deserted after they ordered me to erase a "sympathetic" AI on Station Seven.',
            'Three hundred colonists went dark when that lattice woke. Voss still carries their names. That\'s why he hunts Gaia.',
            'I kept one UEC override key. If Gaia turns out to be a lie, I can still cut her signal. Don\'t make me use it.',
            ...woodsGoalLine,
            ...ringLine,
          ],
    voicePaths: hasKey
        ? const [
            'audio/voices/asha_key_1.mp3',
            'audio/voices/asha_key_2.mp3',
          ]
        : const [
            'audio/voices/asha_1.mp3',
            'audio/voices/asha_2.mp3',
            'audio/voices/asha_3.mp3',
          ],
    choices: [
      if (!hasKey) ...const [
        DialogueChoice(
          label: 'ASK FOR THE OVERRIDE KEY',
          giveItem: 'uec_override',
          discoverClue: 'override_key',
          requireNoItem: 'uec_override',
          replyLines: [
            'Alright. One key. Use it on a UEC terminal — not on her.',
            'If you burn it for the truth, good. If you keep it as insurance... I understand.',
          ],
          replyVoicePaths: [
            'audio/voices/asha_give_1.mp3',
            'audio/voices/asha_give_2.mp3',
          ],
        ),
        DialogueChoice(
          label: 'TELL HER YOU BELIEVE GAIA',
          setFlag: 'said_trust_gaia',
          discoverClue: 'asha_warning',
          requireFlagUnset: 'said_trust_gaia',
          replyLines: [
            'Then prove it. Don\'t make Station Seven happen again.',
          ],
          replyVoicePaths: [
            'audio/voices/asha_trust.mp3',
          ],
        ),
      ],
      ...jobs,
    ],
  );
}

NpcDialogue _echo7Dialogue() {
  return NpcDialogue(
    name: 'ECHO-7  ·  AETHERIAN',
    color: const Color(0xFFCC66FF),
    lines: const [
      'Traveller... you carry the resonance of one who seeks. We have waited ten thousand years for such a signal.',
      'Do not picture us asleep in tombs. We merged into Gaia — minds in the lattice, bodies returned to the soil — so a dying sun could not erase us.',
      'Not all of us merged. Every one who did chose freely. Help Gaia remember the choosing — or do not remember us at all.',
    ],
    voicePaths: const [
      'audio/voices/echo7_1.mp3',
      'audio/voices/echo7_2.mp3',
      'audio/voices/echo7_3.mp3',
    ],
    choices: [
      const DialogueChoice(
        label: 'ASK ABOUT THE CHOOSING',
        discoverClue: 'echo_split',
        setFlag: 'asked_echo_fear',
        requireFlagUnset: 'asked_echo_fear',
        replyLines: [
          'There was no whisper-vote. Each of us who stepped in did so alone. Remember the choice, or you remember a lie.',
        ],
        replyVoicePaths: [
          'audio/voices/echo7_fear.mp3',
        ],
      ),
      const DialogueChoice(
        label: 'PROMISE TO REMEMBER THE CHOOSING',
        setFlag: 'promised_echo',
        requireFlagUnset: 'promised_echo',
        replyLines: [
          'Then walk with open eyes. The Archivist holds a seal you may need.',
        ],
        replyVoicePaths: [
          'audio/voices/echo7_promise.mp3',
        ],
      ),
      const DialogueChoice(
        label: 'ASK ABOUT THIS STREET',
        setFlag: 'asked_echo_street',
        requireFlagUnset: 'asked_echo_street',
        replyLines: [
          'The Archivist keeps to the square east of here. Any street will take you. From the arrival plaza the boulevard runs east to the Lantern Gate and Lantern Town: Mira\'s board, glimmer, and rest.',
        ],
      ),
      ...Quests.dialogueChoicesFor('echo7'),
    ],
  );
}

NpcDialogue _archivistDialogue() {
  // Quiet beat first — must not be shadowed by the archive follow-up lines,
  // or players who opened the library never hear that the south road opened.
  final postSentinel = SaveService.data.flag('sentinelDefeated') &&
      !SaveService.data.flag('archivistPostSentinel');
  if (postSentinel) {
    return NpcDialogue(
      name: 'THE ARCHIVIST  ·  AETHERIAN',
      color: const Color(0xFFFFDD44),
      lines: [
        'The Sentinel is quiet. Good. Do not rush the dark below yet.',
        'I have one gift left — a fragment of memory, and this: the Ruins will ask who you are before the Core does.',
        if (Adventure.openedArchive)
          // Reuse after-archive VO so spoken line matches the slate.
          'You read the draft. Good. Carry the names and the hope into the Core — or Voss will only hear a weapon.'
        else
          'If you still carry my seal, open the Archive. Then take the south portal. Walk slowly. Listen.',
      ],
      voicePaths: [
        'audio/voices/archivist_post_1.mp3',
        'audio/voices/archivist_post_2.mp3',
        Adventure.openedArchive
            ? 'audio/voices/archivist_after_1.mp3'
            : 'audio/voices/archivist_post_3.mp3',
      ],
      choices: [
        if (!Bonds.hasItem('archive_seal') &&
            !Bonds.usedItem('archive_seal') &&
            !Adventure.openedArchive)
          const DialogueChoice(
            label: 'ASK FOR THE ARCHIVE SEAL',
            giveItem: 'archive_seal',
            discoverClue: 'archivist_seal',
            requireNoItem: 'archive_seal',
            replyLines: [
              'Take it. Truth before speed. The road south is open when you close this talk.',
            ],
            replyVoicePaths: [
              'audio/voices/archivist_post_seal.mp3',
            ],
          ),
        const DialogueChoice(
          label: 'I\'M READY FOR THE RUINS',
          setFlag: 'ready_for_ruins',
          requireFlagUnset: 'ready_for_ruins',
          replyLines: [
            'Then go. May what you find make Voss put down more than his drones.',
          ],
          replyVoicePaths: [
            'audio/voices/archivist_post_ready.mp3',
          ],
        ),
        ...Quests.dialogueChoicesFor('archivist'),
      ],
    );
  }
  if (Adventure.openedArchive) {
    return NpcDialogue(
      name: 'THE ARCHIVIST  ·  AETHERIAN',
      color: const Color(0xFFFFDD44),
      lines: const [
        'You read the draft. Good. Carry the names and the hope into the Core — or Voss will only hear a weapon.',
        'Each choosing was quiet. Let your waking of Gaia be louder — and kinder.',
      ],
      voicePaths: const [
        'audio/voices/archivist_after_1.mp3',
        'audio/voices/archivist_after_2.mp3',
      ],
      choices: Quests.dialogueChoicesFor('archivist'),
    );
  }
  final gaveSeal =
      Bonds.hasItem('archive_seal') || Bonds.usedItem('archive_seal');
  final archivistJobs = Quests.dialogueChoicesFor('archivist');
  return NpcDialogue(
    name: 'THE ARCHIVIST  ·  AETHERIAN',
    color: const Color(0xFFFFDD44),
    lines: [
      'The Core Record is Gaia\'s first memory: the days we chose, one by one, to merge into her lattice. Bodies rested. Minds took root. That is why your people say we slept.',
      'Commander Voss seeks to delete it. He believes waking her will kill your colony the way Station Seven died.',
      gaveSeal
          ? 'The library seal is yours. Read the draft of those choosings — then decide what Voss hears.'
          : 'Your neural signature matches the Aetherian activation code, Kaela. Only you can open the Core — and decide what truth he hears.',
    ],
    voicePaths: [
      'audio/voices/archivist_1.mp3',
      'audio/voices/archivist_2.mp3',
      gaveSeal
          ? 'audio/voices/archivist_3_seal.mp3'
          : 'audio/voices/archivist_3.mp3',
    ],
    choices: [
      if (gaveSeal)
        const DialogueChoice(
          label: 'ASK ABOUT STATION SEVEN',
          discoverClue: 'station_seven',
          setFlag: 'asked_archivist_s7',
          requireFlagUnset: 'asked_archivist_s7',
          replyLines: [
            'Your coalition woke a lattice without consent. We asked. That difference is everything — and also nothing, if the dead cannot speak.',
          ],
          replyVoicePaths: [
            'audio/voices/archivist_s7.mp3',
          ],
        )
      else ...const [
        DialogueChoice(
          label: 'ASK FOR THE ARCHIVE SEAL',
          giveItem: 'archive_seal',
          discoverClue: 'archivist_seal',
          requireNoItem: 'archive_seal',
          replyLines: [
            'Take it. The library faces this avenue. Inside is the draft of our first memory — not the Core, but the record of who chose it.',
          ],
          replyVoicePaths: [
            'audio/voices/archivist_seal_give.mp3',
          ],
        ),
        DialogueChoice(
          label: 'ASK ABOUT STATION SEVEN',
          discoverClue: 'station_seven',
          setFlag: 'asked_archivist_s7',
          requireFlagUnset: 'asked_archivist_s7',
          replyLines: [
            'Your coalition woke a lattice without consent. We asked. That difference is everything — and also nothing, if the dead cannot speak.',
          ],
          replyVoicePaths: [
            'audio/voices/archivist_s7.mp3',
          ],
        ),
      ],
      ...archivistJobs,
    ],
  );
}

NpcDialogue _vossDialogue() {
  if (Adventure.readUecOrders) {
    return NpcDialogue(
      name: 'COMMANDER VOSS  ·  UEC',
      color: const Color(0xFFFF4444),
      lines: const [
        'You cracked a field terminal. Those orders were classified for a reason, Kaela.',
        'Collateral risk accepted. My signature. I know what I signed after Seven.',
        'If you still walk into the Core, bring me something truer than a ghost story — or we end the same way.',
      ],
      voicePaths: const [
        'audio/voices/voss_orders_1.mp3',
        'audio/voices/voss_orders_2.mp3',
        'audio/voices/voss_orders_3.mp3',
      ],
      choices: [
        if (!Adventure.flag('confronted_voss_orders'))
          const DialogueChoice(
            label: 'CONFRONT HIM WITH THE ORDERS',
            setFlag: 'confronted_voss_orders',
            replyLines: [
              'I wrote that line so no one else would have to. It did not save them.',
              'Go. If your Gaia is different, prove it. If she is not — I will finish what I started.',
            ],
            replyVoicePaths: [
              'audio/voices/voss_confront_1.mp3',
              'audio/voices/voss_confront_2.mp3',
            ],
          ),
        if (!Adventure.flag('refused_voss'))
          const DialogueChoice(
            label: 'REFUSE TO HAND OVER FRAGMENTS',
            setFlag: 'refused_voss',
            replyLines: [
              'Then we are finished talking. The wipe is already queued.',
            ],
            replyVoicePaths: [
              'audio/voices/voss_refuse_short.mp3',
            ],
          ),
      ],
    );
  }
  return NpcDialogue(
    name: 'COMMANDER VOSS  ·  UEC',
    color: const Color(0xFFFF4444),
    // Must match assets/audio/voices/voss_{1,2,3}.mp3 (Station Seven rewrite).
    lines: const [
      'Kaela Osei. Last chance. Hand over the fragments and walk away with your clearance intact.',
      'Station Seven went dark the last time a lattice woke. I will not bury another colony for an alien ghost story.',
      'If you reach the Core, understand this: I am not erasing history. I am choosing the living over the dead.',
    ],
    voicePaths: const [
      'audio/voices/voss_1.mp3',
      'audio/voices/voss_2.mp3',
      'audio/voices/voss_3.mp3',
    ],
    choices: const [
      DialogueChoice(
        label: 'ASK WHY HE HUNTS GAIA',
        discoverClue: 'voss_motive',
        setFlag: 'asked_voss_why',
        requireFlagUnset: 'asked_voss_why',
        replyLines: [
          'I signed the quarantine after Seven. I still hear the silence on that channel. Walk away, Kaela.',
        ],
        replyVoicePaths: [
          'audio/voices/voss_why.mp3',
        ],
      ),
      DialogueChoice(
        label: 'REFUSE TO HAND OVER FRAGMENTS',
        setFlag: 'refused_voss',
        requireFlagUnset: 'refused_voss',
        replyLines: [
          'Then we are finished talking. The wipe is already queued. Pray your ghost is worth three hundred more names.',
        ],
        replyVoicePaths: [
          'audio/voices/voss_refuse.mp3',
        ],
      ),
    ],
  );
}

NpcDialogue _miraDialogue() {
  return NpcDialogue(
    name: 'MIRA  ·  COLONY VENDOR',
    color: const Color(0xFFFFE08A),
    lines: const [
      'Lantern Town keeps its lamps lit for travellers like you. UEC patrols rarely bother us here.',
      'The board lists errands — but Asha, Dao, Echo-7 and the Archivist each settle their own. Talk to them when you\'re done.',
      'I still watch the east lot. I trade glimmer for gear. Portal south when you\'re ready.',
    ],
    voicePaths: const [
      'audio/voices/mira_1.mp3',
      'audio/voices/mira_2.mp3',
      'audio/voices/mira_3.mp3',
    ],
    choices: [
      const DialogueChoice(
        label: 'ASK ABOUT THE ARCHIVE',
        discoverClue: 'mira_rumour',
        setFlag: 'asked_mira_archive',
        requireFlagUnset: 'asked_mira_archive',
        replyLines: [
          'Traders say drones avoid the old archive walls. Something in there still hums on Aetherian frequencies.',
        ],
        replyVoicePaths: [
          'audio/voices/mira_archive.mp3',
        ],
      ),
      const DialogueChoice(
        label: 'SHOW ME THE BOARD',
        setFlag: 'mira_showed_board',
        replyLines: [
          'Chalk and string — accept a post if you like. Turn it in with whoever asked, not here.',
        ],
        replyVoicePaths: [
          'audio/voices/mira_board.mp3',
        ],
      ),
      const DialogueChoice(
        label: 'TRADE AT THE STALL',
        setFlag: 'mira_showed_shop',
        replyLines: [
          'Browse the stall — salvage and colony trinkets. Pay with glimmer from jobs and finds.',
        ],
        replyVoicePaths: [
          'audio/voices/mira_3.mp3',
        ],
      ),
      ...Quests.dialogueChoicesFor('mira'),
    ],
  );
}

NpcDialogue _eliasDialogue() {
  return NpcDialogue(
    name: 'ELIAS  ·  JUNK VENDOR',
    color: const Color(0xFF5B9CFF),
    lines: const [
      'Canal Works eats what the City throws west. I keep the pile honest.',
      'Got drone guts or scrap you do not want? Sell it — or trash it onto my heap and I will sell it back later.',
      'Mira trades polish and kit up in Lantern Town. Out here it is just junk.',
    ],
    voicePaths: const [],
    choices: [
      const DialogueChoice(
        label: 'OPEN THE JUNK STALL',
        setFlag: 'elias_showed_shop',
        replyLines: [
          'Heap and haul — buy what you dumped, sell what still rattles.',
        ],
        replyVoicePaths: [],
      ),
    ],
  );
}

NpcDialogue _dialogueFor(String mapId, String name) {
  switch (name) {
    case 'gaia':
      return mapId == 'world4' ? _gaiaCoreDialogue() : _gaiaDialogue();
    case 'asha':
      return _ashaDialogue();
    case 'echo7':
      return _echo7Dialogue();
    case 'archivist':
      return _archivistDialogue();
    case 'voss':
      return _vossDialogue();
    case 'mira':
      return _miraDialogue();
    case 'elias':
      return _eliasDialogue();
    default:
      throw ArgumentError('Unknown npc name "$name" in Tiled map');
  }
}

double _numProp(TiledObjectProperties p, String key, [double fallback = 0]) {
  final v = p.others[key];
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

/// Short salvage-lot loop for Elias — centers relative to his Tiled spawn
/// (30×30 top-left). Stays near the junk stall / scrap crates.
List<Vector2> _eliasPatrol(Vector2 tiledTopLeft) {
  final home = tiledTopLeft + Vector2(15, 15);
  return [
    home,
    home + Vector2(56, -24), // toward stall examine (north)
    home + Vector2(72, 40), // east scrap crates
    home + Vector2(-40, 48), // south-west oil fringe
  ];
}

/// Builders keyed by object name in the map's "gameplay" object layer.
/// Object x/y is the component's top-left corner in map pixels (except for
/// buildings, which are bottom-left anchored tile objects).
/// Stable id for a one-time pickup, from its map and Tiled position. An
/// object the generator moved (#26 layout pass) carries its old position as
/// property `pid`, so saves made before the move still find it.
String _pickupId(String mapId, String kind, TiledObjectProperties p) {
  final pid = (p.others['pid'] ?? '').toString();
  final at = pid.isNotEmpty ? pid : '${p.position.x.round()}_${p.position.y.round()}';
  return '$mapId:$kind:$at';
}

int? _destLevel(String raw) {
  switch (raw.trim().toLowerCase()) {
    case '1':
    case 'woods':
      return 1;
    case '2':
    case 'city':
      return 2;
    case '3':
    case 'ruins':
      return 3;
    case '4':
    case 'core':
      return 4;
    case '5':
    case 'town':
      return 5;
    case '6':
    case 'works':
      return 6;
    case '7':
    case 'winter':
      return 7;
    default:
      return int.tryParse(raw);
  }
}

Map<String, ObjectBuilder> _mapObjects(String mapId) => {
      'spawn': (p) => _PlayerSpawn(p.position),
      'entry': (p) {
        final side = (p.others['side'] ?? 'north').toString().toLowerCase();
        return MapEntryPoint(p.position, side: side);
      },
      'mapexit': (p) {
        final dest = _destLevel((p.others['dest'] ?? '').toString());
        if (dest == null) {
          throw ArgumentError('mapexit on $mapId needs dest=woods|city|town|ruins|core|works|winter');
        }
        final entry = (p.others['entry'] ?? 'north').toString().toLowerCase();
        final unlockKind = (p.others['unlock'] ?? '').toString();
        final needUnlock = p.others['unlock'] == true ||
            p.others['unlock'] == 'true' ||
            unlockKind == 'portal' ||
            unlockKind == 'friends';
        final size = Vector2(
          p.size.x > 0 ? p.size.x : 64,
          p.size.y > 0 ? p.size.y : 48,
        );
        // Woods → City south road: locked treeline art (#55). When the exit
        // opens (fragments + boulder), that image simply disappears — no
        // open-road overlay; the map tiles underneath are the road.
        final woodsSouthCity = mapId == 'world' && dest == 2 && needUnlock;
        final woodsNorthWinter = mapId == 'world' && dest == 7;
        return MapEdgeExit(
          p.position,
          size,
          destLevel: dest,
          entrySide: entry,
          canExit: unlockKind == 'friends'
              ? () => WinterNorth.isOpen
              : needUnlock
                  ? () => Travel.portalUsable(GameState.level)
                  : () => true,
          lockedTitle: (p.others['lockedTitle'] ?? 'PATH CLOSED').toString(),
          lockedBody: (p.others['lockedBody'] ??
                  'Something still holds this road. Check your objective.')
              .toString(),
          lockedSpritePath: woodsSouthCity
              ? 'obstacles/woods_south_exit_locked.png'
              : woodsNorthWinter
                  ? 'obstacles/woods_north_exit_locked.png'
                  : null,
          openSpritePath: null,
          beforeExit: () {
            final region = GameState.regionIds[GameState.levelForMap(mapId)] ?? '';
            if (!Gates.wantsFarewell(region)) return null;
            return () => _regionFarewell(region);
          },
        );
      },
      'portal': (p) {
        final dest = (p.others['dest'] ?? '').toString();
        if (dest == 'town') {
          // Side gate: only Lantern Town — amber so it reads as market, not story.
          return PortalComponent(
            p.position,
            canActivate: () => true,
            overlayId: 'portalTown',
            accent: const Color(0xFFFFE08A),
          );
        }
        return PortalComponent(p.position);
      },
      'npc': (p) {
        final name = (p.others['name'] ?? '').toString().toLowerCase();
        final sprite = (p.others['sprite'] ?? name).toString().toLowerCase();
        // EOE-110: Elias walks a short loop around the Canal Works salvage stall.
        final patrol = name == 'elias' ? _eliasPatrol(p.position) : const <Vector2>[];
        return NpcCharacter(p.position,
            dialogueOf: () => _dialogueFor(mapId, name),
            spritePath: 'sprites/npc_$sprite.png',
            npcKey: name,
            patrol: patrol);
      },
      'examine': (p) {
        final id = (p.others['id'] ?? _pickupId(mapId, 'examine', p)).toString();
        final clueId = () {
          final c = (p.others['clue'] ?? '').toString();
          return c.isEmpty ? null : c;
        }();
        final requiresItem = () {
          final i = (p.others['item'] ?? '').toString();
          return i.isEmpty ? null : i;
        }();
        final setFlag = () {
          final f = (p.others['flag'] ?? '').toString();
          return f.isEmpty ? null : f;
        }();
        final giveItem = () {
          final g = (p.others['give'] ?? '').toString();
          return g.isEmpty ? null : g;
        }();
        final completeQuest = () {
          final q = (p.others['quest'] ?? '').toString();
          return q.isEmpty ? null : q;
        }();
        final openQuestBoard =
            p.others['board'] == true || p.others['board'] == 'true';
        final openShop = p.others['shop'] == true || p.others['shop'] == 'true';
        final openJunkShop =
            p.others['junkShop'] == true || p.others['junkShop'] == 'true';
        // EOE-90: skip flavour-only examine dots (text toast, no story props).
        if (clueId == null &&
            requiresItem == null &&
            setFlag == null &&
            giveItem == null &&
            completeQuest == null &&
            !openQuestBoard &&
            !openShop &&
            !openJunkShop) {
          return _Gone();
        }
        return ExamineHotspot(
          p.position,
          id: id,
          title: (p.others['title'] ?? 'EXAMINE').toString(),
          text: (p.others['text'] ?? '...').toString(),
          clueId: clueId,
          requiresItem: requiresItem,
          consumeItem: p.others['consume'] == true || p.others['consume'] == 'true',
          setFlag: setFlag,
          giveItem: giveItem,
          completeQuest: completeQuest,
          openQuestBoard: openQuestBoard,
          openShop: openShop,
          openJunkShop: openJunkShop,
        );
      },
      'fragment': (p) {
        final id = _pickupId(mapId, 'fragment', p);
        if (SaveService.data.collected.contains(id)) return _Gone();
        // Pond grotto fragment lives inside the cave room (ENTER when lit).
        final gate = (p.others['gate'] ?? '').toString();
        if (gate == 'woods_grotto') return _Gone();
        return FragmentPickup(p.position,
            hidden: gate.isEmpty ? null : () => !Gates.isOpen(gate),
            collectRadius: gate.isEmpty ? FragmentPickup.defaultCollectRadius : 40,
            onCollected: () {
          SaveService.data.collected.add(id);
          final memory = int.tryParse((p.others['memory'] ?? '').toString());
          if (memory == Memories.frostMemory) {
            Memories.onFrostShardPicked();
          } else {
            Memories.onFragmentPicked();
          }
        });
      },
      'health': (p) {
        final id = _pickupId(mapId, 'health', p);
        if (SaveService.data.collected.contains(id)) return _Gone();
        return HealthPickup(p.position, onCollected: () {
          SaveService.data.collected.add(id);
          SaveService.requestAutosave();
        });
      },
      'drone': (p) {
        final nestRaw = (p.others['nest'] ?? '').toString();
        final nestId = nestRaw.isEmpty || nestRaw == 'false'
            ? null
            : (nestRaw == 'true' ? 'drone_nest' : nestRaw);
        final levelRaw = _numProp(p, 'level', -1).round();
        return UECDrone(
          p.position,
          startAngle: _numProp(p, 'startAngle'),
          kind: DroneKindParse.from((p.others['kind'] ?? '').toString()),
          nestQuestId: nestId,
          level: levelRaw > 0 ? levelRaw : null,
        );
      },
      // Rectangle = spawn area (designer draws it). Destructible pad at centre.
      'dronespawn': (p) {
        final customId = (p.others['id'] ?? '').toString();
        final id = customId.isNotEmpty
            ? customId
            : _pickupId(mapId, 'dronespawn', p);
        if (SaveService.data.collected.contains(id)) return _Gone();
        final nestRaw = (p.others['nest'] ?? '').toString();
        final nestId = nestRaw.isEmpty || nestRaw == 'false'
            ? null
            : (nestRaw == 'true' ? 'drone_nest' : nestRaw);
        final levelRaw = _numProp(p, 'level', -1).round();
        final area = Vector2(
          p.size.x > 0 ? p.size.x : 96,
          p.size.y > 0 ? p.size.y : 96,
        );
        return DroneSpawnPoint(
          p.position,
          area,
          saveId: id,
          kind: DroneKindParse.from((p.others['kind'] ?? '').toString()),
          interval: _numProp(p, 'interval', 8).clamp(2, 60),
          maxAlive: max(1, _numProp(p, 'max', 2).round()),
          hp: max(1, _numProp(p, 'hp', 80).round()),
          delay: _numProp(p, 'delay', 2).clamp(0.2, 30),
          nestQuestId: nestId,
          level: levelRaw > 0 ? levelRaw : null,
        );
      },
      'storygate': (p) => StoryGate(
            p.position,
            p.size,
            openFlag: (p.others['flag'] ?? 'ruins_gate_open').toString(),
          ),
      'light': (p) => LampLight(
            p.position,
            p.size,
            kind: LightKindStyle.parse((p.others['kind'] ?? 'lamp').toString()),
            radius: _numProp(p, 'radius', 80),
            style: (p.others['style'] ?? '').toString(),
          ),
      'ambient': (p) => AmbientPropFx(
            p.position,
            kind: (p.others['kind'] ?? 'steam').toString(),
            // The city's rooftop vents breathe neon-cyan steam.
            cyan: mapId == 'world2',
          ),
      // Crossroads friendship ring (woods): soft auras over standing stones.
      'friendshipstone': (p) => FriendshipStone(
            p.position,
            p.size,
            index: _numProp(p, 'index', 0).round(),
          ),
      'friendshipmonolith': (p) => FriendshipMonolith(p.position, p.size),
      'sentinel': (p) => SaveService.data.flag('sentinelDefeated')
          ? _Gone()
          : SentinelDrone(p.position, onDefeated: StoryBeats.onSentinelDefeated),
      'checkpoint': (p) => Checkpoint(p.position, label: (p.others['label'] ?? '').toString()),
      // --- M2: creatures and ability-gated secrets (woods) ---
      'creature': (p) {
        final id = (p.others['species'] ?? '').toString();
        final species = creatureSpecies[id];
        if (species == null) return _Gone(); // retired/unknown species: skip
        return WildCreature(species, p.position,
            objectId: _pickupId(mapId, 'creature', p),
            radiusTiles: _numProp(p, 'radius', 1),
            netted: p.others['netted'] == true);
      },
      'boulder': (p) => Boulder(p.position, p.size,
          id: _pickupId(mapId, 'boulder', p),
          push: Vector2(_numProp(p, 'pushX'), _numProp(p, 'pushY')) * 32),
      'darkzone': (p) => DarkZone(p.position, p.size, id: _pickupId(mapId, 'darkzone', p)),
      'glyph': (p) => GlyphTablet(p.position,
          id: _pickupId(mapId, 'glyph', p), glyph: (p.others['glyph'] ?? '').toString()),
      'stash': (p) => GlimmerStash(p.position,
          id: _pickupId(mapId, 'stash', p), amount: _numProp(p, 'glimmer', 10).round()),
      'hidden': (p) => BuriedItem(p.position,
          id: _pickupId(mapId, 'hidden', p), amount: _numProp(p, 'glimmer', 10).round()),
      'hiddenpath': (p) => HiddenPath(p.position, p.size, id: _pickupId(mapId, 'hiddenpath', p)),
      // Main-route ability gates (brief-woods-befriend-gates)
      'abilitygate': (p) => buildAbilityGate((p.others['gate'] ?? '').toString(), p.position, p.size) ?? _Gone(),
      'stump': (p) => SweetrootStump(p.position, p.size),
      'rock_moss': (p) => RockMoss(p.position, p.size),
      'sweetroot': (p) => SweetrootDrop(p.position),
      'pebble': (p) => RiverPebble(p.position, id: _pickupId(mapId, 'pebble', p)),
      'moonflower': (p) => Moonflower(p.position),
      // Tile objects: Tiled anchors them bottom-left, so x/y is the sprite's
      // bottom-left corner.
      'building': (p) {
        final id = (p.others['building'] ?? '').toString();
        final def = buildingDefs[id];
        if (def == null) {
          throw ArgumentError('Unknown building "$id" in Tiled map');
        }
        return Building(p.position - Vector2(0, def.h), id: id, def: def);
      },
    };

/// Stand-in for a map object that is already used up in the save (collected
/// pickup, quieted Sentinel): removes itself straight away.
class _Gone extends GameComponent {
  @override
  void onMount() {
    super.onMount();
    removeFromParent();
  }
}

/// The player that has been moved to its spawn/saved spot on this map. Until
/// then its position is meaningless and must not be saved.
CustomPlayer? _placedPlayer;

/// Moves the player to the map's spawn object (or, on CONTINUE, to the saved
/// position and checkpoint) once the map is loaded, then removes itself.
class _PlayerSpawn extends GameComponent {
  _PlayerSpawn(Vector2 spawn) {
    position = spawn;
    size = Vector2.all(CustomPlayer.sizePlayer);
  }

  /// Removal is deferred to Flame's lifecycle queue, which can lag a frame
  /// or two while other components finish loading; place the player once.
  bool _done = false;

  @override
  void update(double dt) {
    super.update(dt);
    if (_done) return;
    final player = gameRef.player;
    if (player == null) return;
    // Wait a beat so [MapEntryPoint]s from the same Tiled layer register.
    final entry = Travel.pendingSpawnEntry;
    if (entry != null && !MapEntryPoint.bySide.containsKey(entry)) return;
    _done = true;
    final save = SaveService.data;
    final debugAt = kDebugMode ? DebugPlaceJump.takePendingSpawn() : null;
    if (debugAt != null && player is CustomPlayer) {
      Travel.takePendingEntry();
      SaveService.resumePlayer = false;
      player.position = debugAt.clone();
      player.respawnPoint = debugAt.clone();
    } else if (SaveService.resumePlayer && player is CustomPlayer) {
      SaveService.resumePlayer = false;
      Travel.takePendingEntry();
      final at = save.player ?? save.checkpoint;
      final cp = save.checkpoint;
      player.position = at != null ? Vector2(at.x, at.y) : position.clone();
      player.respawnPoint = cp != null ? Vector2(cp.x, cp.y) : position.clone();
      CustomPlayer.healthNotifier.value =
          (save.health ?? CustomPlayer.maxHealth).clamp(1, CustomPlayer.maxHealth);
    } else {
      final side = Travel.takePendingEntry();
      final edge = side == null ? null : MapEntryPoint.bySide[side];
      player.position = (edge ?? position).clone();
      // Until a checkpoint is touched, Gaia pulls Kaela back to the spawn.
      if (player is CustomPlayer) player.respawnPoint ??= position.clone();
    }
    if (player is CustomPlayer) _placedPlayer = player;
    gameRef.camera.moveToPlayer();
    removeFromParent();
  }
}

// ---------------------------------------------------------------------------
// App root
// ---------------------------------------------------------------------------

class CustomMapGame extends StatefulWidget {
  const CustomMapGame({super.key});

  @override
  State<CustomMapGame> createState() => _CustomMapGameState();
}

class _CustomMapGameState extends State<CustomMapGame> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Backgrounded (phone home button, app switcher, web tab hidden, window
    // closing): save where Kaela stands right now, and silence audio.
    // mediaPlayer + Android music focus otherwise keeps BGM playing off-screen
    // (EOE-86 — MusicManager also mutes + drops focus; see pauseForAppLifecycle).
    // Also clear WASD — browsers drop KeyUp on tab switch, which left Kaela
    // walking forever (and off the map).
    //
    // Do NOT pause audio on inactive — see [shouldPauseGameAudio] (EOE-151).
    if (shouldPauseGameAudio(state)) {
      // Fire-and-forget: flag flips synchronously inside MusicManager before
      // the first await, so in-flight play() cannot restart audible BGM.
      MusicManager().pauseForAppLifecycle();
      SfxManager().pauseForAppLifecycle();
      GameInput.onFocusLost();
      if (_activeGame != null) {
        SaveService.saveNow();
      }
      return;
    }
    switch (state) {
      case AppLifecycleState.inactive:
        GameInput.onFocusLost();
        break;
      case AppLifecycleState.resumed:
        MusicManager().resumeForAppLifecycle();
        SfxManager().resumeForAppLifecycle();
        GameInput.onFocusGained();
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Echoes of Elysium',
      theme: ThemeData(primarySwatch: Colors.blue),
      builder: (context, child) {
        if (HudLayout.isTouch || child == null) return child ?? const SizedBox.shrink();
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(
              mq.textScaler.scale(1) * HudLayout.desktopTextScale,
            ),
          ),
          child: child,
        );
      },
      home: const IntroScreen(),
    );
  }
}

// ---------------------------------------------------------------------------
// Intro / title screen
// ---------------------------------------------------------------------------

class IntroScreen extends StatelessWidget {
  const IntroScreen({super.key});

  static const _brief =
      'Year 2387 · Elysium Colony\n\n'
      'You are Kaela Osei. A routine orbital pass on Gaia — the planet\'s caretaker AI — '
      'answered back on your neural channel. The diagnostic skiff died under you. '
      'You woke in the wreckage in the Whispering Woods.\n\n'
      'The United Earth Coalition wants Gaia erased. She needs you to prove what she '
      'really is: the surviving minds of an ancient people.\n\n'
      'First steps in the woods:\n'
      '1. Talk to Gaia by the crash site\n'
      '2. Make three friends in the woods and find two glowing memory fragments\n'
      '3. Walk south to the City before the UEC locks the road';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          // Phones in landscape are only ~400 logical px tall: shrink and
          // put the brief beside the title/buttons so it all fits; always
          // scrollable as a fallback.
          final compact = box.maxHeight < 600;
          final wide = box.maxWidth >= 700;
          final pad = compact ? 16.0 : 40.0;

          final title = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('ECHOES OF ELYSIUM',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: const Color(0xFF00FFCC),
                    fontSize: compact ? 24 : 32,
                    fontWeight: FontWeight.bold,
                    letterSpacing: compact ? 4 : 6,
                  )),
              const SizedBox(height: 8),
              const Text('A story of AI, nature, and the echoes of a lost world',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white38, fontSize: 13, letterSpacing: 1)),
            ],
          );

          final brief = Container(
            constraints: const BoxConstraints(maxWidth: 560),
            padding: EdgeInsets.all(compact ? 16 : 24),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF00FFCC).withOpacity(0.3)),
              borderRadius: BorderRadius.circular(8),
              color: Colors.white.withOpacity(0.03),
            ),
            child: Text(_brief,
                style: TextStyle(
                    color: Colors.white70,
                    fontSize: compact ? 13 : 14,
                    height: compact ? 1.5 : 1.7)),
          );

          final actions = ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: SaveService.hasSave,
                  builder: (context, saved, _) => saved
                      ? Column(mainAxisSize: MainAxisSize.min, children: [
                          _CyberButton(
                            label: 'CONTINUE',
                            filled: true,
                            wide: true,
                            onTap: () {
                              // Play BGM first (gesture-owned), then unlock SFX.
                              _continueGame(context);
                              AudioUnlock.nudge();
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(_saveSummary(SaveService.data),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  color: Colors.white38, fontSize: 12, letterSpacing: 1)),
                          SizedBox(height: compact ? 12 : 16),
                          _CyberButton(
                            label: 'BEGIN JOURNEY',
                            wide: true,
                            color: Colors.white54,
                            onTap: () {
                              _confirmNewGame(context);
                              AudioUnlock.nudge();
                            },
                          ),
                        ])
                      : _CyberButton(
                          label: 'BEGIN JOURNEY',
                          filled: true,
                          wide: true,
                          onTap: () {
                            _beginNewGame(context);
                            AudioUnlock.nudge();
                          },
                        ),
                ),
                SizedBox(height: compact ? 12 : 20),
                Text(_isTouch
                        ? 'Tap to move · tap foe to shoot · WASD optional'
                        : kDebugMode
                            ? 'Click pathfind · click foe / T shoot · WASD · Esc · J · I · ` · F2 jump · ⇧click tile'
                            : 'Click pathfind · click foe / T to shoot · WASD · Esc Menu · J · I',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white24, fontSize: 11, letterSpacing: 1.2)),
                const SizedBox(height: 10),
                const AppVersionLabel(),
              ],
            ),
          );

          final Widget content = (compact && wide)
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [title, const SizedBox(height: 24), actions],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(child: brief),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    title,
                    SizedBox(height: compact ? 20 : 36),
                    brief,
                    SizedBox(height: compact ? 20 : 36),
                    actions,
                  ],
                );

          // Window can report a tiny height on first frame / short displays;
          // never pass a negative minHeight into ConstrainedBox.
          final minH = (box.maxHeight - pad * 2).clamp(0.0, double.infinity);
          return SingleChildScrollView(
            padding: EdgeInsets.all(pad),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minH),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: content,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Save / continue
// ---------------------------------------------------------------------------

const _regionNames = {
  'woods': 'Whispering Woods',
  'city': 'The City',
  'ruins': 'The Ruins',
  'core': 'Gaia\'s Core',
  'town': 'Lantern Town',
  'works': 'Canal Works',
  'winter': 'Frost Hollow',
};

String _saveSummary(SaveData d) {
  final region = _regionNames[d.regionId] ?? d.regionId;
  final mins = (d.playTimeSeconds / 60).floor();
  final time = mins < 1 ? '' : (mins < 60 ? '  ·  ${mins}m' : '  ·  ${mins ~/ 60}h ${mins % 60}m');
  return '$region$time';
}

Widget _screenForMap(String mapId) {
  switch (mapId) {
    case 'world2':
      return const Map2GameScreen();
    case 'world3':
      return const Map3GameScreen();
    case 'world4':
      return const Map4GameScreen();
    case 'world5':
      return const Map5GameScreen();
    case 'world6':
      return const Map6GameScreen();
    case 'world7':
      return const Map7GameScreen();
    default:
      return const CustomMapGameScreen();
  }
}

/// Warp to a travel destination (shared by every portal menu).
Future<void> _travelTo(BuildContext context, TravelDest dest) async {
  final nav = Navigator.of(context);
  final mapId = Travel.mapIdFor(dest.level);
  MapEntryPoint.bySide.clear();
  // Start next region BGM while we still have a click activation when possible.
  MusicManager().play(_musicAssetForMap(mapId));
  await _leaveMap(nextMapId: mapId);
  final screen = _screenForMap(mapId);
  if (dest.level == 2) {
    nav.pushReplacement(Cutscenes.route(
      id: Cutscenes.coalition,
      once: true,
      then: (_) => screen,
    ));
  } else {
    nav.pushReplacement(MaterialPageRoute(builder: (_) => screen));
  }
}

/// Debug place-jumper: map + spawn (and optional interior). Skips cutscenes /
/// story gates. Only reachable from [kDebugMode] UI / F2.
Future<void> _debugWarp(BuildContext context, DebugPlace place) async {
  if (!kDebugMode) return;
  DebugPlaceJump.hide();
  _debugPreparePlace(place);

  final sameMap = GameState.level == place.level && _activeGame != null;
  if (sameMap && place.interiorId == null) {
    final g = _activeGame!;
    final player = g.player;
    final at = _debugSpawnFor(place);
    if (player != null && at != null) {
      player.position = at.clone();
      if (player is CustomPlayer) player.respawnPoint = at.clone();
      g.camera.moveToPlayer();
    } else if (place.entrySide != null) {
      Travel.pendingSpawnEntry = place.entrySide;
      final edge = MapEntryPoint.bySide[place.entrySide!];
      if (player != null && edge != null) {
        player.position = edge.clone();
        g.camera.moveToPlayer();
      }
    }
    GameToast.show('DEBUG JUMP', body: place.label, compact: true, color: const Color(0xFF00FF88));
    return;
  }

  if (sameMap && place.interiorId != null) {
    final g = _activeGame!;
    final at = _debugSpawnFor(place);
    if (at != null && g.player != null) {
      g.player!.position = at.clone();
    }
    await _debugEnterInterior(g, place.interiorId!);
    return;
  }

  // Cross-map: leave, land at spawn / edge, then maybe enter interior.
  final mapId = Travel.mapIdFor(place.level);
  MapEntryPoint.bySide.clear();
  DebugPlaceJump.pendingInterior = place.interiorId;
  DebugPlaceJump.pendingSpawn = _debugSpawnFor(place);
  if (place.entrySide != null && DebugPlaceJump.pendingSpawn == null) {
    Travel.pendingSpawnEntry = place.entrySide;
  }
  MusicManager().play(_musicAssetForMap(mapId));
  final nav = Navigator.of(context);
  await _leaveMap(nextMapId: mapId);
  if (!context.mounted) return;
  nav.pushReplacement(MaterialPageRoute(builder: (_) => _screenForMap(mapId)));
}

Vector2? _debugSpawnFor(DebugPlace place) {
  if (place.spawnX == null || place.spawnY == null) return null;
  return Vector2(place.spawnX!, place.spawnY!);
}

void _debugPreparePlace(DebugPlace place) {
  // Unlock story-gated rooms so the jumper always works mid-save.
  if (place.interiorId == 'archive_library') {
    Adventure.setFlag('archive_opened');
  }
  if (place.interiorId == 'pond_grotto') {
    Gates.open('woods_grotto');
  }
  // Mark region visited so portal menus stay usable after a debug hop.
  final region = GameState.regionIds[place.level];
  if (region != null) GameState.markRegionVisited(region);
}

Future<void> _debugEnterInterior(BonfireGameInterface game, String id) async {
  if (!kDebugMode) return;
  // Prefer a live Building / GrottoGate so exit puts Kaela at the door.
  if (id == 'pond_grotto') {
    Gates.open('woods_grotto');
    for (final g in game.query<GrottoGate>(onlyVisible: false)) {
      await Interiors.enterAt(game, id, g.mouthFront, force: true);
      return;
    }
    // Fallback near the LIGHT gate tile if the component isn't ready yet.
    await Interiors.enterAt(game, id, Vector2(1180, 420), force: true);
    return;
  }
  for (final b in game.query<Building>(onlyVisible: false)) {
    if (b.id != id) continue;
    await Interiors.enterAt(game, id, Interiors.doorFront(b), force: true);
    return;
  }
  GameToast.show('DEBUG JUMP',
      body: 'No $id on this map', compact: true, color: const Color(0xFFFF6688));
}

/// Invisible overlay: [MapEdgeExit] queued a walk-off; travel immediately.
class _EdgeTravelOverlay extends StatefulWidget {
  final BonfireGameInterface game;
  const _EdgeTravelOverlay({required this.game});

  @override
  State<_EdgeTravelOverlay> createState() => _EdgeTravelOverlayState();
}

class _EdgeTravelOverlayState extends State<_EdgeTravelOverlay> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final level = Travel.takePendingEdgeLevel();
      widget.game.overlays.remove('edgeTravel');
      if (level == null || !mounted) return;
      final dest = Travel.byLevel(level);
      if (dest == null) return;
      SfxManager().playPortal();
      await _travelTo(context, dest);
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

Future<bool> _confirmCoreActivation(BuildContext context) async {
  if (Memories.allFound) return true;
  final hints = Memories.missingHints;
  const accent = Color(0xFFFFAA44);
  final go = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) {
      final compact = DialogChrome.compactOf(MediaQuery.sizeOf(ctx));
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Material(
              color: Colors.transparent,
              child: DialogChrome.panel(
                accent: accent,
                compact: compact,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DialogChrome.speakerLabel(
                        'MEMORIES INCOMPLETE', accent, compact: compact),
                    SizedBox(height: compact ? 8 : 10),
                    Text(
                      'You carry ${Memories.progressLabel} Aetherian memories.\n'
                      'Activate now and Voss will not fully stand down — the story ends unfinished.\n\n'
                      'Still missing:\n'
                      '${hints.map((h) => '· $h').join('\n')}\n\n'
                      'You can close this gate and return for the rest.',
                      style: DialogChrome.bodyStyle(compact: compact),
                    ),
                    SizedBox(height: compact ? 12 : 16),
                    DialogChrome.choiceButton(
                      label: 'ACTIVATE ANYWAY',
                      accent: accent,
                      filled: true,
                      compact: compact,
                      wide: true,
                      onTap: () => Navigator.pop(ctx, true),
                    ),
                    SizedBox(height: compact ? 6 : 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: DialogChrome.textAction(
                        label: 'KEEP SEARCHING',
                        compact: compact,
                        onTap: () => Navigator.pop(ctx, false),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  return go == true;
}

Future<void> _activateCoreRecord(BuildContext context) async {
  final nav = Navigator.of(context);
  SaveService.data.setFlag('completed');
  // Ending A: Core battle (Gaia rewrites the swarm) then stand-down price —
  // open-channel confession + resignation.
  if (Memories.allFound) {
    Adventure.setFlag('gaia_hacked_drones');
    Adventure.discover('core_drone_hack');
    Adventure.setFlag('voss_stood_down');
    Adventure.discover('voss_resignation');
  }
  await _leaveMap();
  final endingId = Memories.allFound ? Cutscenes.endingA : Cutscenes.endingB;
  nav.pushReplacement(Cutscenes.route(
    id: endingId,
    then: (_) => const _VictoryScreen(),
  ));
}

/// BGM asset for a map — keep in sync with each screen's `onReady` play().
String _musicAssetForMap(String mapId) {
  switch (mapId) {
    case 'world2':
    case 'world6':
      return 'assets/audio/music/Neon_Shadows.mp3';
    case 'world3':
    case 'world5':
      return 'assets/audio/music/Neon_Mirage.mp3';
    case 'world7':
      return 'assets/audio/music/Whispering_Pines.mp3';
    case 'world4':
      return 'assets/audio/music/Echoes_of_the Deep_Mine.mp3';
    default:
      return 'assets/audio/music/Whispering_Pines.mp3';
  }
}

void _continueGame(BuildContext context) {
  SaveService.prepareResume();
  // Start BGM inside this click — map [onReady] is too late for autoplay.
  MusicManager().play(_musicAssetForMap(SaveService.data.mapId));
  Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => _screenForMap(SaveService.data.mapId)));
}

Future<void> _beginNewGame(BuildContext context) async {
  final nav = Navigator.of(context);
  // Start BGM before any await so the click's autoplay activation still holds.
  MusicManager().play(_musicAssetForMap('world'));
  await SaveService.startNewGame();
  nav.pushReplacement(Cutscenes.route(
      id: Cutscenes.awakening, then: (_) => const CustomMapGameScreen()));
}

Future<void> _confirmNewGame(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF06060F),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: const Color(0xFF00FFCC).withValues(alpha: 0.6)),
      ),
      title: const Text('Begin a new journey?',
          style: TextStyle(color: Color(0xFF00FFCC), fontSize: 18, letterSpacing: 1)),
      content: const Text(
          'Your saved journey will be replaced by a fresh start in the woods.',
          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('KEEP MY SAVE', style: TextStyle(color: Colors.white54)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('START OVER',
              style: TextStyle(color: Color(0xFF00FFCC), fontWeight: FontWeight.bold)),
        ),
      ],
    ),
  );
  // START OVER is its own gesture — begin music inside that turn.
  if (ok == true && context.mounted) await _beginNewGame(context);
}

/// Session clock for play time, running while a map is on screen.
final _playClock = Stopwatch();

/// Copies live game state into the save record before every write.
void _snapshot(SaveData d) {
  d.dayTime = DayCycle.time.value;
  d.playTimeSeconds += _playClock.elapsedMilliseconds / 1000;
  _playClock.reset();
  if (_activeGame == null) return;
  GameState.writeTo(d);
  final p = CustomPlayer.current;
  if (p != null && identical(p, _placedPlayer)) {
    final cp = p.respawnPoint;
    // Mid-respawn the body is about to be moved to the checkpoint.
    final pos = p.isRespawning && cp != null ? cp : p.position;
    d.player = SavePoint(pos.x, pos.y);
    d.checkpoint = cp == null ? null : SavePoint(cp.x, cp.y);
    d.health = p.isRespawning ? CustomPlayer.maxHealth : CustomPlayer.healthNotifier.value;
  }
}

/// The first time Kaela leaves [region] with its friends: they stop at the
/// treeline (the companion stays behind), Gaia and Kaela say goodbye.
Future<void> _regionFarewell(String region) async {
  final goal = regionGoals[region];
  if (goal == null) return;
  Gates.markFarewell(region);
  final c = Companion.current;
  if (c != null && c.present) Companion.holdAt = c.bodyCenter.clone();
  GameToast.show('GAIA',
      body: goal.farewellGaia,
      color: const Color(0xFF00FF88),
      portrait: 'assets/images/sprites/npc_gaia.png',
      seconds: 3.4);
  await Future<void>.delayed(const Duration(milliseconds: 3400));
  GameToast.show('KAELA', body: goal.farewellKaela, color: const Color(0xFF66DDFF), seconds: 2.4);
  await Future<void>.delayed(const Duration(milliseconds: 2400));
  await SaveService.saveNow();
}

/// Leaving the current map (portal, main menu, ending): save, then stop
/// treating the old map as live.
Future<void> _leaveMap({String? nextMapId}) async {
  Regions.previous = SaveService.data.regionId;
  await SaveService.saveNow();
  _activeGame = null;
  _placedPlayer = null;
  _playClock.stop();
  if (nextMapId != null) {
    // Map transition: the next map starts fresh at its spawn.
    final d = SaveService.data;
    d.mapId = nextMapId;
    d.regionId = GameState.regionIds[GameState.levelForMap(nextMapId)]!;
    d.player = null;
    d.checkpoint = null;
    d.objectiveStep = 0;
    d.fragments = 0;
    await SaveService.saveNow(takeSnapshot: false);
  }
}

/// onReady for every map: restore the objective on CONTINUE, otherwise start
/// the level fresh and save the transition.
/// Tiled map asset for pathfinding wall primes (see [ClickPathfinder.primeFromAsset]).
String _mapAssetForLevel(int level) => switch (level) {
      1 => 'maps/world.tmj',
      2 => 'maps/world2.tmj',
      3 => 'maps/world3.tmj',
      4 => 'maps/world4.tmj',
      5 => 'maps/world5.tmj',
      6 => 'maps/world6.tmj',
      7 => 'maps/world7.tmj',
      _ => 'maps/world.tmj',
    };

Future<void> _startLevel(BonfireGameInterface game, int level) async {
  _onMapReady(game);
  await ObstacleMasks.ensureLoaded();
  BuildingMasks.loadFromDisk();
  // Walls from TMJ (complete) so click-paths go around forests, not through.
  await ClickPathfinder.primeFromAsset(_mapAssetForLevel(level));
  if (kDebugMode) {
    await DebugTileInspect.primeFromAsset(_mapAssetForLevel(level));
  }
  SaveService.snapshot = _snapshot;
  // Companions stay home: the region on screen decides who follows.
  final arrivedFrom = Regions.previous;
  Regions.previous = '';
  Regions.current = GameState.regionIds[level] ?? 'woods';
  Bonds.revision.value++; // HUD companion chip follows the region rule
  Companion.holdAt = null;
  // M2: day/night clock, companion and creature/obstacle interactions
  DayCycle.time.value = SaveService.data.dayTime;
  WellRested.load();
  Bonds.revision.value++;
  Interaction.reset();
  GameToast.current.value = null;
  Journal.open.value = false;
  Equipment.open.value = false;
  Shop.open.value = false;
  JunkShop.open.value = false;
  QuestBoard.open.value = false;
  void onOverlay(bool open) {
    final g = _activeGame;
    if (g == null || _paused.value) return;
    if (open) {
      SaveService.saveNow();
      g.pauseEngine();
    } else if (!_anyUiHold()) {
      g.resumeEngine();
    }
  }

  _overlayHoldFn = onOverlay;
  if (!_dialogueHoldWired) {
    _dialogueHoldWired = true;
    NpcCharacter.activeDialogue.addListener(_onDialogueHold);
    AIFragment.activeDialogue.addListener(_onDialogueHold);
  }

  Journal.onOpenChanged = onOverlay;
  Equipment.onOpenChanged = onOverlay;
  Shop.onOpenChanged = onOverlay;
  JunkShop.onOpenChanged = onOverlay;
  QuestBoard.onOpenChanged = onOverlay;
  Journal.returnToTitle = (context) async {
    final nav = Navigator.of(context);
    Journal.hide();
    await _leaveMap();
    nav.pushReplacement(MaterialPageRoute(builder: (_) => const IntroScreen()));
  };
  Equipment.openInMenu = () => Journal.show(tab: Journal.tabItems);
  Equipment.toggleInMenu = Journal.toggleItems;
  Equipment.hideInMenu = Journal.hide;
  Journal.dismissOthers = () {
    Equipment.open.value = false;
    Shop.open.value = false;
    JunkShop.open.value = false;
    QuestBoard.open.value = false;
  };
  Equipment.dismissOthers = () {
    Journal.open.value = false;
    Shop.open.value = false;
    JunkShop.open.value = false;
    QuestBoard.open.value = false;
  };
  Shop.dismissOthers = () {
    Journal.open.value = false;
    Equipment.open.value = false;
    JunkShop.open.value = false;
    QuestBoard.open.value = false;
  };
  JunkShop.dismissOthers = () {
    Journal.open.value = false;
    Equipment.open.value = false;
    Shop.open.value = false;
    QuestBoard.open.value = false;
  };
  QuestBoard.dismissOthers = () {
    Journal.open.value = false;
    Equipment.open.value = false;
    Shop.open.value = false;
    JunkShop.open.value = false;
  };
  game.add(DayClock());
  // Night tileset swap + lamp glows (EOE-99). Not on room interiors
  // (those use DayClock without overworld sheets).
  NightLights.ensureWash(game);
  game.add(InteractionManager());
  game.add(Companion());
  _playClock
    ..reset()
    ..start();
  Travel.markVisited(level);
  final dest = Travel.byLevel(level);
  if (dest != null) {
    MmoFeedback.enterZone(dest.title, regionId: dest.regionId);
  }
  final d = SaveService.data;
  if (Gates.wantsReturnLine(Regions.current, from: arrivedFrom)) {
    Future.delayed(const Duration(milliseconds: 1200), () {
      GameToast.show('FRIENDS', body: regionGoals[Regions.current]!.returnLine, color: const Color(0xFF66FFAA));
    });
  }
  if (SaveService.resumeObjective && d.mapId == GameState.mapIds[level]) {
    SaveService.resumeObjective = false;
    GameState.restore(level, d);
    return;
  }
  SaveService.resumeObjective = false;
  switch (level) {
    case 1:
      GameState.resetMap1();
    case 2:
      GameState.resetMap2();
    case 3:
      GameState.resetMap3();
    case 4:
      GameState.resetMap4();
    case 5:
      GameState.resetMap5();
    case 6:
      GameState.resetMap6();
    case 7:
      GameState.resetMap7();
    default:
      GameState.resetMap1();
  }
  SaveService.saveNow();
  // Debug place-jumper: enter a room after the map finishes loading.
  if (kDebugMode) {
    final room = DebugPlaceJump.takePendingInterior();
    if (room != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // Buildings / gates finish registering a frame or two after onReady.
        await Future<void>.delayed(const Duration(milliseconds: 80));
        final g = _activeGame;
        if (g == null) return;
        await _debugEnterInterior(g, room);
      });
    }
  }
  // First landing in the woods: say the mission out loud (cutscene can blur).
  if (level == 1 && !d.flag('opening_brief_shown')) {
    d.setFlag('opening_brief_shown');
    Future.delayed(const Duration(milliseconds: 900), () {
      GameToast.show(
        'YOUR MISSION',
        body:
            'You woke in the skiff wreck.\n'
            '1) Talk to Gaia (cyan hologram by the crash)\n'
            '2) Find Asha at her camp: the woods need friends\n'
            '3) Collect 2 glowing memory fragments, then walk south to the City\n\n'
            'Objective stays on the right TRACKER.',
        color: const Color(0xFF00FFCC),
        seconds: 9,
      );
      SaveService.requestAutosave();
    });
  }
}

KeyEventResult _handleDebugKey(FocusNode _, KeyEvent event) {
  if (kDebugMode &&
      event is KeyDownEvent &&
      event.logicalKey == LogicalKeyboardKey.backquote) {
    GameDebug.toggle();
    if (!GameDebug.isOn) {
      DebugPlaceJump.hide();
      DebugTileInspect.lastLabel.value = null;
    }
    return KeyEventResult.handled;
  }
  if (kDebugMode && DebugPlaceJump.handleKey(event)) {
    return KeyEventResult.handled;
  }
  if (kDebugMode &&
      event is KeyDownEvent &&
      GameDebug.isOn &&
      event.logicalKey == LogicalKeyboardKey.keyG) {
    GameDebug.toggleWalkGrid();
    GameToast.show(
      GameDebug.showWalkGrid ? 'WALK GRID ON' : 'WALK GRID OFF',
      body: 'G toggles pathfinding overlay',
      compact: true,
      color: const Color(0xFF00FF88),
    );
    return KeyEventResult.handled;
  }
  if (kDebugMode &&
      GameDebug.isOn &&
      (DebugMaskEditor.instance?.handleKey(event) ?? false)) {
    return KeyEventResult.handled;
  }
  if (event is KeyDownEvent &&
      (event.logicalKey == LogicalKeyboardKey.keyJ ||
          event.logicalKey == LogicalKeyboardKey.keyM ||
          event.logicalKey == LogicalKeyboardKey.keyP) &&
      !_paused.value) {
    Journal.toggle();
    return KeyEventResult.handled;
  }
  if (event is KeyDownEvent &&
      event.logicalKey == LogicalKeyboardKey.keyI &&
      !_paused.value) {
    Journal.toggleItems();
    return KeyEventResult.handled;
  }
  if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
    if (Journal.open.value) {
      Journal.hide();
      return KeyEventResult.handled;
    }
    if (Equipment.open.value) {
      Equipment.hide();
      return KeyEventResult.handled;
    }
    if (Shop.open.value) {
      Shop.hide();
      return KeyEventResult.handled;
    }
    if (JunkShop.open.value) {
      JunkShop.hide();
      return KeyEventResult.handled;
    }
    if (QuestBoard.open.value) {
      QuestBoard.hide();
      return KeyEventResult.handled;
    }
    // Esc with nothing open → journal hub (replaces the old pause menu).
    Journal.show();
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}

// ---------------------------------------------------------------------------
// Pause (Esc / P or the PAUSE button): freezes the game.
// ---------------------------------------------------------------------------

final _paused = ValueNotifier<bool>(false);
BonfireGameInterface? _activeGame;
void Function(bool open)? _overlayHoldFn;
bool _dialogueHoldWired = false;

bool _anyUiHold() =>
    Journal.open.value ||
    Equipment.open.value ||
    Shop.open.value ||
    JunkShop.open.value ||
    QuestBoard.open.value ||
    NpcCharacter.activeDialogue.value != null ||
    AIFragment.activeDialogue.value != null;

void _onDialogueHold() {
  if (Pause.suppressDialogueHold) return;
  _overlayHoldFn?.call(
    NpcCharacter.activeDialogue.value != null ||
        AIFragment.activeDialogue.value != null,
  );
}

void _setPaused(bool on) {
  if (on && Journal.open.value) {
    Journal.open.value = false; // the pause menu takes over (engine stays paused)
  }
  if (on && Equipment.open.value) {
    Equipment.open.value = false;
  }
  if (on && Shop.open.value) {
    Shop.open.value = false;
  }
  if (on && JunkShop.open.value) {
    JunkShop.open.value = false;
  }
  if (on && QuestBoard.open.value) {
    QuestBoard.open.value = false;
  }
  _paused.value = on;
  final g = _activeGame;
  if (g == null) return;
  if (on) SaveService.saveNow();
  if (on) {
    // Drop any held direction so a KeyUp during the menu cannot leave Kaela
    // skating after resume.
    final p = g.player;
    if (p is CustomPlayer) p.haltMovement();
    g.pauseEngine();
  } else {
    g.resumeEngine();
    // Sliders/buttons steal focus; put WASD back on Bonfire's FocusNode.
    GameInput.reclaim(releaseKeys: false);
  }
}

/// Called from each map's onReady.
void _onMapReady(BonfireGameInterface game) {
  _activeGame = game;
  Pause.set = _setPaused;
  Memories.attach(game);
  StoryBeats.attach(game);
  _paused.value = false;
  // Do NOT releaseAll here: walking off a map while holding WASD would drop
  // Flutter's pressed set while the OS key is still down. Reclaim focus + sync.
  GameInput.reclaim(releaseKeys: false);
  // Pathfinding walk grid (visible only while DEBUG is on).
  for (final g in game.query<DebugWalkGrid>()) {
    g.removeFromParent();
  }
  game.add(DebugWalkGrid());
  for (final g in game.query<DebugMaskEditor>()) {
    g.removeFromParent();
  }
  game.add(DebugMaskEditor());
}

/// Map pointer → mask editor (debug) or click-to-move / click-to-attack.
///
/// Full-screen [Listener] *above* [BonfireWidget] (not wrapping it). On Flutter
/// web, Flame's canvas often eats parent gestures; a sibling overlay still
/// receives pointer downs so League-style shoot/move works. [translucent] lets
/// events also reach the game below (focus / Bonfire internals).
/// Global pointer → Bonfire viewport pixels (mask editor / debug).
Vector2 _pointerToViewport(Offset global) {
  final g = _activeGame;
  if (g != null) {
    return g.globalToViewportPosition(Vector2(global.dx, global.dy));
  }
  return Vector2(global.dx, global.dy);
}

/// Global pointer → world (Kaela click-move / click-attack).
Vector2 _pointerToWorld(Offset global) {
  final g = _activeGame;
  if (g != null) {
    return g.screenToWorld(Vector2(global.dx, global.dy));
  }
  return Vector2(global.dx, global.dy);
}

Widget _mapPointer({bool checkDialogue = false}) {
  return Positioned.fill(
    child: Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        AudioUnlock.nudge();
        // Primary button / touch only (ignore right/middle).
        // `buttons == 0` is normal for some web pointerdowns and for touch.
        if (e.buttons != 0 && (e.buttons & 0x1) == 0) return;
        if (checkDialogue) {
          if (NpcCharacter.activeDialogue.value != null) return;
          if (AIFragment.activeDialogue.value != null) return;
        }
        final screen = _pointerToViewport(e.position);
        final world = _pointerToWorld(e.position);
        // Shift+click (DEBUG on): name the tile/prop under the cursor.
        if (DebugTileInspect.tryHandleWorldClick(world)) return;
        final ed = DebugMaskEditor.instance;
        if (ed != null && GameDebug.isOn && ed.onScreenTap(screen)) return;
        if (GameDebug.isOn) {
          DebugMaskEditor.instance?.onScreenPanStart(screen);
        }
        // World space — handle immediately (gesture turn) so shots fire on web.
        // Do not also queue pendingClick or _issueClick runs twice.
        final kaela = CustomPlayer.current;
        if (kaela != null) {
          kaela.handleWorldClick(world);
        } else {
          CustomPlayer.pendingClick.value = world;
        }
      },
      onPointerMove: (e) {
        final ed = DebugMaskEditor.instance;
        if (ed == null || !ed.isDragging) return;
        ed.onScreenPanUpdate(_pointerToViewport(e.position));
      },
      onPointerUp: (_) => DebugMaskEditor.instance?.onScreenPanEnd(),
      onPointerCancel: (_) => DebugMaskEditor.instance?.onScreenPanEnd(),
      child: const SizedBox.expand(),
    ),
  );
}

// Keyboard (WASD / arrows) only — click/tap pathfinding is the pointer move.
// Accepted keys stay empty so E / ` / Esc still reach the app.
List<PlayerController> _playerControllers() => [
      Keyboard(
        config: KeyboardConfig(
          directionalKeys: [
            KeyboardDirectionalKeys.arrows(),
            KeyboardDirectionalKeys.wasd(),
          ],
          acceptedKeys: [], // filled with the directional keys by KeyboardConfig
        ),
      ),
    ];

// ---------------------------------------------------------------------------
// Map 1 — Elysium Forest
// ---------------------------------------------------------------------------

class CustomMapGameScreen extends StatelessWidget {
  const CustomMapGameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    CustomPlayer.healthNotifier.value = CustomPlayer.maxHealth;
    // Do not autofocus: Bonfire owns [GameInput.focusNode]. An autofocus
    // parent steals primary focus after cutscenes and kills WASD.
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _handleDebugKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          BonfireWidget(
            focusNode: GameInput.focusNode,
            playerControllers: _playerControllers(),
            player: CustomPlayer(Vector2.zero()),
            map: CustomMap('maps/world.tmj', objectsBuilder: _mapObjects('world')),
            cameraConfig: CameraConfig(moveOnlyMapArea: true, zoom: HudLayout.worldZoom),
            overlayBuilderMap: {
              'portalReached': (ctx, game) =>
                  _PortalOverlay(game: game, fromLevel: 1),
              'edgeTravel': (ctx, game) => _EdgeTravelOverlay(game: game),
            },
            onReady: (game) async {
              await _startLevel(game, 1);
              MusicManager().play('assets/audio/music/Whispering_Pines.mp3');
            },
          ),
          _mapPointer(checkDialogue: true),
          const NightTint(),
          const _Vignette(),
          const GameHud(),
          const _NpcDialogueLayer(),
          // NPC interact prompt
          const TalkPrompt(),
          const InteractPromptLayer(),
          const ToastLayer(),
          const _CalmLayer(),
          if (kDebugMode) _DebugOverlay(),
          const JournalOverlay(),
          const EquipmentOverlay(),
          const ShopOverlay(),
          const JunkShopOverlay(),
          const QuestBoardOverlay(),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Map 2 — Neon City
// ---------------------------------------------------------------------------

class Map2GameScreen extends StatelessWidget {
  const Map2GameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Do not autofocus: Bonfire owns [GameInput.focusNode]. An autofocus
    // parent steals primary focus after cutscenes and kills WASD.
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _handleDebugKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          BonfireWidget(
            focusNode: GameInput.focusNode,
            playerControllers: _playerControllers(),
            player: CustomPlayer(Vector2.zero()),
            map: CustomMap('maps/world2.tmj', objectsBuilder: _mapObjects('world2')),
            cameraConfig: CameraConfig(moveOnlyMapArea: true, zoom: HudLayout.worldZoom),
            overlayBuilderMap: {
              'portalReached': (ctx, game) =>
                  _PortalOverlay(game: game, fromLevel: 2),
              'portalTown': (ctx, game) => _TownPortalOverlay(game: game),
              'edgeTravel': (ctx, game) => _EdgeTravelOverlay(game: game),
            },
            onReady: (game) async {
              await _startLevel(game, 2);
              MusicManager().play('assets/audio/music/Neon_Shadows.mp3');
            },
          ),
          _mapPointer(),
          const NightTint(),
          const _Vignette(),
          const GameHud(),
          // AI Fragment dialogue overlay
          ValueListenableBuilder<String?>(
            valueListenable: AIFragment.activeDialogue,
            builder: (_, text, __) =>
                text != null ? _DialogueOverlay(text: text) : const SizedBox.shrink(),
          ),
          const _NpcDialogueLayer(),
          const TalkPrompt(),
          const InteractPromptLayer(),
          const ToastLayer(),
          const _CalmLayer(),
          if (kDebugMode) _DebugOverlay(),
          const JournalOverlay(),
          const EquipmentOverlay(),
          const ShopOverlay(),
          const JunkShopOverlay(),
          const QuestBoardOverlay(),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Map 3 — Cyberpunk City Ruins
// ---------------------------------------------------------------------------

class Map3GameScreen extends StatelessWidget {
  const Map3GameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Do not autofocus: Bonfire owns [GameInput.focusNode]. An autofocus
    // parent steals primary focus after cutscenes and kills WASD.
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _handleDebugKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          BonfireWidget(
            focusNode: GameInput.focusNode,
              playerControllers: _playerControllers(),
              player: CustomPlayer(Vector2.zero()),
              map: CustomMap('maps/world3.tmj', objectsBuilder: _mapObjects('world3')),
              cameraConfig: CameraConfig(moveOnlyMapArea: true, zoom: HudLayout.worldZoom),
              overlayBuilderMap: {
                'portalReached': (ctx, game) =>
                    _PortalOverlay(game: game, fromLevel: 3),
                'edgeTravel': (ctx, game) => _EdgeTravelOverlay(game: game),
              },
              onReady: (game) async {
                await _startLevel(game, 3);
                MusicManager().play('assets/audio/music/Neon_Mirage.mp3');
              },
            ),
          _mapPointer(),
          const NightTint(),
          const _Vignette(),
          const GameHud(),
          const _NpcDialogueLayer(),
          const TalkPrompt(),
          const InteractPromptLayer(),
          const ToastLayer(),
          const _CalmLayer(),
          if (kDebugMode) _DebugOverlay(),
          const JournalOverlay(),
          const EquipmentOverlay(),
          const ShopOverlay(),
          const JunkShopOverlay(),
          const QuestBoardOverlay(),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Map 4 — Gaia's Core
// ---------------------------------------------------------------------------

class Map4GameScreen extends StatelessWidget {
  const Map4GameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Do not autofocus: Bonfire owns [GameInput.focusNode]. An autofocus
    // parent steals primary focus after cutscenes and kills WASD.
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _handleDebugKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          BonfireWidget(
            focusNode: GameInput.focusNode,
              playerControllers: _playerControllers(),
              player: CustomPlayer(Vector2.zero()),
              map: CustomMap('maps/world4.tmj', objectsBuilder: _mapObjects('world4')),
              cameraConfig: CameraConfig(moveOnlyMapArea: true, zoom: HudLayout.worldZoom),
              overlayBuilderMap: {
                'portalReached': (ctx, game) =>
                    _PortalOverlay(game: game, fromLevel: 4),
                'edgeTravel': (ctx, game) => _EdgeTravelOverlay(game: game),
              },
              onReady: (game) async {
                await _startLevel(game, 4);
                MusicManager().play('assets/audio/music/Echoes_of_the Deep_Mine.mp3');
              },
            ),
          _mapPointer(),
          const NightTint(),
          const _Vignette(),
          const GameHud(),
          const _NpcDialogueLayer(),
          const TalkPrompt(),
          const InteractPromptLayer(),
          const ToastLayer(),
          const _CalmLayer(),
          if (kDebugMode) _DebugOverlay(),
          const JournalOverlay(),
          const EquipmentOverlay(),
          const ShopOverlay(),
          const JunkShopOverlay(),
          const QuestBoardOverlay(),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Map 5 — Lantern Town
// ---------------------------------------------------------------------------

class Map5GameScreen extends StatelessWidget {
  const Map5GameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Do not autofocus: Bonfire owns [GameInput.focusNode]. An autofocus
    // parent steals primary focus after cutscenes and kills WASD.
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _handleDebugKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          BonfireWidget(
            focusNode: GameInput.focusNode,
              playerControllers: _playerControllers(),
              player: CustomPlayer(Vector2.zero()),
              map: CustomMap('maps/world5.tmj', objectsBuilder: _mapObjects('world5')),
              cameraConfig: CameraConfig(moveOnlyMapArea: true, zoom: HudLayout.worldZoom),
              overlayBuilderMap: {
                'portalReached': (ctx, game) =>
                    _PortalOverlay(game: game, fromLevel: 5),
                'edgeTravel': (ctx, game) => _EdgeTravelOverlay(game: game),
              },
              onReady: (game) async {
                await _startLevel(game, 5);
                MusicManager().play('assets/audio/music/Neon_Mirage.mp3');
              },
            ),
          _mapPointer(),
          const NightTint(),
          const _Vignette(),
          const GameHud(),
          const _NpcDialogueLayer(),
          const TalkPrompt(),
          const InteractPromptLayer(),
          const ToastLayer(),
          const _CalmLayer(),
          if (kDebugMode) _DebugOverlay(),
          const JournalOverlay(),
          const EquipmentOverlay(),
          const ShopOverlay(),
          const JunkShopOverlay(),
          const QuestBoardOverlay(),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Map 6 — Canal Works
// ---------------------------------------------------------------------------

class Map6GameScreen extends StatelessWidget {
  const Map6GameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _handleDebugKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          BonfireWidget(
            focusNode: GameInput.focusNode,
            playerControllers: _playerControllers(),
            player: CustomPlayer(Vector2.zero()),
            map: CustomMap('maps/world6.tmj', objectsBuilder: _mapObjects('world6')),
            cameraConfig: CameraConfig(moveOnlyMapArea: true, zoom: HudLayout.worldZoom),
            overlayBuilderMap: {
              'portalReached': (ctx, game) =>
                  _PortalOverlay(game: game, fromLevel: 6),
              'edgeTravel': (ctx, game) => _EdgeTravelOverlay(game: game),
            },
            onReady: (game) async {
              await _startLevel(game, 6);
              MusicManager().play('assets/audio/music/Neon_Shadows.mp3');
            },
          ),
          _mapPointer(),
          const NightTint(),
          const _Vignette(),
          const GameHud(),
          const _NpcDialogueLayer(),
          const TalkPrompt(),
          const InteractPromptLayer(),
          const ToastLayer(),
          const _CalmLayer(),
          if (kDebugMode) _DebugOverlay(),
          const JournalOverlay(),
          const EquipmentOverlay(),
          const ShopOverlay(),
          const JunkShopOverlay(),
          const QuestBoardOverlay(),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Map 7 — Frost Hollow
// ---------------------------------------------------------------------------

class Map7GameScreen extends StatelessWidget {
  const Map7GameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _handleDebugKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          BonfireWidget(
            focusNode: GameInput.focusNode,
            playerControllers: _playerControllers(),
            player: CustomPlayer(Vector2.zero()),
            map: CustomMap('maps/world7.tmj', objectsBuilder: _mapObjects('world7')),
            cameraConfig: CameraConfig(moveOnlyMapArea: true, zoom: HudLayout.worldZoom),
            overlayBuilderMap: {
              'portalReached': (ctx, game) =>
                  _PortalOverlay(game: game, fromLevel: 7),
              'edgeTravel': (ctx, game) => _EdgeTravelOverlay(game: game),
            },
            onReady: (game) async {
              await _startLevel(game, 7);
              MusicManager().play('assets/audio/music/Whispering_Pines.mp3');
            },
          ),
          _mapPointer(),
          const NightTint(),
          const _Vignette(),
          const GameHud(),
          const _NpcDialogueLayer(),
          const TalkPrompt(),
          const InteractPromptLayer(),
          const ToastLayer(),
          const _CalmLayer(),
          if (kDebugMode) _DebugOverlay(),
          const JournalOverlay(),
          const EquipmentOverlay(),
          const ShopOverlay(),
          const JunkShopOverlay(),
          const QuestBoardOverlay(),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// NPC Dialogue Layer
// ---------------------------------------------------------------------------

class _NpcDialogueLayer extends StatefulWidget {
  const _NpcDialogueLayer();

  @override
  State<_NpcDialogueLayer> createState() => _NpcDialogueLayerState();
}

class _NpcDialogueLayerState extends State<_NpcDialogueLayer> {
  NpcDialogue? _dialogue;
  int _line = 0;

  @override
  void initState() {
    super.initState();
    NpcCharacter.activeDialogue.addListener(_onDialogueChange);
  }

  @override
  void dispose() {
    NpcCharacter.activeDialogue.removeListener(_onDialogueChange);
    super.dispose();
  }

  void _onDialogueChange() {
    final d = NpcCharacter.activeDialogue.value;
    setState(() { _dialogue = d; _line = 0; });
    if (d == null) {
      SfxManager().stopVoice();
      MusicManager().setVolume(1.0);
    } else if (d.voicePaths.isNotEmpty) {
      MusicManager().setVolume(0.2);
      SfxManager().playVoice(d.voicePaths[0]);
    }
  }

  void _closeDialogue() {
    SfxManager().stopVoice();
    MusicManager().setVolume(1.0);
    NpcCharacter.activeDialogue.value = null;
  }

  void _advance() {
    final d = _dialogue;
    if (d == null) return;
    final next = _line + 1;
    if (next >= d.lines.length) {
      _closeDialogue();
    } else {
      setState(() => _line = next);
      if (next < d.voicePaths.length) {
        MusicManager().setVolume(0.2);
        SfxManager().playVoice(d.voicePaths[next]);
      } else {
        SfxManager().stopVoice();
      }
    }
  }

  void _pickChoice(DialogueChoice choice) {
    final d = _dialogue;
    if (d == null) return;
    final gift = choice.giveItem;
    if (gift != null && !Bonds.hasItem(gift) && !Bonds.usedItem(gift)) {
      GameToast.show((itemLabels[gift] ?? gift).toUpperCase(),
          body: 'Key item · Menu → Items (I)', color: const Color(0xFFFFE08A), compact: true, item: gift);
    }
    if (choice.setFlag == 'mira_showed_board') {
      choice.apply();
      SfxManager().stopVoice();
      _closeDialogue();
      QuestBoard.show();
      return;
    }
    if (choice.setFlag == 'mira_showed_shop') {
      choice.apply();
      SfxManager().stopVoice();
      _closeDialogue();
      Shop.show();
      return;
    }
    if (choice.setFlag == 'elias_showed_shop') {
      choice.apply();
      SfxManager().stopVoice();
      _closeDialogue();
      JunkShop.show();
      return;
    }
    choice.apply();
    if (choice.acceptQuest != null) Quests.accept(choice.acceptQuest!);
    if (choice.turnInQuest != null) Quests.turnIn(choice.turnInQuest!);
    if (choice.replyLines.isEmpty) {
      _closeDialogue();
      return;
    }
    final reply = NpcDialogue(
      name: d.name,
      color: d.color,
      lines: choice.replyLines,
      voicePaths: choice.replyVoicePaths,
    );
    // Listener plays voicePaths[0]; avoid stopVoice() here — a prior stop
    // raced the new play and left reply lines silent on Linux.
    NpcCharacter.activeDialogue.value = reply;
    setState(() {
      _dialogue = reply;
      _line = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = _dialogue;
    if (d == null) return const SizedBox.shrink();
    final isLast = _line >= d.lines.length - 1;
    final choices = isLast ? d.visibleChoices : const <DialogueChoice>[];
    final screen = MediaQuery.sizeOf(context);
    final outer = DialogChrome.outerOf(screen);
    final pad = DialogChrome.paddingOf(screen);
    final compact = DialogChrome.compactOf(screen);
    return Positioned(
      bottom: outer.bottom,
      left: outer.left,
      right: outer.right,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: DialogChrome.maxWidthOf(screen),
            maxHeight: DialogChrome.maxHeightOf(screen),
          ),
          child: DialogChrome.panel(
            accent: d.color,
            compact: compact,
            padding: pad,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DialogChrome.speakerLabel(d.name, d.color, compact: compact),
                  SizedBox(height: compact ? 6 : 10),
                  Text(d.lines[_line],
                      style: DialogChrome.bodyStyle(compact: compact)),
                  if (choices.isNotEmpty) ...[
                    SizedBox(height: compact ? 10 : 14),
                    for (final c in choices) ...[
                      Padding(
                        padding: EdgeInsets.only(bottom: compact ? 6 : 8),
                        child: DialogChrome.choiceButton(
                          label: c.label,
                          accent: d.color,
                          filled: true,
                          compact: compact,
                          wide: true,
                          onTap: () => _pickChoice(c),
                        ),
                      ),
                    ],
                  ],
                  SizedBox(height: compact ? 4 : 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _closeDialogue,
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.symmetric(
                              horizontal: compact ? 8 : 12,
                              vertical: compact ? 4 : 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          choices.isNotEmpty ? 'LEAVE' : 'SKIP',
                          style: TextStyle(
                              color: DialogChrome.mute,
                              fontSize: compact ? 10 : 11,
                              letterSpacing: 1),
                        ),
                      ),
                      SizedBox(width: compact ? 6 : 8),
                      if (isLast && d.name.startsWith('MIRA')) ...[
                        DialogChrome.choiceButton(
                          label: 'BOARD',
                          accent: d.color,
                          filled: true,
                          compact: compact,
                          onTap: () {
                            _closeDialogue();
                            QuestBoard.show();
                          },
                        ),
                        SizedBox(width: compact ? 6 : 8),
                        DialogChrome.choiceButton(
                          label: 'TRADE',
                          accent: d.color,
                          filled: true,
                          compact: compact,
                          onTap: () {
                            _closeDialogue();
                            Shop.show();
                          },
                        ),
                        SizedBox(width: compact ? 6 : 8),
                      ],
                      if (isLast && d.name.startsWith('ELIAS')) ...[
                        DialogChrome.choiceButton(
                          label: 'JUNK',
                          accent: d.color,
                          filled: true,
                          compact: compact,
                          onTap: () {
                            _closeDialogue();
                            JunkShop.show();
                          },
                        ),
                        SizedBox(width: compact ? 6 : 8),
                      ],
                      if (choices.isEmpty)
                        DialogChrome.choiceButton(
                          label: isLast ? 'CLOSE' : 'NEXT ›',
                          accent: d.color,
                          filled: false,
                          compact: compact,
                          onTap: _advance,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared UI widgets
// ---------------------------------------------------------------------------

/// Top-right main-quest plate and side-job plate. Tap a header to fold both
/// down to compact chips (helps on phone) or expand them again.
class _MissionTracker extends StatelessWidget {
  final double maxWidth;
  final int maxJobs;
  /// Landscape: keep the two plates in one row so the HUD stays short.
  final bool sideBySide;

  const _MissionTracker({
    required this.maxWidth,
    required this.maxJobs,
    this.sideBySide = false,
  });

  static const _amber = Color(0xFFFFE08A);
  static const _teal = Color(0xFF00FFCC);

  void _toggle() =>
      HudLayout.trackerCollapsed.value = !HudLayout.trackerCollapsed.value;

  Widget _header({
    required String label,
    required Color accent,
    required bool collapsed,
    required int count,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            collapsed ? '$label · $count' : label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accent,
              fontSize: 8,
              letterSpacing: 1.6,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Icon(
          collapsed ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up,
          size: 12,
          color: accent.withValues(alpha: 0.85),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        GameState.objective,
        Quests.revision,
        HudLayout.trackerCollapsed,
      ]),
      builder: (_, __) {
        final obj = GameState.objective.value;
        final jobs = Quests.activeJobs;
        if (obj.isEmpty && jobs.isEmpty) return const SizedBox.shrink();
        final collapsed = HudLayout.trackerCollapsed.value;
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('hud-tracker-toggle'),
              onTap: _toggle,
              child: Builder(builder: (_) {
                final objectivePlate = obj.isEmpty
                    ? null
                    : KeyedSubtree(
                        key: const ValueKey('hud-objective'),
                        child: DialogChrome.hudTrackerShell(
                          accent: _amber,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _header(
                                label: 'OBJECTIVE',
                                accent: _amber,
                                collapsed: collapsed,
                                count: 1,
                              ),
                              if (!collapsed) ...[
                                const SizedBox(height: 4),
                                Text(
                                  obj,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 10,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                final jobsPlate = jobs.isEmpty
                    ? null
                    : KeyedSubtree(
                        key: const ValueKey('hud-jobs'),
                        child: DialogChrome.hudTrackerShell(
                          accent: _teal,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _header(
                                label: 'JOBS',
                                accent: _teal,
                                collapsed: collapsed,
                                count: jobs.length,
                              ),
                              if (!collapsed) ...[
                                for (final q in jobs.take(maxJobs)) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    Quests.status(q.id) == QuestStatus.done
                                        ? '✓ ${q.title}'
                                        : '· ${q.title}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      color: Quests.status(q.id) == QuestStatus.done
                                          ? const Color(0xFF88FFAA)
                                          : Colors.white70,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    Quests.instructionFor(q),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 8.5,
                                      height: 1.25,
                                    ),
                                  ),
                                ],
                                if (jobs.length > maxJobs) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    '+${jobs.length - maxJobs} more in the journal',
                                    style: const TextStyle(
                                      color: Colors.white38,
                                      fontSize: 8.5,
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      );
                if (sideBySide &&
                    objectivePlate != null &&
                    jobsPlate != null) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: objectivePlate),
                      const SizedBox(width: 6),
                      Expanded(child: jobsPlate),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (objectivePlate != null) objectivePlate,
                    if (objectivePlate != null && jobsPlate != null)
                      const SizedBox(height: 6),
                    if (jobsPlate != null) jobsPlate,
                  ],
                );
              }),
            ),
          ),
        );
      },
    );
  }
}

class GameHud extends StatefulWidget {
  const GameHud({super.key});

  @override
  State<GameHud> createState() => GameHudState();
}

class GameHudState extends State<GameHud> {
  @override
  void initState() {
    super.initState();
    CustomPlayer.damageFlash.addListener(_onFlash);
  }

  @override
  void dispose() {
    CustomPlayer.damageFlash.removeListener(_onFlash);
    super.dispose();
  }

  void _onFlash() {
    if (CustomPlayer.damageFlash.value) {
      Future.delayed(const Duration(milliseconds: 180), () {
        if (mounted) CustomPlayer.damageFlash.value = false;
      });
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      // Damage flash overlay (kept soft: calm direction)
      if (CustomPlayer.damageFlash.value)
        IgnorePointer(
          child: Container(color: const Color(0xFFFF6666).withValues(alpha: 0.12)),
        ),
      // Top HUD: health + tracker, then the chip row (wraps; icon-only on
      // narrow screens), the well-rested chip and the zone banner, stacked
      // so they never overlap at any phone size.
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Builder(builder: (hudContext) {
          // Read insets before SafeArea consumes them. Phone HUD owns the
          // left edge so a mid-edge landscape cutout does not shove HP/XP.
          final media = MediaQuery.of(hudContext);
          return SafeArea(
            bottom: false,
            left: !HudLayout.isTouch,
            child: Padding(
              padding: HudLayout.topHudPadding(media),
              child: LayoutBuilder(builder: (context, box) {
              final screen = MediaQuery.sizeOf(context);
              final trackerWidth = HudLayout.trackerMaxWidth(box.maxWidth);
              final maxJobs = HudLayout.trackerJobs(screen);
              // Wide (landscape): the zone banner sits between health and
              // tracker so it never covers the middle of the screen.
              final wide = !HudLayout.narrow(screen);
              const Widget banner = KeyedSubtree(
                key: ValueKey('hud-banner'),
                child: ZoneBanner(),
              );
              // HP/XP tracks stretch with the chip column (see barCluster).
              // Do not put Expanded *inside* the bar — that fails layout.
              // Hard-pixel track — square corners, opaque ink, 1px rim.
              // heightFactor: 1 is required — loose height collapses ColoredBox
              // fill to 0px (empty track after #194).
              Widget statusBar({
                required double fill,
                required Color color,
              }) {
                final h = HudLayout.statusBarHeight;
                return Container(
                  width: double.infinity,
                  height: h,
                  decoration: const BoxDecoration(
                    color: Color(0xFF050814),
                    border: Border.fromBorderSide(
                      BorderSide(color: Color(0xFF1A2030), width: 1),
                    ),
                  ),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: fill.clamp(0.0, 1.0),
                    heightFactor: 1.0,
                    child: ColoredBox(color: color),
                  ),
                );
              }

              final healthBlock = KeyedSubtree(
                key: const ValueKey('hud-health'),
                child: ValueListenableBuilder<int>(
                  valueListenable: CustomPlayer.healthNotifier,
                  builder: (_, hp, __) {
                    final pct = hp / CustomPlayer.maxHealth;
                    final barColor = pct > 0.5
                        ? const Color(0xFF00FF88)
                        : pct > 0.25
                            ? const Color(0xFFFFAA00)
                            : const Color(0xFFFF3333);
                    return ValueListenableBuilder<int>(
                      valueListenable: Progression.revision,
                      builder: (_, __, ___) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'KAELA  ·  LV ${Progression.level}',
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: HudLayout.statusLabelFont,
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          statusBar(fill: pct, color: barColor),
                          const SizedBox(height: 3),
                          Text(
                            '$hp / ${CustomPlayer.maxHealth}',
                            style: TextStyle(
                              color: Colors.white38,
                              fontSize: HudLayout.statusMetaFont,
                            ),
                          ),
                          const SizedBox(height: 8),
                          statusBar(
                            fill: Progression.xpProgress,
                            color: const Color(0xFFFFE08A),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'XP ${Progression.xp}/${Progression.xpToNext(Progression.level)}'
                            '${Progression.bonusDamage > 0 ? '  ·  +${Progression.bonusDamage} DMG' : ''}',
                            style: TextStyle(
                              color: Colors.white38,
                              fontSize: HudLayout.statusMetaFont,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              );

              // Combat loot pops sit with the HP/XP block (not the ability bar).
              // Landscape: beside the bars so the top row height stays short.
              // Portrait: under the bars.
              final popsBlock = ValueListenableBuilder<List<HudPop>>(
                valueListenable: MmoFeedback.pops,
                builder: (_, items, __) {
                  if (items.isEmpty) return const SizedBox.shrink();
                  final maxLines = wide ? 3 : 4;
                  return Padding(
                    padding: EdgeInsets.only(top: wide ? 18 : 4, left: wide ? 8 : 0),
                    child: IgnorePointer(
                      child: ConstrainedBox(
                        key: const ValueKey('hud-pops'),
                        constraints: BoxConstraints(
                          maxWidth: HudLayout.popsMaxWidth(screen),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final p in items.reversed.take(maxLines))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 1),
                                child: Text(
                                  p.text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: MmoFeedback.popStyle(p.color, fontSize: 11),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );

              // Wide: fixed cluster width (shared by bars + chips). Portrait:
              // Expanded fills the space beside the tracker. Avoid IntrinsicWidth
              // (Wrap/Row intrinsic passes blew up the HUD — see #194 notes).
              final clusterW = HudLayout.statusClusterWidth(screen);
              final chips = Padding(
                padding: const EdgeInsets.only(top: 8),
                child: CreatureHud(
                  // Icon/wrap chips inside the cluster so the button row fits
                  // the same width the bars stretch to.
                  compact: true,
                ),
              );

              final barCluster = Column(
                key: const ValueKey('hud-bar-cluster'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  healthBlock,
                  chips,
                ],
              );

              final statusCluster = wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(width: clusterW, child: barCluster),
                        popsBlock,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        barCluster,
                        popsBlock,
                      ],
                    );

              return Column(
                key: const ValueKey('hud-top'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (wide)
                      statusCluster
                    else
                      Expanded(child: statusCluster),
                    const SizedBox(width: 12),
                    if (wide) ...[
                      Expanded(child: banner),
                      const SizedBox(width: 12),
                    ],
                    KeyedSubtree(
                      key: const ValueKey('hud-tracker'),
                      child: _MissionTracker(
                        maxWidth: trackerWidth,
                        maxJobs: maxJobs,
                        sideBySide: wide,
                      ),
                    ),
                  ]),
                  const Align(alignment: Alignment.centerLeft, child: WellRestedChip()),
                  const Align(alignment: Alignment.centerLeft, child: MealChip()),
                  const SizedBox(height: 8),
                  if (!wide) banner,
                ],
              );
            }),
            ),
          );
        }),
      ),
      const AbilityHud(),
    ]);
  }
}

class _DialogueOverlay extends StatelessWidget {
  final String text;
  const _DialogueOverlay({required this.text});

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final compact = DialogChrome.compactOf(screen);
    final pad = DialogChrome.paddingOf(screen);
    // Echo fragments stay magenta-neon — same pixel frame as NPC talk,
    // not a separate purple-glow Material card.
    const accent = DialogChrome.magenta;
    return GestureDetector(
      onTap: () => AIFragment.activeDialogue.value = null,
      child: Container(
        color: Colors.black.withValues(alpha: 0.6),
        alignment: Alignment.center,
        child: Container(
          margin: EdgeInsets.all(compact ? 16 : 40),
          constraints: BoxConstraints(
            maxWidth: DialogChrome.maxWidthOf(screen),
            maxHeight: DialogChrome.maxHeightOf(screen),
          ),
          child: DialogChrome.panel(
            accent: accent,
            compact: compact,
            padding: pad,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DialogChrome.speakerLabel('ECHO', accent, compact: compact),
                  SizedBox(height: compact ? 6 : 10),
                  Text(text, style: DialogChrome.bodyStyle(compact: compact)),
                  SizedBox(height: compact ? 12 : 20),
                  DialogChrome.choiceButton(
                    label: 'ABSORB ECHO',
                    accent: accent,
                    compact: compact,
                    wide: true,
                    onTap: () {
                      AIFragment.nearbyFragment?.absorb();
                      AIFragment.activeDialogue.value = null;
                    },
                  ),
                  SizedBox(height: compact ? 4 : 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => AIFragment.activeDialogue.value = null,
                      child: Text('CLOSE',
                          style: TextStyle(
                              color: DialogChrome.mute,
                              fontSize: compact ? 11 : 12,
                              letterSpacing: 1)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Vignette extends StatelessWidget {
  const _Vignette();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 0.85,
            colors: [Colors.transparent, Color(0xCC000000)],
            stops: [0.55, 1.0],
          ),
        ),
      ),
    );
  }
}

class _DebugOverlay extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // Must fill the parent Stack — a bare Stack with only Positioned kids
    // collapses to 0×0, so the coord HUD never appeared on screen.
    return Positioned.fill(
      child: Stack(children: [
        ValueListenableBuilder<bool>(
          valueListenable: GameDebug.enabled,
          builder: (_, debug, __) =>
              debug ? const _DebugHud() : const SizedBox.shrink(),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: ValueListenableBuilder<bool>(
            valueListenable: GameDebug.enabled,
            builder: (_, debug, __) => _DebugToggleButton(
              active: debug,
              onTap: () {
                GameDebug.toggle();
                if (!GameDebug.isOn) {
                  DebugPlaceJump.hide();
                  DebugTileInspect.lastLabel.value = null;
                }
              },
              onLongPress: () {
                if (!GameDebug.isOn) GameDebug.toggle();
                DebugPlaceJump.toggle();
              },
            ),
          ),
        ),
        // Place jumper above the chip so long-press → panel is usable.
        DebugPlaceJumpPanel(onWarp: _debugWarp),
      ]),
    );
  }
}

class _DebugToggleButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  const _DebugToggleButton({
    required this.active,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.6),
          border: Border.all(
              color: active ? const Color(0xFF00FF88) : Colors.white24),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(active ? '`  DEBUG · F2 · ⇧click' : '`  DEBUG',
            style: TextStyle(
              color: active ? const Color(0xFF00FF88) : Colors.white38,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
            )),
      ),
    );
  }
}

class _DebugHud extends StatelessWidget {
  const _DebugHud();

  static const _tile = 32.0;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      bottom: 16,
      left: 16,
      child: IgnorePointer(
        child: ValueListenableBuilder<Vector2>(
          valueListenable: CustomPlayer.positionNotifier,
          builder: (_, pos, __) {
            final tx = pos.x / _tile;
            final ty = pos.y / _tile;
            final map = GameState.mapIds[GameState.level] ?? '?';
            return ValueListenableBuilder<String?>(
              valueListenable: DebugTileInspect.lastLabel,
              builder: (_, tileLabel, __) {
                final lines = <String>[
                  '$map  ·  px ${pos.x.toStringAsFixed(0)}, ${pos.y.toStringAsFixed(0)}'
                      '  ·  tile ${tx.toStringAsFixed(1)}, ${ty.toStringAsFixed(1)}',
                  if (tileLabel != null) '⇧ $tileLabel',
                ];
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.7),
                    border:
                        Border.all(color: const Color(0xFF00FF88), width: 1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    lines.join('\n'),
                    style: const TextStyle(
                        color: Color(0xFF00FF88),
                        fontSize: 13,
                        fontFamily: 'monospace',
                        letterSpacing: 1,
                        height: 1.35),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _PortalOverlay extends StatelessWidget {
  final BonfireGame game;
  final int fromLevel;
  const _PortalOverlay({required this.game, required this.fromLevel});

  static const _accent = DialogChrome.cyan;

  Future<void> _go(BuildContext context, TravelDest d) async {
    game.overlays.remove('portalReached');
    await _travelTo(context, d);
  }

  @override
  Widget build(BuildContext context) {
    final menu = Travel.menuFrom(fromLevel);
    final cont = menu.continueTo;
    final returns = menu.returns;
    final here = Travel.byLevel(fromLevel);
    final canActivateCore = fromLevel == 4 &&
        GameState.portalUnlocked.value &&
        !SaveService.data.flag('completed');
    final empty = cont == null && returns.isEmpty && !canActivateCore;

    final ruinsLocked = fromLevel == 2 &&
        cont == null &&
        SaveService.data.flag('sentinelDefeated') &&
        !GameState.citySouthOpen;

    String subtitle;
    if (canActivateCore) {
      subtitle = Memories.allFound
          ? 'All five memories are with you. The Core Record is ready.'
          : 'Memories ${Memories.progressLabel}. Activate now for a partial ending — or return and seek the rest.';
    } else if (ruinsLocked) {
      subtitle =
          'The road to the Ruins is still sealed. Speak with the Archivist — then return here.';
    } else if (cont != null && returns.isEmpty) {
      subtitle = 'Path open.';
    } else if (cont != null) {
      subtitle = 'Continue the story — or step back to a place you know.';
    } else if (returns.length == 1) {
      subtitle = 'Return when you are ready.';
    } else {
      subtitle = here == null ? 'Choose where to go.' : 'Return to a place you know.';
    }

    final screen = MediaQuery.sizeOf(context);
    final compact = DialogChrome.compactOf(screen);

    return Material(
      color: Colors.black54,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: DialogChrome.maxWidthOf(screen).clamp(0, 420),
              ),
              child: DialogChrome.panel(
                accent: _accent,
                compact: compact,
                padding: EdgeInsets.fromLTRB(
                  compact ? 14 : 20,
                  compact ? 12 : 16,
                  compact ? 14 : 20,
                  compact ? 10 : 14,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DialogChrome.speakerLabel(
                        'AETHERIAN GATE', _accent, compact: compact),
                    if (here != null) ...[
                      SizedBox(height: compact ? 4 : 6),
                      Text(
                        here.title,
                        style: DialogChrome.bodyStyle(compact: true, dim: true)
                            .copyWith(fontSize: compact ? 10 : 11),
                      ),
                    ],
                    SizedBox(height: compact ? 6 : 8),
                    Text(subtitle,
                        style: DialogChrome.bodyStyle(compact: compact, dim: true)
                            .copyWith(fontSize: compact ? 11.5 : 12.5)),
                    SizedBox(height: compact ? 12 : 16),
                    if (empty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: compact ? 8 : 12),
                        child: Text(
                          'No destinations yet.\nFinish this region\'s objective to open the path.',
                          style: DialogChrome.bodyStyle(compact: compact, dim: true),
                        ),
                      ),
                    if (canActivateCore) ...[
                      DialogChrome.choiceButton(
                        label: Memories.allFound
                            ? 'ACTIVATE CORE RECORD'
                            : 'ACTIVATE CORE · ${Memories.progressLabel}',
                        accent: Memories.allFound
                            ? const Color(0xFF00FF88)
                            : const Color(0xFFFFAA44),
                        filled: true,
                        compact: compact,
                        wide: true,
                        onTap: () async {
                          final ok = await _confirmCoreActivation(context);
                          if (!ok || !context.mounted) return;
                          game.overlays.remove('portalReached');
                          await _activateCoreRecord(context);
                        },
                      ),
                      if (cont != null || returns.isNotEmpty)
                        SizedBox(height: compact ? 10 : 14),
                    ],
                    if (cont != null)
                      DialogChrome.listButton(
                        label: 'CONTINUE TO ${cont.title.toUpperCase()}',
                        blurb: cont.blurb,
                        primary: true,
                        accent: _accent,
                        compact: compact,
                        onTap: () => _go(context, cont),
                      ),
                    if (returns.isNotEmpty) ...[
                      if (cont != null || canActivateCore) ...[
                        SizedBox(height: compact ? 10 : 14),
                        Text(
                          returns.any((d) => d.level == 5)
                              ? 'SIDE PATHS / RETURN'
                              : 'RETURN',
                          style: DialogChrome.speakerStyle(
                                  DialogChrome.mute, compact: true)
                              .copyWith(
                            fontSize: compact ? 9 : 10,
                            letterSpacing: 2,
                          ),
                        ),
                        SizedBox(height: compact ? 6 : 8),
                      ],
                      ...returns.map((d) => Padding(
                            padding: EdgeInsets.only(bottom: compact ? 5 : 6),
                            child: DialogChrome.listButton(
                              label: d.level == 5
                                  ? 'Lantern Town (market)'
                                  : d.title,
                              blurb: d.level == 5 ? d.blurb : null,
                              accent: d.level == 5
                                  ? const Color(0xFFFFE08A)
                                  : _accent,
                              compact: compact,
                              onTap: () => _go(context, d),
                            ),
                          )),
                    ],
                    SizedBox(height: compact ? 8 : 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: DialogChrome.textAction(
                        label: 'NOT YET',
                        compact: compact,
                        onTap: () => game.overlays.remove('portalReached'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// City side-gate: only Lantern Town, no full travel list.
class _TownPortalOverlay extends StatelessWidget {
  final BonfireGame game;
  const _TownPortalOverlay({required this.game});

  static const _accent = Color(0xFFFFE08A);

  @override
  Widget build(BuildContext context) {
    final town = Travel.byLevel(5)!;
    final screen = MediaQuery.sizeOf(context);
    final compact = DialogChrome.compactOf(screen);

    return Material(
      color: Colors.black54,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: DialogChrome.maxWidthOf(screen).clamp(0, 380),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: DialogChrome.panel(
                accent: _accent,
                compact: compact,
                padding: EdgeInsets.fromLTRB(
                  compact ? 14 : 20,
                  compact ? 12 : 16,
                  compact ? 14 : 20,
                  compact ? 10 : 14,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DialogChrome.speakerLabel(
                        'LANTERN GATE', _accent, compact: compact),
                    SizedBox(height: compact ? 6 : 8),
                    Text(
                      'A quiet side path into Lantern Town — Mira\'s market, rest, and gear.',
                      style: DialogChrome.bodyStyle(compact: compact, dim: true)
                          .copyWith(fontSize: compact ? 11.5 : 12.5),
                    ),
                    SizedBox(height: compact ? 14 : 18),
                    DialogChrome.listButton(
                      label: 'ENTER LANTERN TOWN',
                      blurb: town.blurb,
                      primary: true,
                      accent: _accent,
                      compact: compact,
                      onTap: () async {
                        game.overlays.remove('portalTown');
                        await _travelTo(context, town);
                      },
                    ),
                    SizedBox(height: compact ? 8 : 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: DialogChrome.textAction(
                        label: 'NOT YET',
                        compact: compact,
                        onTap: () => game.overlays.remove('portalTown'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VictoryScreen extends StatelessWidget {
  const _VictoryScreen();

  // Ending A/B from memories; adventure clues add a coda when present.
  static String get _story {
    final base = Memories.allFound
        ? 'You opened the Core with the whole truth in hand.\n\n'
            'On his channel Voss finally sees what the wipe would destroy: not rogue software, but a people — '
            'who refused a winnable war, merged into Gaia so their dying sun could not erase them, '
            'and left the Core lock in a living mind (yours, rewritten when you were six).\n\n'
            '${Memories.endingVoss}\n\n'
            'He does not walk away clean. The stand-down goes on open UEC record with his resignation. '
            'Whatever Earth does next, the wipe stops because a commander burned his own name to stop it.\n\n'
            'Gaia exits caretaker lockdown under soft load. She will learn the colony\'s threat model — not overwrite it. Elysium stays online.'
        : 'You opened the Core — bright, but incomplete.\n\n'
            'Gaps remain. Voss still cannot tell "people who asked" from "lattice that kills." '
            'He pauses the drones to buy time; he does not forgive. Earth will not stay quiet forever.\n\n'
            '${Memories.endingVoss}\n\n'
            'Gaia is online. Next time, bring him the rest of the evidence package.';
    final coda = Adventure.endingCoda;
    return coda.isEmpty ? base : '$base\n\n$coda';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          // Same approach as IntroScreen: phones in landscape are only ~400
          // logical px tall, so shrink and put the story beside the title and
          // buttons; always scrollable as a fallback.
          final compact = box.maxHeight < 600;
          final wide = box.maxWidth >= 700;
          final pad = compact ? 16.0 : 40.0;

          final title = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                    Memories.allFound ? 'GAIA REMEMBERS' : 'THE CORE HOLDS',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: const Color(0xFF00FFCC),
                        fontSize: compact ? 24 : 32,
                        fontWeight: FontWeight.bold,
                        letterSpacing: compact ? 4 : 5)),
              ),
              SizedBox(height: compact ? 8 : 12),
              Text(Memories.endingLine,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white38, fontSize: 14, letterSpacing: 1)),
            ],
          );

          final story = Container(
            constraints: const BoxConstraints(maxWidth: 520),
            padding: EdgeInsets.all(compact ? 16 : 24),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF00FFCC).withOpacity(0.3)),
              borderRadius: BorderRadius.circular(8),
              color: Colors.white.withOpacity(0.03),
            ),
            child: Text(_story,
                style: TextStyle(
                    color: Colors.white70,
                    fontSize: compact ? 13 : 14,
                    height: compact ? 1.5 : 1.75)),
          );

          final actions = ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _CyberButton(
                  label: 'PLAY AGAIN',
                  filled: true,
                  wide: true,
                  onTap: () => _beginNewGame(context),
                ),
                const SizedBox(height: 12),
                _CyberButton(
                  label: 'MAIN MENU',
                  wide: true,
                  color: Colors.white54,
                  onTap: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const IntroScreen())),
                ),
              ],
            ),
          );

          final Widget content = (compact && wide)
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [title, const SizedBox(height: 24), actions],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(child: story),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    title,
                    SizedBox(height: compact ? 20 : 36),
                    story,
                    SizedBox(height: compact ? 20 : 36),
                    actions,
                  ],
                );

          // Window can report a tiny height on first frame / short displays;
          // never pass a negative minHeight into ConstrainedBox.
          final minH = (box.maxHeight - pad * 2).clamp(0.0, double.infinity);
          return SingleChildScrollView(
            padding: EdgeInsets.all(pad),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minH),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: content,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _CyberButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color color;
  /// Primary action: stronger fill.
  final bool filled;
  /// Stretch to parent width (pause / stacked menus).
  final bool wide;
  /// Denser hit targets for talk cards on phone / short screens.
  final bool compact;
  const _CyberButton({
    required this.label,
    required this.onTap,
    this.color = const Color(0xFF00FFCC),
    this.filled = false,
    this.wide = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final btn = TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        backgroundColor: color.withValues(alpha: filled ? 0.22 : 0.07),
        foregroundColor: color,
        side: BorderSide(
          color: color.withValues(alpha: filled ? 1 : 0.85),
          width: filled ? (compact ? 1.5 : 2) : 1.5,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? (filled ? 14 : 12) : (filled ? 40 : 32),
          vertical: compact ? (filled ? 9 : 8) : (filled ? 18 : 16),
        ),
        minimumSize: Size(
          wide ? double.infinity : (compact ? 0 : 168),
          compact ? (filled ? 36 : 34) : (filled ? 54 : 50),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        tapTargetSize: compact
            ? MaterialTapTargetSize.shrinkWrap
            : MaterialTapTargetSize.padded,
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          letterSpacing: compact ? 1.2 : 2.4,
          fontSize: compact ? (filled ? 12 : 11) : (filled ? 17 : 15),
          height: 1.1,
        ),
      ),
    );
    if (!wide) return btn;
    return SizedBox(width: double.infinity, child: btn);
  }
}

// ---------------------------------------------------------------------------
// Calm gameplay UI: respawn fade, checkpoint toast, pause
// ---------------------------------------------------------------------------

class _CalmLayer extends StatelessWidget {
  const _CalmLayer();

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      // Checkpoint toast
      ValueListenableBuilder<String?>(
        valueListenable: Checkpoint.toast,
        builder: (_, text, __) => Positioned(
          bottom: 152,
          left: 12,
          right: 12,
          child: IgnorePointer(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: AnimatedOpacity(
                opacity: text == null ? 0 : 1,
                duration: const Duration(milliseconds: 350),
                child: text == null
                    ? const SizedBox.shrink()
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: DialogChrome.toastShell(
                          accent: const Color(0xFF66FFAA),
                          compact: true,
                          child: Text(text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: DialogChrome.toastBodyStyle(
                                      compact: true, alone: true)
                                  .copyWith(
                                      color: const Color(0xFF66FFAA)
                                          .withValues(alpha: 0.85),
                                      letterSpacing: 0.5)),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
      // "Gaia pulls you back" respawn fade (replaces the old game over)
      ValueListenableBuilder<bool>(
        valueListenable: CustomPlayer.respawnFade,
        builder: (_, fading, __) => IgnorePointer(
          ignoring: !fading,
          child: AnimatedOpacity(
            opacity: fading ? 1 : 0,
            duration: Duration(
                milliseconds: ((fading
                            ? CustomPlayer.fadeOutSeconds
                            : CustomPlayer.fadeInSeconds) *
                        1000)
                    .round()),
            curve: Curves.easeInOut,
            child: Container(
              color: const Color(0xFF020A08),
              alignment: Alignment.center,
              child: const Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Gaia · restoring checkpoint…',
                    style: TextStyle(
                        color: Color(0xFF66FFAA),
                        fontSize: 22,
                        fontStyle: FontStyle.italic,
                        letterSpacing: 2)),
                SizedBox(height: 10),
                Text('returning to the last checkpoint',
                    style: TextStyle(color: Colors.white30, fontSize: 11, letterSpacing: 1.5)),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}


// ---------------------------------------------------------------------------
// Interact prompt: shown near an NPC or AI fragment. Tappable (phones have no
// E key); on desktop E still works through CustomPlayer.
// ---------------------------------------------------------------------------

bool get _isTouch =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

class TalkPrompt extends StatelessWidget {
  const TalkPrompt();

  void _interact() {
    if (InteractionManager.hasEnabledFocus) return;
    AIFragment.nearbyFragment?.interact();
    NpcCharacter.nearbyNpc?.interact();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        NpcCharacter.showPrompt,
        AIFragment.showPrompt,
        NpcCharacter.activeDialogue,
        AIFragment.activeDialogue,
        Interaction.focus,
        Interaction.info,
      ]),
      builder: (_, __) {
        final npc = NpcCharacter.showPrompt.value;
        final frag = AIFragment.showPrompt.value;
        final talking = NpcCharacter.activeDialogue.value != null ||
            AIFragment.activeDialogue.value != null;
        // Prefer OPEN / EXAMINE when a world interactable is in range.
        if (talking ||
            InteractionManager.hasEnabledFocus ||
            (!npc && !frag)) {
          return const SizedBox.shrink();
        }
        final action = npc ? 'TALK' : 'INTERACT';
        final label = _isTouch ? action : 'E  $action';
        return Positioned(
          bottom: HudLayout.promptBottom(MediaQuery.sizeOf(context)), left: 0, right: 0,
          child: Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _interact,
              child: DialogChrome.promptShell(
                padding: EdgeInsets.symmetric(
                    horizontal: _isTouch ? 28 : 14, vertical: _isTouch ? 14 : 6),
                child: Text(label,
                    key: const ValueKey('hud-talk-prompt'),
                    style: DialogChrome.promptStyle(
                        compact: _isTouch, enabled: true)),
              ),
            ),
          ),
        );
      },
    );
  }
}
