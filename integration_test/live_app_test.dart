import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stepquest/firebase_options.dart';
import 'package:stepquest/main.dart' as app;

// Run only on a disposable Android emulator. Creates a temporary live player.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Live Android profile, guild, navigation and sensor replay', (
    tester,
  ) async {
    await Firebase.initializeApp(options: stepQuestAndroidOptions);
    final auth = FirebaseAuth.instance;
    await auth.signOut();
    final player = (await auth.signInAnonymously()).user!;
    final user = FirebaseFirestore.instance.collection('users').doc(player.uid);
    String? guildId;
    Future<void> tap(String text) async {
      final finder = find.text(text).last;
      await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(finder));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle(
        const Duration(milliseconds: 200),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 45),
      );
    }

    Future<void> waitFor(bool Function() condition) async {
      for (var i = 0; i < 60 && !condition(); i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      if (!condition()) {
        debugPrint(
          'VISIBLE: ${tester.widgetList<Text>(find.byType(Text)).map((w) => w.data).toList()}',
        );
      }
      expect(condition(), isTrue);
    }

    try {
      app.main();
      await tester.pumpAndSettle();
      await tap('Continue adventure');
      await tap('Hero');
      await tester.enterText(find.byType(TextField).first, 'QA Android');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, -200));
      await tester.pumpAndSettle();
      await tap('Save character');
      await user
          .snapshots()
          .firstWhere((s) => s.data()?['displayName'] == 'QA Android')
          .timeout(const Duration(seconds: 30));
      expect(
        (await user.get(const GetOptions(source: Source.server)))
            .get('displayName'),
        'QA Android',
      );
      await tap('Guild');
      await tester.enterText(find.byType(TextField).first, 'QA Android Guild');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tap('Create guild');
      await user
          .snapshots()
          .firstWhere((s) => s.data()?['guildId'] != null)
          .timeout(const Duration(seconds: 45));
      guildId = (await user.get(
        const GetOptions(source: Source.server),
      )).get('guildId') as String;
      await tap('Quest');
      await tap('Open daily quest');
      await waitFor(
        () => find.textContaining('Server confirmed').evaluate().isNotEmpty,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap('Battle');
      expect(find.text('Your available energy: 0'), findsOneWidget);
      await tap('Map');
      await tap('Activity tracking and permission');
      await tap('Run replay');
      expect(
        find.text('Replay credited 60 steps. Expected 60.'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap('Guild');
      await tester.scrollUntilVisible(
        find.text('Leave guild'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tap('Leave guild');
      await user
          .snapshots()
          .firstWhere((s) => s.data()?['guildId'] == null)
          .timeout(const Duration(seconds: 45));
      expect(
        (await user.get(const GetOptions(source: Source.server)))
            .get('guildId'),
        isNull,
      );
      expect(tester.takeException(), isNull);
    } finally {
      debugPrint('QA_ANDROID_CLEANUP user=${player.uid} guild=$guildId');
      await tester.pumpWidget(const SizedBox.shrink());
      await player.delete();
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
