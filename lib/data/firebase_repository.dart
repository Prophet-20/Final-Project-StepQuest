import 'dart:async';

import '../services/app_services.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'game_repository.dart';

/// Adapts Blake's canonical Firestore schema to Mohamed's presentation model.
class FirebaseGameRepository extends GameRepository {
  final DocumentReference<Map<String, dynamic>> user;
  final List<StreamSubscription> subscriptions = [];
  final List<StreamSubscription> guildSubscriptions = [];
  StreamSubscription? daySub, questSub, receiptSub;
  String? receiptId;
  Timer? clock;
  Map<String, dynamic> profile = {},
      daily = {},
      quest = {},
      rune = {},
      guildDoc = {},
      members = {},
      scores = {};
  String? guildId, error, cosmetic;
  late String day;
  bool cached = true, closed = false;
  Map<String, dynamic>? latestReceipt;
  FirebaseGameRepository(this.user) {
    day = utcDay(DateTime.now());
    subscriptions.add(
      user.snapshots(includeMetadataChanges: true).listen((snap) {
        profile = snap.data() ?? {};
        cached = snap.metadata.isFromCache;
        error = null;
        final progress = (profile['progression'] as Map?) ?? {};
        final nextReceipt = progress['receipt'] as String?;
        if (nextReceipt != receiptId) {
          receiptId = nextReceipt;
          receiptSub?.cancel();
          if (nextReceipt != null) {
            receiptSub = user
                .collection('receipts')
                .doc(nextReceipt)
                .snapshots()
                .listen((receipt) {
                  if (closed || receiptId != nextReceipt || !receipt.exists) {
                    return;
                  }
                  latestReceipt = {
                    'id': receipt.id,
                    ...receipt.data()!,
                    'message': receipt.get('status') == 'awarded'
                        ? 'Confirmed reward: +${receipt.data()?['xpAward'] ?? 0} XP, +${receipt.data()?['runesAwarded'] ?? 0} runes.'
                        : 'Server result: ${receipt.get('status')}',
                  };
                  notifyListeners();
                }, onError: onError);
          }
        }
        final next = profile['guildId'] as String?;
        if (next != guildId) watchGuild(next);
        notifyListeners();
      }, onError: onError),
    );
    subscriptions.add(
      user.collection('inventory').snapshots().listen((snap) {
        rune = {};
        cosmetic = null;
        final items = snap.docs.toList()..sort((a, b) => a.id.compareTo(b.id));
        for (final item in items) {
          if (item.id == 'rune') rune = item.data();
          if (item.id.startsWith('guild-')) {
            cosmetic = 'Dawnkeeper cloak · ${item.id.substring(6)}';
          }
        }
        notifyListeners();
      }, onError: onError),
    );
    watchDay();
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      final next = utcDay(DateTime.now());
      if (day != next) {
        day = next;
        daily = {};
        quest = {};
        watchDay();
        if (guildId != null) watchGuild(guildId);
        notifyListeners();
      }
    });
  }
  void onError(Object e) {
    if (closed) return;
    error = 'Could not refresh your data. Reconnect and retry.';
    cached = true;
    notifyListeners();
  }

  void watchDay() {
    daySub?.cancel();
    questSub?.cancel();
    final watched = day;
    daySub = user.collection('days').doc(day).snapshots().listen((s) {
      if (day != watched || closed) return;
      daily = s.data() ?? {};
      notifyListeners();
    }, onError: onError);
    questSub = user.collection('quests').doc(day).snapshots().listen((s) {
      if (day != watched || closed) return;
      quest = s.data() ?? {};
      notifyListeners();
    }, onError: onError);
  }

  void watchGuild(String? id) {
    for (final sub in guildSubscriptions) {
      sub.cancel();
    }
    guildSubscriptions.clear();
    guildId = id;
    guildDoc = {};
    members = {};
    scores = {};
    if (id == null) return;
    final ref = user.firestore.collection('guilds').doc(id);
    final watchedDay = day;
    bool current() => !closed && guildId == id && day == watchedDay;
    guildSubscriptions.add(
      ref.snapshots().listen((s) {
        if (!current()) return;
        guildDoc = s.data() ?? {};
        notifyListeners();
      }, onError: onError),
    );
    guildSubscriptions.add(
      ref.collection('members').snapshots().listen((s) {
        if (!current()) return;
        members = {
          for (final m in s.docs) m.id: m.data()['displayName'] ?? 'Adventurer',
        };
        notifyListeners();
      }, onError: onError),
    );
    guildSubscriptions.add(
      ref.collection('scores').where('day', isEqualTo: day).snapshots().listen((
        s,
      ) {
        if (!current()) return;
        scores = {
          for (final row in s.docs)
            row.data()['uid'] as String: row.data()['points'] ?? 0,
        };
        notifyListeners();
      }, onError: onError),
    );
  }

  @override
  String get uid => user.id;
  @override
  bool get isDemo => false;
  @override
  GameState get state => GameState(
    {
      ...profile,
      'name': profile['displayName'],
      'avatar': switch (profile['avatar']) {
        'mage' => 'Mage',
        'knight' => 'Knight',
        _ => 'Ranger',
      },
      'runes': (profile['progression'] as Map?)?['runes'] ?? rune['count'] ?? 0,
      'steps': daily['steps'] ?? 0,
      'day': day,
      'quest': quest,
      'cosmetic': cosmetic,
      'lastReceipt': latestReceipt,
      'guild': guildId == null
          ? null
          : {
              ...guildDoc,
              'id': guildId,
              'day': day,
              'name': guildDoc['name'] ?? 'Your guild',
              'members': {
                for (final id in scores.keys)
                  id: members[id] ?? 'Former member',
                ...members,
              },
              'scores': scores,
            },
    },
    cached: cached,
    connectionError: error,
  );
  // Anonymous installation identity is retained when leaving the adventure.
  @override
  Future<void> signOut() async {}
  @override
  Future<Map<String, dynamic>> command(
    String action,
    Map<String, dynamic> args,
    String requestId,
  ) async {
    if (action == 'character') {
      final name = (args['name'] as String? ?? '').trim();
      if (validateName(name) != null || !avatars.contains(args['avatar'])) {
        throw StateError('Use 2–20 characters and a permitted avatar.');
      }
      await user.firestore
          .runTransaction((tx) async {
            final current = await tx.get(user);
            final currentGuild = current.data()?['guildId'] as String?;
            final memberRef = currentGuild == null
                ? null
                : user.firestore
                      .collection('guilds')
                      .doc(currentGuild)
                      .collection('members')
                      .doc(uid);
            final member = memberRef == null ? null : await tx.get(memberRef);
            tx.set(user, {
              'displayName': name,
              'avatar': switch (args['avatar']) {
                'Mage' => 'mage',
                'Knight' => 'knight',
                _ => 'scout',
              },
            }, SetOptions(merge: true));
            if (member?.exists == true) {
              tx.update(memberRef!, {'displayName': name});
            }
          })
          .timeout(const Duration(seconds: 20));
      return {'id': requestId, 'message': 'Character saved.'};
    }
    final encounter = action == 'encounter';
    if (!encounter &&
        ![
          'createGuild',
          'joinGuild',
          'leaveGuild',
          'rotateInvite',
        ].contains(action)) {
      throw StateError(
        'Claim your walking quest on the daily quest screen. Guild points are awarded automatically.',
      );
    }
    final ref = user
        .collection(encounter ? 'rewardRequests' : 'guildRequests')
        .doc(requestId);
    final input = encounter
        ? <String, dynamic>{'kind': 'gatekeeper'}
        : {'action': action, ...args};
    final existing = await ref
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 12));
    if (!existing.exists) {
      await ref.set(input).timeout(const Duration(seconds: 15));
    }
    final receipt = await user
        .collection('receipts')
        .doc('${encounter ? 'reward' : 'guild'}_$requestId')
        .snapshots()
        .firstWhere((s) => s.exists && !s.metadata.isFromCache)
        .timeout(const Duration(seconds: 30));
    final result = receipt.data()!;
    unawaited(
      AppServices.event('adventure_result', {
        'action': action,
        'status': result['status'] as String? ?? 'unknown',
      }),
    );
    if (![
      'awarded',
      'created',
      'joined',
      'left',
      'rotated',
    ].contains(result['status'])) {
      throw StateError(
        result['message'] as String? ??
            switch (result['status']) {
              'insufficient-energy' => 'You need 500 available steps.',
              _ => 'Request rejected: ${result['status']}',
            },
      );
    }
    final message = encounter
        ? 'Gatekeeper cleared! +10 XP · +1 rune · −500 energy.'
        : result['message'] as String? ?? 'Guild updated.';
    latestReceipt = {'id': receipt.id, ...result, 'message': message};
    notifyListeners();
    return latestReceipt!;
  }

  @override
  void dispose() {
    closed = true;
    clock?.cancel();
    daySub?.cancel();
    questSub?.cancel();
    receiptSub?.cancel();
    for (final s in [...subscriptions, ...guildSubscriptions]) {
      s.cancel();
    }
    super.dispose();
  }
}
