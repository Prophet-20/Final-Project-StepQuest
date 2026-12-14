import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'firebase_options.dart';
import 'services/app_services.dart';
import 'services/push_messages.dart';

typedef Data = Map<String, dynamic>;

class QuestRepository {
  QuestRepository(this.user);
  final DocumentReference<Data> user;
  static Future<QuestRepository>? _connection;
  static Future<void>? _initialization;
  static late FirebaseApp firebaseApp;
  static FirebaseAuth get auth => FirebaseAuth.instanceFor(app: firebaseApp);
  static FirebaseFirestore get db =>
      FirebaseFirestore.instanceFor(app: firebaseApp);

  static void resetConnection() => _connection = null;

  static Future<void> initialize() =>
      _initialization ??= _initialize().catchError((Object error) {
        _initialization = null;
        throw error;
      });

  static Future<QuestRepository> connect() async {
    try {
      return await (_connection ??= _open());
    } catch (_) {
      _connection = null;
      rethrow;
    }
  }

  static Future<void> _initialize() async {
    const host = String.fromEnvironment(
      'EMULATOR_HOST',
      defaultValue: '10.0.2.2',
    );
    const useEmulators = bool.fromEnvironment('STEPQUEST_EMULATORS');
    final app = await Firebase.initializeApp(
      name: useEmulators ? 'stepquest-emulator' : null,
      options: useEmulators
          ? const FirebaseOptions(
              projectId: 'demo-stepquest',
              apiKey: 'ADemoProjectApiKey000000000000000000000',
              appId: '1:1:android:1',
              messagingSenderId: '1',
            )
          : stepQuestAndroidOptions,
    );
    firebaseApp = app;
    final db = FirebaseFirestore.instanceFor(app: app);
    final auth = FirebaseAuth.instanceFor(app: app);
    if (useEmulators) {
      db.useFirestoreEmulator(host, 8080, automaticHostMapping: false);
      await auth.useAuthEmulator(host, 9099, automaticHostMapping: false);
    }
  }

  static Future<QuestRepository> _open() async {
    await initialize();
    final player = auth.currentUser ?? (await auth.signInAnonymously()).user!;
    unawaited(AppServices.start());
    unawaited(PushMessages.start().catchError((Object _) {}));
    return QuestRepository(db.collection('users').doc(player.uid));
  }

  Future<Data> request(String collection, String prefix, Data input) async {
    unawaited(
      AppServices.event('quest_requested', {
        'kind': input['kind'] as String? ?? 'unknown',
      }),
    );
    final ref = user.collection(collection).doc();
    await ref.set(input).timeout(const Duration(seconds: 30));
    final receipt = await user
        .collection('receipts')
        .doc('${prefix}_${ref.id}')
        .snapshots()
        .firstWhere((snapshot) => snapshot.exists)
        .timeout(const Duration(seconds: 30));
    final result = receipt.data()!;
    unawaited(
      AppServices.event('quest_result', {
        'kind': input['kind'] as String? ?? 'unknown',
        'status': result['status'] as String? ?? 'unknown',
      }),
    );
    return result;
  }

  Future<bool>? _activeSync;
  final _confirmed = <String, int>{};

  Future<bool> syncSteps({bool beforeClaim = false}) async {
    final pending = _activeSync;
    if (pending != null) {
      if (!beforeClaim) return pending;
      await pending;
      // A sensor event may have arrived while a periodic upload was in flight.
      if (_activeSync != null) return _activeSync!;
    }
    try {
      return await (_activeSync = _uploadChanges());
    } finally {
      _activeSync = null;
    }
  }

