import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'models/task.dart';
import 'services/notifications.dart';
import 'state/task_store.dart';
import 'ui/home_screen.dart';
import 'ui/ring_screen.dart';
import 'ui/sheets.dart';
import 'ui/theme.dart';

final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();
final store = TaskStore();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.load();
  if (!store.seeded) store.seedSamples();

  await NotificationService.instance.init(onResponse: _onNotification);
  store.catchUp();
  await store.save(); // also syncs every alarm with the OS

  final launch = await NotificationService.instance.plugin.getNotificationAppLaunchDetails();
  runApp(const TetherApp());
  store.startTicker();
  store.ringStream.stream.listen(_openRing);

  final r = launch?.notificationResponse;
  if ((launch?.didNotificationLaunchApp ?? false) && r != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _onNotification(r));
  }
}

/// Taps on notifications and their buttons while the app is running (or launching).
Future<void> _onNotification(NotificationResponse r) async {
  if (r.actionId == 'done' || r.actionId == 'snooze') {
    await store.reload();
    await store.handleNotificationAction(r.actionId, r.payload);
    messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(r.actionId == 'done' ? 'Marked done' : 'Snoozed 10 min')));
    return;
  }
  final parts = (r.payload ?? '').split('|');
  final kind = parts.first;
  final id = parts.length > 1 ? parts[1] : '';
  switch (kind) {
    case 'alarm':
    case 'forgot':
      final t = store.byId(id);
      if (t != null && !t.done) _openRing(t);
    case 'review':
      final ctx = navigatorKey.currentContext;
      if (ctx != null) await showReviewSheet(ctx, store);
    case 'test':
      _openRing(Task(id: 'test', nid: 0, title: 'Test alarm', due: DateTime.now()));
  }
}

String? _ringing;
void _openRing(Task t) {
  final nav = navigatorKey.currentState;
  if (nav == null || _ringing == t.id) return;
  _ringing = t.id;
  nav
      .push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => RingScreen(store: store, task: t)))
      .whenComplete(() => _ringing = null);
}

class TetherApp extends StatefulWidget {
  const TetherApp({super.key});

  @override
  State<TetherApp> createState() => _TetherAppState();
}

class _TetherAppState extends State<TetherApp> with WidgetsBindingObserver {
  final _light = buildTheme(Brightness.light);
  final _dark = buildTheme(Brightness.dark);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Pick up "Mark done" taps handled in the background, then flag anything that slipped.
      store.reload().then((_) {
        final s = store.slippedWhileAway;
        if (s.isEmpty) return;
        store.slippedWhileAway = [];
        messengerKey.currentState?.showSnackBar(SnackBar(
          content: Text(s.length == 1
              ? 'While you were away, “${s.first.title}” slipped by.'
              : 'While you were away, ${s.length} tasks slipped by.'),
        ));
      });
      store.tick();
    } else if (state == AppLifecycleState.paused) {
      unawaited(store.save());
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        title: 'Tether',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: messengerKey,
        theme: _light,
        darkTheme: _dark,
        themeMode: store.settings.themeMode,
        home: HomeScreen(store: store),
      ),
    );
  }
}
