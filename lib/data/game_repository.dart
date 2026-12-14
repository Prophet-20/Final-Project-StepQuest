import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

String utcDay(DateTime now) => now.toUtc().toIso8601String().substring(0, 10);
const avatars = ['Ranger', 'Mage', 'Knight'];
String? validateName(String value) {
  final n = value.trim().runes.length;
  return n < 2 || n > 20 ? 'Use 2–20 characters.' : null;
}

class GameState {
  final Map<String, dynamic> data;
  final bool cached;
  final String? connectionError;
  GameState(this.data, {this.cached = false, this.connectionError});
  String get name => data['name'] as String? ?? 'New adventurer';
  String get avatar => data['avatar'] as String? ?? 'Ranger';
  int get energy => (data['energy'] as num?)?.toInt() ?? 0;
  int get xp => (data['xp'] as num?)?.toInt() ?? 0;
  int get level => (data['level'] as num?)?.toInt() ?? 1 + xp ~/ 100;
  int get attack => (data['attack'] as num?)?.toInt() ?? level;
  int get runes => (data['runes'] as num?)?.toInt() ?? 0;
  int get steps => (data['steps'] as num?)?.toInt() ?? 0;
  bool get hasCharacter => data['name'] != null;
  Map<String, dynamic>? get guild =>
      (data['guild'] as Map?)?.cast<String, dynamic>();
  Map<String, dynamic>? get lastReceipt =>
      (data['lastReceipt'] as Map?)?.cast<String, dynamic>();
}

abstract class GameRepository extends ChangeNotifier {
  GameState get state;
  bool get isDemo;
  String get uid;
  Future<Map<String, dynamic>> command(
    String action,
    Map<String, dynamic> args,
    String requestId,
  );
  Future<void> signOut();
}

/// Explicit simulator. It is never used as authority for a Firebase account.
class DemoRepository extends GameRepository {
  static const storageKey = 'stepquest.demo.v1';
  final SharedPreferences prefs;
  final DateTime Function() now;
  late Map<String, dynamic> _data;
  Future<void> _tail = Future.value();
  DemoRepository(this.prefs, {DateTime Function()? clock})
    : now = clock ?? DateTime.now {
    final saved = prefs.getString(storageKey);
    _data = saved == null
        ? _empty()
        : jsonDecode(saved) as Map<String, dynamic>;
  }
  Map<String, dynamic> _empty() => {
    'energy': 0,
    'xp': 0,
    'runes': 0,
    'steps': 0,
    'receipts': <String, dynamic>{},
    'day': utcDay(now()),
  };
  @override
  bool get isDemo => true;
  @override
  String get uid => 'demo-mohamed';
  @override
  GameState get state => GameState(_data);
  @override
  Future<void> signOut() async {}

