import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/app_services.dart';
import '../services/push_messages.dart';

class ServiceSettings extends StatefulWidget {
  const ServiceSettings({super.key});
  @override
  State<ServiceSettings> createState() => _ServiceSettingsState();
}

class _ServiceSettingsState extends State<ServiceSettings> {
  bool enabled = false, busy = true;
  String message = '';
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) {
        setState(() {
          enabled = prefs.getBool('stepquest.notifications') ?? false;
          busy = false;
        });
      }
    });
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await action();
    } catch (error) {
      message = error is StateError
          ? error.message
          : 'Service unavailable. Please retry when connected.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SwitchListTile(
        title: const Text('Adventure notifications'),
        subtitle: const Text(
          'Optional StepQuest announcements. Tap a notification to open its quest, battle, or guild screen.',
        ),
        value: enabled,
        onChanged: busy
            ? null
            : (value) => run(() async {
                await PushMessages.enable(value);
                enabled = value;
              }),
      ),
      OutlinedButton(
        onPressed: busy
            ? null
            : () => run(() async {
                await FirebaseRemoteConfig.instance.fetchAndActivate();
                AppServices.applyConfig();
                message = 'Latest adventure settings loaded.';
              }),
        child: const Text('Refresh adventure settings'),
      ),
      ExpansionTile(
        title: const Text('Demo diagnostics'),
        children: [
          const Text(
            'These controls send labeled test reports. A test crash closes the app; reopen it to upload the report.',
          ),
          TextButton(
            onPressed: busy
                ? null
                : () => run(() async {
                    await FirebaseCrashlytics.instance.recordError(
                      StateError('StepQuest deliberate nonfatal demo'),
                      StackTrace.current,
                      reason: 'Submission diagnostics',
                    );
                    message = 'Test error recorded. Console delivery still needs verification.';
                  }),
            child: const Text('Record test error'),
          ),
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Close app with a test crash?'),
                        content: const Text(
                          'This deliberately crashes StepQuest. Reopen the app afterward to send the diagnostic report.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Crash test'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) FirebaseCrashlytics.instance.crash();
                  },
            child: const Text('Test crash reporting'),
          ),
        ],
      ),
      if (busy) const LinearProgressIndicator(),
      if (message.isNotEmpty) Text(message),
    ],
  );
}
