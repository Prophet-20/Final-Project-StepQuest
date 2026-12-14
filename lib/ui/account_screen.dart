import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../quests.dart';
import 'avatar_photo.dart';
import 'service_settings.dart';
import '../services/app_services.dart';
import '../services/push_messages.dart';

/// Account changes happen outside GameShell so its subscriptions are disposed
/// before switching identities. Linking preserves the anonymous player's UID.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = true;
  bool ready = false;
  String message = '';
  static Future<void>? googleInitialization;
  // Only offer Google when the project's OAuth client has been configured.
  static const googleClient = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '975672942691-vvdrsnkvjr28k5vr1u34f50e85dh0usi.apps.googleusercontent.com',
  );

  @override
  void initState() {
    super.initState();
    run(() async {
      await QuestRepository.initialize();
      await AppServices.start();
      try {
        await PushMessages.start();
      } catch (_) {
        /* Account access works without push. */
      }
      ready = true;
    });
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await action();
    } on FirebaseAuthException catch (error) {
      message = switch (error.code) {
        'email-already-in-use' || 'credential-already-in-use' => 'That account already exists. Sign in to it instead. Your guest adventure stays separate.',
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' => 'Check your email and password and try again.',
        'weak-password' => 'Choose a password with at least six characters.',
        'invalid-email' => 'Enter a valid email address.',
        'network-request-failed' => 'Check your connection and try again.',
        'too-many-requests' => 'Too many attempts. Please try again later.',
        _ => 'Account action failed (${error.code}). Please retry.',
      };
    } catch (_) {
      message =
          'Could not complete this action. Check your connection and retry.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirmSwitch() async {
    if (QuestRepository.auth.currentUser == null) return true;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Switch adventures?'),
            content: const Text(
              'Signing in loads that account’s adventure. Current guest progress is not transferred. Use “Save guest adventure” to keep your guest progress with a new email account.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sign in'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> emailAction(bool create) => run(() async {
    final auth = QuestRepository.auth;
    final address = email.text.trim();
    if (create && auth.currentUser?.isAnonymous == true) {
      await auth.currentUser!.linkWithCredential(
        EmailAuthProvider.credential(email: address, password: password.text),
      );
    } else if (create) {
      await auth.createUserWithEmailAndPassword(
        email: address,
        password: password.text,
      );
    } else {
      if (!await confirmSwitch()) return;
      await auth.signInWithEmailAndPassword(
        email: address,
        password: password.text,
      );
    }
    QuestRepository.resetConnection();
    password.clear();
    message = create
        ? 'Adventure saved to your account.'
        : 'Signed in. Return to continue your adventure.';
  });

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ready ? QuestRepository.auth.currentUser : null;
    final registered = user != null && !user.isAnonymous;
    return Scaffold(
      appBar: AppBar(title: const Text('Your account')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            registered
                ? 'Signed in as ${user.email ?? 'Google player'}'
                : 'Save your adventure across devices.',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 20),
          if (!registered && ready) ...[
            TextField(
              controller: email,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: password,
              enabled: !busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : () => emailAction(true),
              child: Text(
                user?.isAnonymous == true
                    ? 'Save guest adventure'
                    : 'Create account',
              ),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => emailAction(false),
              child: const Text('Sign in to existing account'),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      await QuestRepository.auth.sendPasswordResetEmail(
                        email: email.text.trim(),
                      );
                      message = 'If an account exists for that email, a reset link will be sent.';
                    }),
              child: const Text('Reset password'),
            ),
            if (googleClient.isNotEmpty)
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => run(() async {
                        await (googleInitialization ??= GoogleSignIn.instance
                            .initialize(serverClientId: googleClient));
                        final account = await GoogleSignIn.instance
                            .authenticate();
                        final credential = GoogleAuthProvider.credential(
                          idToken: account.authentication.idToken,
                        );
                        final auth = QuestRepository.auth;
                        if (auth.currentUser?.isAnonymous == true) {
                          try {
                            await auth.currentUser!.linkWithCredential(
                              credential,
                            );
                          } on FirebaseAuthException catch (error) {
                            if (error.code != 'credential-already-in-use') {
                              rethrow;
                            }
                            if (!await confirmSwitch()) return;
                            await auth.signInWithCredential(credential);
                          }
                        } else {
                          await auth.signInWithCredential(credential);
                        }
                        QuestRepository.resetConnection();
                        message = 'Google account connected.';
                      }),
                child: const Text('Continue with Google'),
              ),
          ],
          if (ready) const ServiceSettings(),
          if (registered) AvatarPhoto(key: ValueKey(user.uid), uid: user.uid),
          if (registered)
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      await QuestRepository.auth.signOut();
                      QuestRepository.resetConnection();
                      message = 'Signed out. Your account’s progress is saved.';
                    }),
              child: const Text('Sign out'),
            ),
          if (busy) const LinearProgressIndicator(),
          if (message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(message, semanticsLabel: message),
            ),
        ],
      ),
    );
  }
}