  Future<bool> _uploadChanges() async {
    const channel = MethodChannel('stepquest/steps');
    final sample = (await channel.invokeMapMethod<String, dynamic>(
      'questSteps',
    ))!;
    if (sample['consent'] != true) return false;
    final days = sample['days'] as Map;
    final failures = <String>[];
    for (final entry in days.entries.toList().reversed) {
      final epoch = int.parse(entry.key as String);
      final day = DateTime.fromMillisecondsSinceEpoch(
        epoch * Duration.millisecondsPerDay,
        isUtc: true,
      );
      final steps = entry.value as int;
      final key = dateKey(day);
      final incomplete = (sample['incomplete'] as List).contains(entry.key);
      final signature = '${sample['tracker']}_${key}_${incomplete ? 1 : 0}';
      if (_confirmed[signature] == steps) continue;
      final batch = user.collection('stepBatches').doc('${signature}_$steps');
      final receipt = user.collection('receipts').doc('steps_${batch.id}');
      // The same immutable document ID survives timeouts, offline writes and
      // restarts. A missed acknowledgement only needs a receipt lookup.
      final existing = await batch.get().timeout(const Duration(seconds: 12));
      if (!existing.exists) {
        await batch
            .set({
              'tracker': sample['tracker'],
              'day': key,
              'steps': steps > 100000 ? 0 : steps,
              if (steps > 100000) 'anomaly': true,
              if (incomplete) 'complete': false,
            })
            .timeout(const Duration(seconds: 12));
      }
      final result = await receipt
          .snapshots()
          .where((doc) => doc.exists)
          .timeout(const Duration(seconds: 30))
          .first;
      final status = result.get('status');
      if (status == 'accepted' || status == 'counter-needs-review') {
        _confirmed[signature] = steps;
      } else {
        failures.add('$key: $status');
      }
    }
    if (failures.isNotEmpty) throw StateError(failures.join(', '));
    return true;
  }
}

String dateKey(DateTime value) =>
    value.toUtc().toIso8601String().substring(0, 10);

class QuestScreen extends StatefulWidget {
  const QuestScreen({super.key});
  @override
  State<QuestScreen> createState() => _QuestScreenState();
}

