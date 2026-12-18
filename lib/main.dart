import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'router.dart';
import 'services/api_client.dart';
import 'services/auth_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient();
  final auth = AuthState(api)..restore();
  runApp(AcadLinkApp(api: api, auth: auth));
}

class AcadLinkApp extends StatefulWidget {
  const AcadLinkApp({super.key, required this.api, required this.auth});

  final ApiClient api;
  final AuthState auth;

  @override
  State<AcadLinkApp> createState() => _AcadLinkAppState();
}

class _AcadLinkAppState extends State<AcadLinkApp> {
  late final GoRouter _router = buildRouter(widget.auth);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness brightness) => ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3B82F6), brightness: brightness),
          inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
          useMaterial3: true,
        );

    return MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: widget.api),
        ChangeNotifierProvider<AuthState>.value(value: widget.auth),
      ],
      child: MaterialApp.router(
        title: 'AcadLink',
        debugShowCheckedModeBanner: false,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        routerConfig: _router,
      ),
    );
  }
}
