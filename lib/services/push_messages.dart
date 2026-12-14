import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

class QuestNotice {
  const QuestNotice(this.title, this.page);
  final String title;
  final int page;
}

class PushMessages {
  static final notice = ValueNotifier<QuestNotice?>(null);
  static final destination = ValueNotifier<int?>(null);

  static final seen = <String>{};
  static int? pageFor(String? target) => switch (target) {
    'quest' => 2,
    'battle' => 3,
    'guild' => 4,
    _ => null,
  };
  static void receive(RemoteMessage message, {bool opened = false}) {
    final page = pageFor(message.data['target']);
    if (page == null) return;
    if (opened) {
      destination.value = page;
      return;
    }
    final id = message.messageId;
    if (id != null && !seen.add(id)) return;
    if (seen.length > 100) seen.remove(seen.first);
    final title = message.notification?.title ?? 'StepQuest update';
    notice.value = QuestNotice(
      title.substring(0, title.length > 100 ? 100 : title.length),
      page,
    );
  }
}