  @override
  Future<Map<String, dynamic>> command(
    String action,
    Map<String, dynamic> args,
    String requestId,
  ) {
    final result = _tail.then((_) => _apply(action, args, requestId));
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<Map<String, dynamic>> _apply(
    String action,
    Map<String, dynamic> args,
    String id,
  ) async {
    final next = jsonDecode(jsonEncode(_data)) as Map<String, dynamic>;
    final receipts = next['receipts'] as Map<String, dynamic>;
    if (receipts.containsKey(id)) {
      final old = (receipts[id] as Map).cast<String, dynamic>();
      if (old['action'] != action ||
          jsonEncode(old['args']) != jsonEncode(args)) {
        throw StateError(
          'A request ID cannot be reused for a different action.',
        );
      }
      return old;
    }
    final today = utcDay(now());
    if (next['day'] != today) {
      next.addAll({
        'day': today,
        'steps': 0,
        'questClaimed': false,
        'guildPointDay': null,
      });
    }
    String message;
    switch (action) {
      case 'character':
        final name = (args['name'] as String? ?? '').trim();
        if (validateName(name) != null || !avatars.contains(args['avatar'])) {
          throw StateError(
            'Enter a name with 2–20 characters and choose an avatar.',
          );
        }
        next.addAll({'name': name, 'avatar': args['avatar']});
        message = 'Character saved.';
      case 'stepsFixture':
        final amount = args['amount'];
        if (amount != 500) {
          throw StateError('Only the labeled 500-step fixture is supported.');
        }
        next['steps'] = (next['steps'] as int) + 500;
        next['energy'] = (next['energy'] as int) + 500;
        message = 'Simulated 500 steps credited.';
      case 'encounter':
        if (next['name'] == null) {
          throw StateError('Create your character first.');
        }
        if (args.isNotEmpty) {
          throw StateError(
            'Rewards are selected by the server, never the client.',
          );
        }
        if ((next['energy'] as int) < 500) {
          throw StateError('You need 500 available steps.');
        }
        next['energy'] = (next['energy'] as int) - 500;
        next['xp'] = (next['xp'] as int) + 10;
        next['runes'] = (next['runes'] as int) + 1;
        message = 'Gatekeeper cleared! +10 XP · +1 rune · −500 energy.';
      case 'claimDemoQuest':
        if ((next['steps'] as int) < 1000) {
          throw StateError('Reach 1,000 simulated steps first.');
        }
        if (next['questClaimed'] == true) {
          throw StateError('Today’s quest is already claimed.');
        }
        next['questClaimed'] = true;
        next['questGuildId'] = (next['guild'] as Map?)?['id'];
        next['xp'] = (next['xp'] as int) + 20;
        message =
            'Demo quest claimed: +20 XP. Guild contribution is now available.';
      case 'createGuild':
      case 'joinGuild':
        if (next['name'] == null) {
          throw StateError('Create your character first.');
        }
        if (next['guild'] != null) {
          throw StateError('Leave your current guild first.');
        }
        if (action == 'joinGuild' && args['code'] != 'DEMO42') {
          throw StateError('For the simulator, use invitation DEMO42.');
        }
        final name = action == 'createGuild'
            ? (args['name'] as String? ?? '').trim()
            : 'Dawnward Guild';
        if (validateName(name) != null) {
          throw StateError('Guild names use 2–20 characters.');
        }
        next['guild'] = {
          'id': 'demo-guild',
          'name': name,
          'inviteCode': 'DEMO42',
          'day': today,
          'members': {uid: next['name']},
          'scores': <String, dynamic>{},
          'rewarded': <String>[],
        };
        message = action == 'createGuild'
            ? 'Guild created. Demo invite: DEMO42.'
            : 'Joined the demo guild.';
      case 'leaveGuild':
        if (next['guild'] == null) throw StateError('You are not in a guild.');
        next['guild'] = null;
        message =
            'Left the guild. Your daily contribution limit still applies.';
      case 'guildFixture':
      case 'guildContribute':
        final guild = next['guild'] as Map<String, dynamic>?;
        if (guild == null) throw StateError('Join a guild first.');
        if (guild['day'] != today) {
          guild.addAll({
            'day': today,
            'scores': <String, dynamic>{},
            'rewarded': <String>[],
          });
        }
        final scores = guild['scores'] as Map<String, dynamic>;
        if (action == 'guildFixture') {
          for (final name in ['Ari', 'Kai', 'Nia', 'Sol']) {
            (guild['members'] as Map)[name] = '$name (simulated)';
            scores[name] = 1;
          }
          message = 'Four simulated members contributed one point each.';
        } else {
          if (next['questClaimed'] != true ||
              next['questGuildId'] != guild['id']) {
            throw StateError(
              'Claim today’s walking quest while in this guild first.',
            );
          }
          if (next['guildPointDay'] == today) {
            throw StateError('You already contributed your one daily point.');
          }
          scores[uid] = 1;
          next['guildPointDay'] = today;
          message = 'Daily guild point confirmed.';
        }
        if (scores.length >= 5) {
          guild['rewarded'] = scores.keys.toList();
          if (scores.containsKey(uid)) {
            next['cosmetic'] = 'Dawnkeeper cloak · $today';
          }
        }
      default:
        throw StateError('Unsupported action.');
    }
    final receipt = <String, dynamic>{
      'id': id,
      'action': action,
      'args': args,
      'message': message,
      'at': now().toUtc().toIso8601String(),
    };
    receipts[id] = receipt;
    next['lastReceipt'] = receipt;
    if (!await prefs.setString(storageKey, jsonEncode(next))) {
      throw StateError('Could not save on this device. Try again.');
    }
    _data = next;
    notifyListeners();
    return receipt;
  }
}
