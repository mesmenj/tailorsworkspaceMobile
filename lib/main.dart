import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/providers.dart';
import 'auth/secure_session.dart';
import 'config/environment.dart';
import 'data/customer_repository.dart';
import 'data/database.dart';
import 'data/remote_gateway.dart';
import 'data/sync_engine.dart';
import 'ui/customer_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_ANON_KEY');
  const environment = String.fromEnvironment('APP_ENV');
  try {
    validatePublicConfiguration(environment, url, key);
  } on FormatException {
    runApp(
      MaterialApp(
        theme: tailorTheme(),
        home: const Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Configuration Supabase manquante. Lancez Flutter avec --dart-define-from-file=config/development.json.',
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  await Supabase.initialize(
    url: url,
    publishableKey: key,
    authOptions: const FlutterAuthClientOptions(
      localStorage: SecureSessionStorage(),
    ),
  );
  runApp(const ProviderScope(child: TailorApp()));
}

class TailorApp extends StatefulWidget {
  const TailorApp({super.key});
  @override
  State<TailorApp> createState() => _TailorAppState();
}

class _TailorAppState extends State<TailorApp> {
  late final StreamSubscription<AuthState> auth;
  String? userId;
  @override
  void initState() {
    super.initState();
    userId = Supabase.instance.client.auth.currentUser?.id;
    auth = Supabase.instance.client.auth.onAuthStateChange.listen((event) {
      final id = event.session?.user.id;
      if (id != userId && mounted) setState(() => userId = id);
    });
  }

  @override
  void dispose() {
    auth.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'TailorMaster',
    debugShowCheckedModeBanner: false,
    theme: tailorTheme(),
    home: userId == null
        ? const LoginScreen()
        : AccountScope(key: ValueKey(userId), userId: userId!),
  );
}

class AccountScope extends StatefulWidget {
  const AccountScope({super.key, required this.userId});
  final String userId;
  @override
  State<AccountScope> createState() => _AccountScopeState();
}

class _AccountScopeState extends State<AccountScope>
    with WidgetsBindingObserver {
  late final AppDatabase db;
  late final CustomerRepository repository;
  late final SyncEngine engine;
  StreamSubscription<List<ConnectivityResult>>? connectivity;
  StreamSubscription<int>? queue;
  Timer? timer;
  bool foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    db = AppDatabase(widget.userId);
    repository = CustomerRepository(db);
    engine = SyncEngine(repository, SupabaseGateway(Supabase.instance.client));
    connectivity = Connectivity().onConnectivityChanged.listen((value) {
      if (foreground && !value.contains(ConnectivityResult.none)) {
        unawaited(engine.sync());
      }
    });
    queue = repository.watchPending().listen((count) {
      if (count > 0 && foreground) unawaited(engine.sync());
    });
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (foreground) unawaited(engine.sync());
    });
    unawaited(engine.sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) unawaited(engine.sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    connectivity?.cancel();
    queue?.cancel();
    timer?.cancel();
    unawaited(
      engine.stop().whenComplete(() async {
        await db.close();
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      repositoryProvider.overrideWithValue(repository),
      syncProvider.overrideWith((ref) => engine),
      searchProvider.overrideWith((ref) => ''),
    ],
    child: CustomerScreen(
      email: Supabase.instance.client.auth.currentUser?.email ?? '',
      onLogout: () async {
        await engine.stop();
        await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
      },
    ),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(
                  radius: 29,
                  backgroundColor: ink,
                  foregroundColor: gold,
                  child: Text(
                    'T',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 30),
                const Text(
                  'Votre atelier\ncommence ici.',
                  style: TextStyle(
                    fontSize: 37,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Connexion de développement par email. Les SMS et les paiements seront ajoutés plus tard.',
                  style: TextStyle(color: Color(0xff52665f), height: 1.6),
                ),
                const SizedBox(height: 30),
                TextField(
                  key: const Key('login-email'),
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.username],
                  decoration: const InputDecoration(
                    labelText: 'Email de développement',
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  key: const Key('login-password'),
                  controller: password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: const InputDecoration(labelText: 'Mot de passe'),
                ),
                const SizedBox(height: 18),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: busy ? null : _login,
                    child: Text(busy ? 'Connexion…' : 'Ouvrir mon atelier'),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Après la première connexion, votre carnet reste accessible hors ligne sur cet appareil.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xff52665f),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  Future<void> _login() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email.text.trim(),
        password: password.text,
      );
    } on AuthException {
      if (mounted) {
        setState(
          () => error = 'Identifiants incorrects ou compte indisponible.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Connexion impossible. Vérifiez votre accès Internet.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
