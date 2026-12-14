import '../cloud.dart';
import '../portrait.dart';

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../data/game_repository.dart';
import '../services/app_services.dart';
import '../services/push_messages.dart';

const forest = Color(0xFF102B2A);
const muted = Color(0xFF657875);

class GameShell extends StatefulWidget {
  final GameRepository repository;
  final WidgetBuilder? questBuilder, trackingBuilder;
  const GameShell({
    super.key,
    required this.repository,
    this.questBuilder,
    this.trackingBuilder,
  });
  @override
  State<GameShell> createState() => _GameShellState();
}

class _GameShellState extends State<GameShell> {
  int page = 0;
  bool busy = false;
  String? feedback;
  Map<String, dynamic>? receipt;
  String? pendingId, pendingAction;
  Map<String, dynamic>? pendingArgs;
  final name = TextEditingController(),
      guildName = TextEditingController(),
      invite = TextEditingController();
  String avatar = 'Ranger';
  bool edited = false;
  bool restoring = true;
  String get pendingKey =>
      'stepquest.pending.${repo.isDemo ? 'demo' : 'firebase'}.${repo.uid}';
  Timer? dayTimer;
  GameRepository get repo => widget.repository;
  GameState get game => repo.state;
  @override
  void initState() {
    super.initState();
    repo.addListener(refresh);
    if (!repo.isDemo) {
      PushMessages.destination.addListener(openNotification);
      openNotification();
    }
    restorePending();
    name.text = game.hasCharacter ? game.name : '';
    avatar = game.avatar;
    dayTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  void openNotification() {
    final target = PushMessages.destination.value;
    if (target != null && mounted) {
      setState(() => page = target);
      PushMessages.destination.value = null;
    }
  }

  Future<void> restorePending() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(pendingKey);
    if (!mounted) return;
    if (saved != null) {
      final data = jsonDecode(saved) as Map<String, dynamic>;
      pendingId = data['id'] as String;
      pendingAction = data['action'] as String;
      pendingArgs = (data['args'] as Map).cast<String, dynamic>();
      feedback = 'An earlier request needs confirmation. Retry it to recover the same receipt.';
    }
    setState(() => restoring = false);
  }

