import 'dart:async';

import 'package:libredesk_flutter/libredesk_flutter.dart';
import 'package:material_ui/material_ui.dart';

const _url = String.fromEnvironment('LIBREDESK_URL');
const _inbox = String.fromEnvironment('LIBREDESK_INBOX');

/// In a real app, ask your server for it: never put the inbox's secret here.
const _jwt = String.fromEnvironment('LIBREDESK_USER_JWT');

final _navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Libredesk.instance.initialize(
    _url,
    inboxId: _inbox,
    navigatorKey: _navigatorKey,
  );
  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navigatorKey,
    title: 'Libredesk example',
    theme: ThemeData(colorSchemeSeed: const Color(0xFF2563EB)),
    darkTheme: ThemeData(
      colorSchemeSeed: const Color(0xFF2563EB),
      brightness: Brightness.dark,
    ),
    home: const HomeScreen(),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _status = 'Signing in…';

  @override
  void initState() {
    super.initState();
    unawaited(_login());
  }

  Future<void> _login() async {
    final libredesk = Libredesk.instance;
    String status;
    try {
      if (_jwt.isEmpty) {
        await libredesk.loginUnidentifiedUser();
        status = 'Visitor';
      } else {
        await libredesk.setUserJwt(_jwt);
        await libredesk.loginIdentifiedUser();
        status = 'Signed in as ${libredesk.fetchLoggedInUser()?.firstName}';
      }
    } on LibredeskException catch (error) {
      status = 'Failed: ${error.kind.name}';
    }
    if (mounted) setState(() => _status = status);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Libredesk example')),
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Text(_status),
          FilledButton(
            onPressed: () => unawaited(Libredesk.instance.displayMessenger()),
            child: const Text('Open the messenger'),
          ),
          OutlinedButton(
            onPressed: () => unawaited(
              Libredesk.instance.displayMessageComposer('I need help with '),
            ),
            child: const Text('Write about something'),
          ),
        ],
      ),
    ),
    floatingActionButton: const LibredeskLauncher(),
  );
}
