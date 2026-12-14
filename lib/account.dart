import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'cloud.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountState();
}

class _AccountState extends State<AccountScreen> {
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false;
  String? note;
  static Future<void>? initialized;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> run(Future<String> Function() operation) async {
    if (busy) return;
    setState(() {
      busy = true;
      note = null;
    });
    String message;
    try {
      message = await operation();
    } on FirebaseAuthException catch (e) {
      message = switch (e.code) {
        'weak-password' =>
          'Choose a stronger password with at least six characters.',
        'invalid-email' => 'Enter a valid email address.',
        'credential-already-in-use' || 'email-already-in-use' =>
          'That account already exists. Your current player has not changed.',
        'network-request-failed' => 'Reconnect and try again.',
        'too-many-requests' => 'Too many attempts. Wait and try again.',
        _ => 'Could not authenticate. Check your details and try again.',
      };
    } on StateError catch (e) {
      message = e.message;
    } on GoogleSignInException catch (e) {
      message = e.code == GoogleSignInExceptionCode.canceled
          ? 'Sign-in canceled.'
          : 'Google sign-in unavailable. Check the registered signing certificate.';
    } catch (_) {
      message = 'Could not complete that action. Reconnect and try again.';
    }
    if (mounted) {
      setState(() {
        busy = false;
        note = message;
      });
    }
  }

  Future<bool> confirm(String title, String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      ) ??
      false;

  Future<String> emailAction(String action) async {
    final auth = FirebaseAuth.instance;
    final address = email.text.trim();
    if (address.isEmpty) throw StateError('Enter your email first.');
    if (action == 'reset') {
      try {
        await auth.sendPasswordResetEmail(email: address);
      } on FirebaseAuthException catch (e) {
        if (e.code != 'user-not-found') rethrow;
      }
      return 'If the address has an account, check its inbox for a reset link.';
    }
    if (password.text.isEmpty) throw StateError('Enter your password.');
    final guest = auth.currentUser;
    if (action == 'register') {
      if (guest != null && guest.isAnonymous) {
        await guest.linkWithCredential(
          EmailAuthProvider.credential(email: address, password: password.text),
        );
      } else {
        await auth.createUserWithEmailAndPassword(
          email: address,
          password: password.text,
        );
      }
    } else {
      if (guest?.isAnonymous == true &&
          !await confirm(
            'Switch players?',
            'This guest’s progress cannot be recovered after switching. To keep it, create an account first.',
          )) {
        return 'Sign-in canceled.';
      }
      await auth.signInWithEmailAndPassword(
        email: address,
        password: password.text,
      );
    }
    await bindPlayer();
    password.clear();
    return 'Signed in. Continue your adventure from the start screen.';
  }

  Future<String> google() async {
    await (initialized ??= GoogleSignIn.instance.initialize());
    final account = await GoogleSignIn.instance.authenticate();
    final token = account.authentication.idToken;
    if (token == null) {
      throw StateError('Google could not confirm this account.');
    }
    final auth = FirebaseAuth.instance;
    final credential = GoogleAuthProvider.credential(idToken: token);
    if (auth.currentUser?.isAnonymous == true) {
      try {
        await auth.currentUser!.linkWithCredential(credential);
      } on FirebaseAuthException catch (e) {
        if (e.code != 'credential-already-in-use' || !mounted) rethrow;
        if (!await confirm(
          'Switch to existing player?',
          'This guest’s progress will no longer be accessible. Cancel to keep this guest.',
        )) {
          return 'Guest retained.';
        }
        await auth.signInWithCredential(credential);
      }
    } else {
      await auth.signInWithCredential(credential);
    }
    await bindPlayer();
    password.clear();
    return 'Google account connected.';
  }

  @override
  Widget build(BuildContext context) {
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Account and settings')),
      body: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Text(
            user == null
                ? 'Sign in to restore a player.'
                : user.isAnonymous
                ? 'Guest player. Create an account to keep your progress.'
                : user.email ?? 'Signed in',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (busy) const LinearProgressIndicator(),
          if (note != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(note!, semanticsLabel: note),
            ),
          if (user == null || user.isAnonymous) ...[
            const SizedBox(height: 16),
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: password,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy ? null : () => run(() => emailAction('signin')),
              child: const Text('Sign in'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => run(() => emailAction('register')),
              child: const Text('Create account'),
            ),
            TextButton(
              onPressed: busy ? null : () => run(() => emailAction('reset')),
              child: const Text('Reset password'),
            ),
            if (!useEmulators)
              OutlinedButton(
                onPressed: busy ? null : () => run(google),
                child: const Text('Continue with Google'),
              ),
          ] else
            TextButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      await auth.signOut();
                      email.clear();
                      await bindPlayer();
                      password.clear();
                      return 'Signed out. Continuing without signing in starts a new guest.';
                    }),
              child: const Text('Sign out'),
            ),
          if (!useEmulators) ...[
            const Divider(),
            SwitchListTile(
              title: const Text('Quest reminders'),
              subtitle: const Text(
                'Public reminders on this device. Tap to open your daily quest.',
              ),
              value: reminders.value,
              onChanged: busy
                  ? null
                  : (v) => run(() async {
                      await setAlerts(v);
                      return v ? 'Reminders on.' : 'Reminders off.';
                    }),
            ),
            SwitchListTile(
              title: const Text('Adventure updates'),
              subtitle: const Text(
                'Get quest, battle and guild announcements on this device.',
              ),
              value: adventureUpdates.value,
              onChanged: busy
                  ? null
                  : (v) => run(() async {
                      await setAlerts(v, adventure: true);
                      return v
                          ? 'Adventure updates on.'
                          : 'Adventure updates off.';
                    }),
            ),
            SwitchListTile(
              title: const Text('Share diagnostics'),
              subtitle: const Text(
                'Send crash reports and quest events to Firebase on this device. No names or step counts in quest events.',
              ),
              value: diagnostics.value,
              onChanged: busy
                  ? null
                  : (v) => run(() async {
                      await setDiagnostics(v);
                      return 'Diagnostics preference saved.';
                    }),
            ),
            if (crashTest && diagnostics.value)
              OutlinedButton(
                onPressed: () async {
                  if (await confirm(
                    'Crash the test build?',
                    'This closes the app. Reopen it to send the test crash.',
                  )) {
                    FirebaseCrashlytics.instance.crash();
                  }
                },
                child: const Text('Test Crashlytics'),
              ),
          ],
        ],
      ),
    );
  }
}
