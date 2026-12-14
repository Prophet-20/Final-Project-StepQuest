import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepquest/data/game_repository.dart';
import 'package:stepquest/main.dart';
import 'package:stepquest/ui/game_shell.dart';

void main() {
  testWidgets('Launch labels simulated mode and opens the adventure', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const StepQuestApp());
    await tester.pumpAndSettle();
    expect(find.text('Practice demo'), findsOneWidget);
    await tester.tap(find.text('Practice demo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('PRACTICE MODE'), findsOneWidget);
    expect(find.text('Your journey starts here.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'All owned screens render at 360px and large text without overflow',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repo = DemoRepository(await SharedPreferences.getInstance());
      await repo.command('character', {
        'name': 'Mohamed',
        'avatar': 'Ranger',
      }, 'h');
      await repo.command('createGuild', {'name': 'Dawnward'}, 'g');
      await repo.command('guildFixture', {}, 'f');
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: GameShell(repository: repo),
        ),
      );
      for (final label in ['Hero', 'Quest', 'Battle', 'Guild', 'Map']) {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Overflow on $label');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      repo.dispose();
    },
  );
  testWidgets(
    'An unconfirmed spend survives navigation and relaunch, then retries once',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repo = InterruptedDemo(await SharedPreferences.getInstance());
      await repo.command('character', {
        'name': 'Mo',
        'avatar': 'Knight',
      }, 'hero');
      await repo.command('stepsFixture', {'amount': 500}, 'steps');
      Widget app(Key key) => MaterialApp(
        home: GameShell(key: key, repository: repo),
      );
      await tester.pumpWidget(app(const ValueKey('first')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Battle').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Resolve encounter'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resolve encounter'));
      await tester.pumpAndSettle();
      expect(repo.state.runes, 1);
      await tester.tap(find.text('Map').last);
      await tester.pumpAndSettle();
      expect(find.text('Retry pending request'), findsOneWidget);
      await tester.pumpWidget(app(const ValueKey('restart')));
      await tester.pumpAndSettle();
      expect(find.text('Retry pending request'), findsOneWidget);
      await tester.tap(find.text('Retry pending request'));
      await tester.pumpAndSettle();
      expect(repo.state.runes, 1);
      expect(repo.state.energy, 0);
      expect(find.text('Retry pending request'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      repo.dispose();
    },
  );
  testWidgets(
    'Live quest uses Blake’s target and guild button opens his claim flow',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repo = LiveFixture();
      await tester.pumpWidget(
        MaterialApp(
          home: GameShell(
            repository: repo,
            questBuilder: (_) => const Scaffold(body: Text('Real claim flow')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quest').last);
      await tester.pumpAndSettle();
      expect(find.text('1500 steps. Your pace.'), findsOneWidget);
      expect(find.text('900 steps remaining'), findsOneWidget);
      expect(find.text('Add 500 simulated steps'), findsNothing);
      await tester.tap(find.text('Guild').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Open daily quest'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open daily quest'));
      await tester.pumpAndSettle();
      expect(find.text('Real claim flow'), findsOneWidget);
      expect(repo.calls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      repo.dispose();
    },
  );
}

class InterruptedDemo extends DemoRepository {
  bool interrupt = true;
  InterruptedDemo(super.prefs);
  @override
  Future<Map<String, dynamic>> command(
    String action,
    Map<String, dynamic> args,
    String id,
  ) async {
    final result = await super.command(action, args, id);
    if (action == 'encounter' && interrupt) {
      interrupt = false;
      throw TimeoutException('Simulated lost response after commit');
    }
    return result;
  }
}

class LiveFixture extends GameRepository {
  int calls = 0;
  @override
  bool get isDemo => false;
  @override
  String get uid => 'fixture-live-user';
  @override
  GameState get state => GameState({
    'name': 'Mohamed',
    'avatar': 'Knight',
    'steps': 600,
    'day': utcDay(DateTime.now()),
    'quest': {
      'target': 1500,
      'kind': 'walk',
      'reason': 'Recent median: 1600 steps.',
    },
    'guild': {
      'id': 'guild',
      'name': 'Dawnward',
      'day': utcDay(DateTime.now()),
      'members': {uid: 'Mohamed'},
      'scores': {},
      'inviteCode': 'ABCDEF123456',
    },
  });
  @override
  Future<void> signOut() async {}
  @override
  Future<Map<String, dynamic>> command(
    String action,
    Map<String, dynamic> args,
    String id,
  ) async {
    calls++;
    return {};
  }
}
