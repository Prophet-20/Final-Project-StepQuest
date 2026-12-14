import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stepquest/cloud.dart';
import 'package:stepquest/quests.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('guest upgrade, reset, portrait privacy and player switching', (
    tester,
  ) async {
    if (!useEmulators) throw StateError('Demo emulators required.');
    await prepareCloud();
    final auth = FirebaseAuth.instance;
    await auth.signOut();
    final guest = await QuestRepository.connect();
    final email = 'demo${DateTime.now().microsecondsSinceEpoch}@example.test';
    final password = 'demo-${DateTime.now().microsecondsSinceEpoch}';
    await auth.currentUser!.linkWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
    expect(auth.currentUser!.uid, guest.user.id);
    await auth.sendPasswordResetEmail(email: email);
    final file = FirebaseStorage.instance.ref('users/${guest.user.id}/avatar');
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    await file.putData(bytes, SettableMetadata(contentType: 'image/png'));
    expect(await file.getData(), bytes);
    await auth.signOut();
    final other = await QuestRepository.connect();
    expect(other.user.id, isNot(guest.user.id));
    await expectLater(
      file.getData(),
      throwsA(
        isA<FirebaseException>().having((e) => e.code, 'code', 'unauthorized'),
      ),
    );
    await auth.signInWithEmailAndPassword(email: email, password: password);
    expect((await QuestRepository.connect()).user.id, guest.user.id);
    expect(await file.getData(), bytes);
  });
}
