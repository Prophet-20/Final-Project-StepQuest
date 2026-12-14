import 'dart:async';

import 'cloud.dart';
import 'account.dart';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/game_repository.dart';
import 'data/firebase_repository.dart';
import 'ui/game_shell.dart';
import 'quests.dart';
import 'steps.dart';

import 'services/push_messages.dart';
import 'services/app_services.dart';
export 'steps.dart' show StepIngestion;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StepQuestApp());
}

class StepQuestApp extends StatelessWidget {
  const StepQuestApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'StepQuest',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFFF4F2E9),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF102B2A),
        surface: const Color(0xFFF4F2E9),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 50)),
      ),
    ),
    home: const Welcome(),
  );
}

class Welcome extends StatefulWidget {
  const Welcome({super.key});
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  void openNotification() {
    if (mounted &&
        !busy &&
        PushMessages.destination.value != null &&
        ModalRoute.of(context)?.isCurrent == true) {
      open(false);
    }
  }

  bool busy = false;
  late final StreamSubscription<bool> _notifications;
  @override
  void initState() {
    super.initState();
    PushMessages.destination.addListener(openNotification);
    _notifications = questOpens.stream.listen((opened) {
      if (!mounted) return;
      if (opened) {
        openQuest();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Your daily quest is ready to check.'),
          action: SnackBarAction(label: 'Open', onPressed: openQuest),
        ),
      );
    });
    unawaited(
      prepareCloud().catchError((Object _) {
        /* Retry on demand. */
      }),
    );
  }

  @override
  void dispose() {
    PushMessages.destination.removeListener(openNotification);
    _notifications.cancel();
    super.dispose();
  }

  bool openingQuest = false;
  Future<void> openQuest() async {
    if (openingQuest || !mounted) return;
    openingQuest = true;
    try {
      // Notification data is only a navigation hint. Reload the authenticated player's quest.
      await QuestRepository.connect();
      if (mounted) {
        await Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const QuestScreen()));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reconnect to check your daily quest.')),
        );
      }
    } finally {
      openingQuest = false;
    }
  }

  Future<void> account() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await prepareCloud();
      if (mounted) {
        await Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const AccountScreen()));
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not open account settings. Try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String? error;
  Future<void> open(bool demo) async {
    setState(() {
      busy = true;
      error = null;
    });
    GameRepository? repo;
    try {
      if (demo) {
        repo = DemoRepository(await SharedPreferences.getInstance());
      } else {
        repo = FirebaseGameRepository((await QuestRepository.connect()).user);
        await AppServices.event('adventure_opened');
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => GameShell(
            repository: repo!,
            questBuilder: demo ? null : (_) => const QuestScreen(),
            trackingBuilder: demo ? null : (_) => const StepIngestion(),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              'Could not open the adventure. Check your connection and retry. $e',
        );
      }
    } finally {
      repo?.dispose();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.explore_outlined,
                  size: 72,
                  color: Color(0xFF102B2A),
                ),
                const SizedBox(height: 28),
                const Text(
                  'STEPQUEST',
                  style: TextStyle(
                    letterSpacing: 5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Every step.\nA new chapter.',
                  style: TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Build your character. Defend the north gate. Restore an outpost with your guild.',
                  style: TextStyle(fontSize: 18, height: 1.5),
                ),
                const SizedBox(height: 30),
                FilledButton.icon(
                  onPressed: busy ? null : () => open(false),
                  icon: const Icon(Icons.cloud_outlined),
                  label: const Text('Continue adventure'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: busy ? null : () => open(true),
                  child: const Text('Practice demo'),
                ),
                TextButton.icon(
                  onPressed: busy ? null : account,
                  icon: const Icon(Icons.manage_accounts_outlined),
                  label: const Text('Account and settings'),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Continue uses your signed-in player or starts a guest. Practice saves separately on this device and uses simulated activity.',
                ),
                if (busy) const LinearProgressIndicator(),
                if (error != null) Text(error!),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
