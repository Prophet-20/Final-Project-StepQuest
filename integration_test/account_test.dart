import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stepquest/main.dart' as app;
import 'package:stepquest/quests.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Email upgrade preserves guest and sign-in restores it', (
    tester,
  ) async {
    await QuestRepository.initialize();
    final auth = FirebaseAuth.instance;
    await auth.signOut();
    final guest = (await auth.signInAnonymously()).user!;
    QuestRepository.resetConnection();
    final email =
        'stepquest-qa-${DateTime.now().microsecondsSinceEpoch}@example.com';
    final password = 'Qa-${DateTime.now().microsecondsSinceEpoch}-temporary!';
    Future<void> tap(String label) async {
      final finder = find.text(label);
      await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle(
        const Duration(milliseconds: 200),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 45),
      );
    }

    Future<void> credentials() async {
      await tester.enterText(find.byType(TextField).at(0), email);
      await tester.enterText(find.byType(TextField).at(1), password);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(seconds: 1));
    }

    try {
      app.main();
      await tester.pumpAndSettle();
      await tap('Account and settings');
      await credentials();
      await tap('Create account');
      expect(auth.currentUser!.uid, guest.uid);
      expect(auth.currentUser!.isAnonymous, false);
      expect(
        find.text('Signed in. Continue your adventure from the start screen.'),
        findsOneWidget,
      );
      await tap('Sign out');
      expect(auth.currentUser, isNull);
      await credentials();
      await tap('Sign in');
      expect(auth.currentUser!.uid, guest.uid);
      expect((await QuestRepository.connect()).user.id, guest.uid);
    } finally {
      if (auth.currentUser == null) {
        await auth.signInWithEmailAndPassword(email: email, password: password);
      }
      await auth.currentUser!.delete();
      QuestRepository.resetConnection();
    }
  });
}