class _QuestScreenState extends State<QuestScreen> {
  late Future<QuestRepository> connection = QuestRepository.connect();
  late String day = dateKey(DateTime.now());
  late final Timer clock;
  final cap = TextEditingController(text: '2000');
  String message = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    clock = Timer.periodic(const Duration(seconds: 1), (_) {
      final next = dateKey(DateTime.now());
      if (day != next) {
        setState(() {
          day = next;
          message = '';
        });
      }
    });
  }

  @override
  void dispose() {
    clock.cancel();
    cap.dispose();
    super.dispose();
  }

  Future<void> submit(
    QuestRepository repo, {
    bool rest = false,
    bool claim = false,
  }) async {
    final maxSteps = int.tryParse(cap.text);
    if (!claim &&
        !rest &&
        (maxSteps == null || maxSteps < 0 || maxSteps > 100000)) {
      setState(() => message = 'Enter a maximum between 0 and 100,000 steps.');
      return;
    }
    final requestedDay = day;
    setState(() {
      busy = true;
      message = 'Waiting for server confirmation…';
    });
    try {
      final consent = rest ? false : await repo.syncSteps(beforeClaim: true);
      if (claim && !rest && !consent) {
        if (mounted) {
          setState(
            () => message = 'Enable tracking before claiming a walking quest.',
          );
        }
        return;
      }
      final result = await repo.request(
        'rewardRequests',
        'reward',
        claim
            ? {'kind': 'daily', 'day': requestedDay}
            : {
                'kind': 'assign',
                'day': requestedDay,
                'cap': maxSteps != null && maxSteps >= 0 && maxSteps <= 100000
                    ? maxSteps
                    : 2000,
                'consent': consent,
                'rest': rest,
              },
      );
      if (mounted) {
        setState(
          () => message = switch (result['status']) {
            'assigned' => 'Quest saved.',
            'awarded' => 'Claim confirmed. +20 XP.',
            'rest-completed' => 'Your outpost has finished its day of rest.',
            'short-of-target' => 'Walk more steps to reach today’s target.',
            'already-claimed' => 'Today’s reward was already claimed.',
            'expired' => 'The UTC day has ended.',
            'counter-needs-review' =>
              'Today’s counter needs review. Choose rest.',
            _ => 'Server result: ${result['status']}',
          },
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => message =
              'Could not confirm the request. Check your connection. $error',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Progression and daily quest')),
    body: FutureBuilder<QuestRepository>(
      future: connection,
      builder: (context, session) {
        if (session.hasError) {
          return Center(
            child: TextButton(
              onPressed: () =>
                  setState(() => connection = QuestRepository.connect()),
              child: Text(
                'Could not connect to Firebase. Retry. ${session.error}',
              ),
            ),
          );
        }
        final repo = session.data;
        if (repo == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return StreamBuilder<DocumentSnapshot<Data>>(
          stream: repo.user.snapshots(includeMetadataChanges: true),
          builder: (context, profile) {
            if (profile.hasError) {
              return const Text('Could not read player progression.');
            }
            final player = profile.data?.data();
            final progress = player?['progression'] as Data? ?? player ?? {};
            final online =
                profile.hasData && !profile.data!.metadata.isFromCache;
            final xp = progress['xp'] as int? ?? 0;
            final rollover = DateTime.parse('${day}T00:00:00Z')
                .add(const Duration(days: 1))
                .toLocal();
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  online ? 'Server confirmed' : 'Cached · awaiting connection',
                ),
                Text(
                  'Level ${progress['level'] ?? 1} · Attack ${progress['attack'] ?? 1}',
                ),
                Text('$xp XP · ${100 - xp % 100} XP to next level'),
                if (progress.containsKey('runes'))
                  Text('Runes: ${progress['runes']}')
                else
                  StreamBuilder<DocumentSnapshot<Data>>(
                    stream: repo.user
                        .collection('inventory')
                        .doc('rune')
                        .snapshots(),
                    builder: (_, snap) =>
                        Text('Runes: ${snap.data?.data()?['count'] ?? 0}'),
                  ),
                if (progress['receipt'] != null)
                  Text('Receipt: ${progress['receipt']}'),
                const Divider(),
                Text('Daily quest · $day UTC'),
                Text(
                  'Resets at ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(rollover))} local time',
                ),
                StreamBuilder<DocumentSnapshot<Data>>(
                  stream: repo.user.collection('quests').doc(day).snapshots(),
                  key: ValueKey(day),
                  builder: (context, snapshot) {
                    final quest = snapshot.data?.data();
                    final enabled = online && !busy && !snapshot.hasError;
                    final walking = (quest?['target'] ?? 0) > 0;
                    final claimed = quest?['claimed'] == true;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (quest == null) ...[
                          TextField(
                            controller: cap,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Maximum daily steps',
                            ),
                          ),
                          FilledButton(
                            onPressed: enabled ? () => submit(repo) : null,
                            child: const Text('Choose daily quest'),
                          ),
                        ] else ...[
                          Text(
                            walking ? "${quest['target']} steps" : 'Rest quest',
                          ),
                          Text(quest['reason'] ?? 'Daily walking quest'),
                          if (walking)
                            StreamBuilder<DocumentSnapshot<Data>>(
                              stream: repo.user
                                  .collection('days')
                                  .doc(day)
                                  .snapshots(),
                              builder: (_, snapshot) {
                                final target = quest['target'] as int;
                                final data = snapshot.data?.data();
                                if (data?['anomaly'] == true) {
                                  return const Text(
                                    'Activity needs review. Choose rest for today.',
                                  );
                                }
                                final total = data?['steps'] as int?;
                                if (total == null) {
                                  return const Text(
                                    'Waiting for synced activity',
                                  );
                                }

                                return Text(
                                  '${(target - total).clamp(0, target)} steps remaining',
                                );
                              },
                            ),
                          FilledButton(
                            onPressed: enabled && !claimed
                                ? () =>
                                      submit(repo, claim: true, rest: !walking)
                                : null,
                            child: Text(
                              claimed
                                  ? 'Completed'
                                  : walking
                                  ? 'Sync steps and claim'
                                  : 'Complete rest quest',
                            ),
                          ),
                        ],
                        if (!claimed && (quest == null || walking))
                          TextButton(
                            onPressed: enabled
                                ? () => submit(repo, rest: true)
                                : null,
                            child: const Text('Choose rest'),
                          ),
                      ],
                    );
                  },
                ),
                if (message.isNotEmpty) Text(message),
              ],
            );
          },
        );
      },
    ),
  );
}