  void refresh() {
    if (!edited && game.hasCharacter) {
      name.text = game.name;
      avatar = game.avatar;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    dayTimer?.cancel();
    repo.removeListener(refresh);
    PushMessages.destination.removeListener(openNotification);
    name.dispose();
    guildName.dispose();
    invite.dispose();
    super.dispose();
  }

  Future<void> act(
    String action, [
    Map<String, dynamic> args = const {},
  ]) async {
    if (busy || restoring) return;
    setState(() {
      busy = true;
      feedback = null;
    });
    final retrying = pendingId != null;
    if (retrying && pendingAction != action) {
      setState(() {
        busy = false;
        feedback = 'Retry the pending request before starting a new action.';
      });
      return;
    }
    pendingId ??= const Uuid().v4();
    pendingAction ??= action;
    pendingArgs ??= args;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(
        pendingKey,
        jsonEncode({
          'id': pendingId,
          'action': pendingAction,
          'args': pendingArgs,
        }),
      )) {
        throw StateError(
          'Could not save the request locally. No request was sent.',
        );
      }
      final result = await repo.command(
        pendingAction!,
        pendingArgs!,
        pendingId!,
      );
      if (mounted) {
        setState(() {
          receipt = result;
          feedback = result['message'] as String? ?? 'Confirmed.';
        });
      }
      await prefs.remove(pendingKey);
      pendingId = null;
      pendingAction = null;
      pendingArgs = null;
    } catch (e) {
      // Definitive domain rejection is safe to discard. A network timeout is not:
      // the server may have committed; preserve the ID for an idempotent retry.
      if (e is StateError) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(pendingKey);
        pendingId = null;
        pendingAction = null;
        pendingArgs = null;
      }
      if (mounted) {
        setState(
          () => feedback = e is StateError ? e.message.toString() : 'Could not confirm the result. Reconnect, then retry the same request.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget button(
    String label,
    IconData icon,
    VoidCallback onPressed, {
    bool enabled = true,
  }) => FilledButton.icon(
    onPressed: !busy && !restoring && pendingId == null && enabled
        ? onPressed
        : null,
    icon: Icon(icon),
    label: Text(label),
  );
  Widget heading(String eyebrow, String title, String description) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow.toUpperCase(),
          style: const TextStyle(
            letterSpacing: 2,
            color: muted,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          title,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            color: forest,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          description,
          style: const TextStyle(color: muted, height: 1.5, fontSize: 16),
        ),
      ],
    ),
  );
  Widget panel(Widget child) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(padding: const EdgeInsets.all(22), child: child),
  );
  Widget stat(String label, String value, IconData icon) => SizedBox(
    width: 140,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: muted, size: 22),
        const SizedBox(height: 10),
        Text(
          value,
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
        ),
        Text(label, style: const TextStyle(color: muted)),
      ],
    ),
  );
  IconData avatarIcon(String value) => switch (value) {
    'Mage' => Icons.auto_fix_high,
    'Knight' => Icons.shield_outlined,
    _ => Icons.explore_outlined,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(
        'STEPQUEST',
        style: TextStyle(
          letterSpacing: 3,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
      actions: [
        IconButton(
          tooltip: repo.isDemo
              ? 'Exit practice (progress saved)'
              : 'Return to start',
          onPressed: busy
              ? null
              : () async {
                  if (repo.isDemo) {
                    Navigator.of(context).pop();
                  } else {
                    Navigator.of(context).pop();
                  }
                },
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: repo.isDemo
                ? const Color(0xFFEAE2CB)
                : const Color(0xFFDDEBE4),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Text(
              repo.isDemo
                  ? 'PRACTICE MODE · Simulated activity · Saved on this device'
                  : game.cached
                  ? 'CACHED DATA · Waiting for server confirmation'
                  : 'FIREBASE · Connected team account',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          if (!repo.isDemo)
            ValueListenableBuilder<String>(
              valueListenable: AppServices.banner,
              builder: (_, text, _) => text.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(text),
                    ),
            ),
          if (!repo.isDemo)
            ValueListenableBuilder<QuestNotice?>(
              valueListenable: PushMessages.notice,
              builder: (_, notice, _) => notice == null
                  ? const SizedBox.shrink()
                  : ListTile(
                      title: Text(notice.title, maxLines: 2),
                      trailing: TextButton(
                        onPressed: () {
                          setState(() => page = notice.page);
                          PushMessages.notice.value = null;
                        },
                        child: const Text('Open'),
                      ),
                    ),
            ),
          if (game.connectionError != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(game.connectionError!),
            ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(
                  key: ValueKey(page),
                  padding: const EdgeInsets.all(22),
                  children: [
                    if (busy || restoring)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(),
                      ),
                    if (feedback != null || pendingId != null)
                      Semantics(
                        liveRegion: true,
                        child: panel(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                feedback ?? 'An earlier request still needs confirmation.',
                              ),
                              if (pendingId != null)
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => act(pendingAction!, pendingArgs!),
                                  child: const Text('Retry pending request'),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ...switch (page) {
                      0 => mapPage(),
                      1 => characterPage(),
                      2 => questPage(),
                      3 => encounterPage(),
                      _ => guildPage(),
                    },
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: page,
      onDestinationSelected: (value) => setState(() {
        page = value;
        feedback = null;
      }),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.map_outlined),
          selectedIcon: Icon(Icons.map),
          label: 'Map',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Hero',
        ),
        NavigationDestination(
          icon: Icon(Icons.flag_outlined),
          selectedIcon: Icon(Icons.flag),
          label: 'Quest',
        ),
        NavigationDestination(
          icon: Icon(Icons.shield_outlined),
          selectedIcon: Icon(Icons.shield),
          label: 'Battle',
        ),
        NavigationDestination(
          icon: Icon(Icons.groups_outlined),
          selectedIcon: Icon(Icons.groups),
          label: 'Guild',
        ),
      ],
    ),
  );

  List<Widget> mapPage() => [
    if (widget.trackingBuilder != null)
      OutlinedButton.icon(
        onPressed: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: widget.trackingBuilder!)),
        icon: const Icon(Icons.directions_walk),
        label: const Text('Activity tracking and permission'),
      ),
    heading(
      'The northlands · Chapter 01',
      game.hasCharacter
          ? 'Welcome back, ${game.name}.'
          : 'Your journey starts here.',
      'Small steps build something bigger. Choose your next destination.',
    ),
    ValueListenableBuilder<bool>(
      valueListenable: winterMap,
      builder: (context, seasonal, _) {
        final winter = seasonal && !repo.isDemo;
        return Container(
          height: 210,
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(
            color: winter ? const Color(0xff244768) : forest,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: TrailPainter())),
              Positioned(
                left: 24,
                top: 24,
                child: Text(
                  winter
                      ? 'WINTER PASS\nSnow at the north gate'
                      : 'NORTH GATE\nThe outpost awaits',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Positioned(
                right: 28,
                bottom: 24,
                child: Icon(
                  Icons.castle_outlined,
                  size: 80,
                  color: Color(0xFFDDC787),
                ),
              ),
              const Positioned(
                left: 24,
                bottom: 24,
                child: Icon(
                  Icons.navigation_outlined,
                  color: Colors.white,
                  size: 32,
                ),
              ),
            ],
          ),
        );
      },
    ),
    panel(
      Wrap(
        spacing: 22,
        runSpacing: 24,
        children: [
          stat('available energy', '${game.energy}', Icons.bolt),
          stat('level · ${game.xp} XP', '${game.level}', Icons.stars_outlined),
          stat('runes collected', '${game.runes}', Icons.diamond_outlined),
        ],
      ),
    ),
    if (!game.hasCharacter)
      routeCard(
        'Create your hero',
        'Choose a name and your adventurer.',
        Icons.person_add_alt,
        1,
      ),
    routeCard(
      'Scout the north gate',
      'Daily walking quest · 20 XP',
      Icons.flag_outlined,
      2,
    ),
    routeCard(
      'Face the Gatekeeper',
      '500 energy · 10 XP + 1 rune',
      Icons.shield_outlined,
      3,
    ),
    routeCard(
      'Build with your guild',
      'One point each. A shared reward.',
      Icons.groups_outlined,
      4,
    ),
  ];
  Widget routeCard(
    String title,
    String subtitle,
    IconData icon,
    int destination,
  ) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: ListTile(
      contentPadding: const EdgeInsets.all(16),
      leading: Icon(icon, color: forest),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.arrow_forward),
      onTap: () => setState(() => page = destination),
    ),
  );

  List<Widget> characterPage() => [
    heading(
      'Your adventurer',
      'Make your mark.',
      'A character belongs to your account. Your progress follows you back to the outpost.',
    ),
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Builder(
              builder: (_) {
                final icon = CircleAvatar(
                  radius: 44,
                  backgroundColor: const Color(0xFFE5EBDD),
                  child: Icon(avatarIcon(avatar), size: 48, color: forest),
                );
                return repo.isDemo
                    ? icon
                    : Portrait(
                        key: ValueKey(repo.uid),
                        uid: repo.uid,
                        fallback: icon,
                      );
              },
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: name,
            maxLength: 20,
            onChanged: (_) => edited = true,
            decoration: const InputDecoration(
              labelText: 'Character name',
              helperText: '2–20 characters; surrounding spaces are removed.',
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: avatars
                .map(
                  (a) => ChoiceChip(
                    label: Text(a),
                    avatar: Icon(avatarIcon(a), size: 18),
                    selected: avatar == a,
                    onSelected: (_) => setState(() {
                      avatar = a;
                      edited = true;
                    }),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 24),
          button(
            'Save character',
            Icons.check,
            () =>
                act('character', {'name': name.text.trim(), 'avatar': avatar}),
          ),
        ],
      ),
    ),
    panel(
      Wrap(
        spacing: 20,
        runSpacing: 20,
        children: [
          stat('level', '${game.level}', Icons.stars_outlined),
          stat('attack', '${game.attack}', Icons.flash_on),
          stat('inventory · runes', '${game.runes}', Icons.diamond_outlined),
        ],
      ),
    ),
    if (game.data['cosmetic'] != null)
      panel(Text('Unlocked: ${game.data['cosmetic']}')),
    const Text(
      'Progression: every 100 XP adds one level and one attack point. Encounters spend energy, not your daily walking total.',
      style: TextStyle(color: muted),
    ),
  ];

  List<Widget> questPage() {
    if (!repo.isDemo) {
      final quest = (game.data['quest'] as Map?) ?? {};
      final target = (quest['target'] as num?)?.toInt() ?? 0;
      return [
        heading(
          'Daily adventure',
          quest.isEmpty
              ? 'Choose today’s quest.'
              : target > 0
              ? '$target steps. Your pace.'
              : 'A day of rest.',
          quest['reason'] as String? ??
              'Your recent activity helps choose a bounded daily challenge.',
        ),
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${game.steps} credited steps today',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (target > 0)
                Text(
                  '${(target - game.steps).clamp(0, target)} steps remaining',
                ),
              if (quest['claimed'] == true)
                const Text('Today’s quest is complete.'),
              if (quest['confident'] == false)
                const Text(
                  'Limited activity data: the conservative fallback applies.',
                ),
              const SizedBox(height: 16),
              if (widget.questBuilder != null)
                FilledButton(
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: widget.questBuilder!)),
                  child: const Text('Open daily quest'),
                ),
              const SizedBox(height: 12),
              const Text(
                'Walking claims award 20 XP and one guild point automatically when you are a member. Rest advances the story without guild points.',
              ),
            ],
          ),
        ),
      ];
    }

    final today = utcDay(DateTime.now());
    final steps = game.data['day'] == today ? game.steps : 0;
    final nextUtc = DateTime.parse('${today}T00:00:00Z')
        .add(const Duration(days: 1))
        .toLocal();
    return [
      heading(
        'Daily quest',
        'Scout the north gate.',
        'Walk toward a shared adventure. Your quest progress and spendable energy are separate.',
      ),
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.flag_outlined, size: 40, color: forest),
            const SizedBox(height: 20),
            Text(
              '$steps / 1,000 steps',
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: (steps / 1000).clamp(0, 1),
              minHeight: 8,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 16),
            Text('${(1000 - steps).clamp(0, 1000)} remaining · reward: 20 XP'),
            const SizedBox(height: 10),
            Text(
              'Resets at ${nextUtc.hour.toString().padLeft(2, '0')}:${nextUtc.minute.toString().padLeft(2, '0')} your local time (midnight UTC).',
            ),
            const SizedBox(height: 20),
            if (repo.isDemo)
              button(
                'Claim demo quest',
                Icons.check_circle_outline,
                () => act('claimDemoQuest'),
              )
            else
              const Text(
                'Daily quest assignment, sensor tracking and claiming are Blake’s integration point. This panel currently shows the agreed 1,000-step example; adaptive targets are not connected yet.',
              ),
          ],
        ),
      ),
      if (repo.isDemo)
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'SIMULATED SENSOR',
                style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
              ),
              const SizedBox(height: 10),
              const Text(
                'Use this fixture to test your screens. No physical activity is measured.',
              ),
              const SizedBox(height: 16),
              button(
                'Add 500 simulated steps',
                Icons.add,
                () => act('stepsFixture', {'amount': 500}),
              ),
            ],
          ),
        ),
    ];
  }

  List<Widget> encounterPage() => [
    heading(
      'North gate · Encounter 01',
      'Meet the Gatekeeper.',
      'Spend your walking energy to clear the gate and collect a rune.',
    ),
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Icon(Icons.shield_outlined, size: 100, color: forest),
            ),
          ),
          const Text(
            'GATEKEEPER',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          const Text(
            'Rule v1 · deterministic encounter\nCost: 500 energy\nReward: 10 XP and 1 rune',
            style: TextStyle(height: 1.8),
          ),
          const SizedBox(height: 20),
          Text('Your available energy: ${game.energy}'),
          const SizedBox(height: 20),
          button(
            'Resolve encounter',
            Icons.bolt,
            () => act('encounter'),
            enabled: game.hasCharacter,
          ),
          if (!game.hasCharacter)
            const Text('Save a character before entering an encounter.'),
        ],
      ),
    ),
    receiptPanel(),
    const Text(
      'Repeating a request returns the same receipt. Server transactions prevent two encounters from spending the same 500 energy.',
      style: TextStyle(color: muted),
    ),
  ];
  Widget receiptPanel() {
    final r = receipt ?? game.lastReceipt;
    if (r == null) {
      return const SizedBox.shrink();
    }
    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'LAST CONFIRMED RECEIPT',
            style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1),
          ),
          const SizedBox(height: 12),
          Text(r['message'] as String? ?? 'Confirmed'),
          const SizedBox(height: 8),
          SelectableText(
            'Request: ${r['id']}',
            style: const TextStyle(fontSize: 12, color: muted),
          ),
        ],
      ),
    );
  }

  List<Widget> guildPage() {
    final guild = game.guild;
    if (guild == null) {
      return [
        heading(
          'Better together',
          'Find your guild.',
          'A daily contribution matters equally, whether you walk a little or a lot.',
        ),
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Start an outpost',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: guildName,
                maxLength: 20,
                decoration: const InputDecoration(labelText: 'Guild name'),
              ),
              const SizedBox(height: 12),
              button(
                'Create guild',
                Icons.add,
                () => act('createGuild', {'name': guildName.text.trim()}),
              ),
            ],
          ),
        ),
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Join your friends',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: invite,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Invite code',
                  helperText: repo.isDemo
                      ? 'Practice invitation: DEMO42'
                      : 'Ask your guild owner for their code.',
                ),
              ),
              const SizedBox(height: 12),
              button(
                'Join guild',
                Icons.group_add_outlined,
                () => act('joinGuild', {
                  'code': invite.text.trim().toUpperCase(),
                }),
              ),
            ],
          ),
        ),
      ];
    }
    final scores = guild['day'] == utcDay(DateTime.now())
        ? (guild['scores'] as Map? ?? {})
        : {};
    final members = guild['members'] as Map? ?? {};
    final rows = members.keys.toList()
      ..sort((a, b) {
        final c = ((scores[b] as num?) ?? 0).compareTo(
          (scores[a] as num?) ?? 0,
        );
        return c == 0 ? a.toString().compareTo(b.toString()) : c;
      });
    final total = scores.values.fold<int>(
      0,
      (sum, v) => sum + (v as num).toInt(),
    );
    return [
      heading(
        'Your shared outpost',
        guild['name'] as String,
        'One point per member per UTC day. Five points unlock a cosmetic for today’s contributors.',
      ),
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$total / 5 guild points',
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            LinearProgressIndicator(
              value: (total / 5).clamp(0, 1),
              minHeight: 8,
            ),
            const SizedBox(height: 14),
            Text(
              total >= 5
                  ? 'Dawnkeeper cloak unlocked for contributors!'
                  : '${(5 - total).clamp(0, 5)} more daily contributions to restore the gate.',
            ),
            const SizedBox(height: 18),
            button(
              repo.isDemo ? 'Contribute today’s quest' : 'Open daily quest',
              Icons.volunteer_activism_outlined,
              () {
                if (repo.isDemo) {
                  act('guildContribute');
                } else if (widget.questBuilder != null) {
                  Navigator.of(context)
                      .push(MaterialPageRoute(builder: widget.questBuilder!));
                }
              },
            ),
            const SizedBox(height: 10),
            const Text(
              'Claim a walking quest while in this guild first. Retrying cannot add another point.',
            ),
            const SizedBox(height: 14),
            SelectableText('Invite code: ${guild['inviteCode']}'),
            if (!repo.isDemo && guild['ownerId'] == repo.uid)
              TextButton(
                onPressed: busy ? null : () => act('rotateInvite'),
                child: const Text('Replace invitation code'),
              ),
          ],
        ),
      ),
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Today’s fellowship',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ...rows.map((id) {
              final points = (scores[id] as num?)?.toInt() ?? 0;
              final rank =
                  1 +
                  rows
                      .where((other) => ((scores[other] as num?) ?? 0) > points)
                      .length;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFFE5EBDD),
                  child: Text('$rank'),
                ),
                title: Text('${members[id]}${id == repo.uid ? ' (you)' : ''}'),
                subtitle: Text(
                  points == 1
                      ? 'Daily contribution complete'
                      : 'Ready for a new quest',
                ),
                trailing: Text('$points pt'),
              );
            }),
          ],
        ),
      ),
      if (repo.isDemo)
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('DEMO FIXTURE · Four simulated teammates'),
              const SizedBox(height: 12),
              button(
                'Simulate four contributions',
                Icons.science_outlined,
                () => act('guildFixture'),
              ),
            ],
          ),
        ),
      TextButton(
        onPressed: busy || pendingId != null ? null : () => act('leaveGuild'),
        child: const Text('Leave guild'),
      ),
    ];
  }
}

class TrailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF38534A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24;
    final p = Path()
      ..moveTo(0, size.height * .78)
      ..cubicTo(
        size.width * .35,
        size.height * .1,
        size.width * .5,
        size.height * 1.2,
        size.width,
        size.height * .18,
      );
    canvas.drawPath(p, paint);
    final dot = Paint()..color = const Color(0xFF6D8365);
    for (final point in [
      Offset(size.width * .3, size.height * .7),
      Offset(size.width * .55, size.height * .3),
      Offset(size.width * .8, size.height * .2),
    ]) {
      canvas.drawCircle(point, 8, dot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
