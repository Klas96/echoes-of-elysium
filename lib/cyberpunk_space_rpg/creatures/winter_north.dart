/// Frost Hollow, north of the Whispering Woods.
///
/// Opens when every existing befriendable woods animal is a friend. Uses the
/// same [Bonds] / [creatureOrder] set as the friendship-stone ring — no new
/// friendship system.
///
/// Befriendable set (all required):
/// glowmoth, vinefox, stoneturtle, puffcap, brookling, hushdeer.
library;

import 'bonds.dart';
import 'creature_species.dart';

class WinterNorth {
  WinterNorth._();

  static const lockedTitle = 'FROST GATE';
  static const lockedBody =
      'The north pines stay shut until every woods animal is a friend.';
  static const openedToast = 'The frost gate thaws. Frost Hollow is open.';

  /// Creature ids that must all be befriended (existing roster).
  static List<String> get requiredFriends => List<String>.unmodifiable(creatureOrder);

  static bool get isOpen =>
      creatureOrder.isNotEmpty && creatureOrder.every(Bonds.isBefriended);

  static int get friendsMade => Bonds.befriendedCount;
  static int get friendsNeeded => creatureOrder.length;
}
