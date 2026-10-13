import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../app/providers.dart';
import '../data/database.dart';
import '../design/tokens.dart';

const ink = TailorTokens.ink,
    gold = TailorTokens.gold,
    paper = TailorTokens.paper;

ThemeData tailorTheme() => ThemeData(
  useMaterial3: true,
  scaffoldBackgroundColor: paper,
  colorScheme: ColorScheme.fromSeed(
    seedColor: ink,
    primary: ink,
    secondary: gold,
    surface: paper,
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: paper,
    foregroundColor: ink,
    centerTitle: false,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(TailorTokens.radiiInput),
    ),
    contentPadding: const EdgeInsets.all(16),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 50),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TailorTokens.radiiInput),
      ),
    ),
  ),
);

class CustomerScreen extends ConsumerWidget {
  const CustomerScreen({super.key, this.onLogout, this.email = ''});
  final Future<void> Function()? onLogout;
  final String email;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customers = ref.watch(customersProvider);
    final engine = ref.watch(syncProvider);
    final pending = ref.watch(pendingProvider).valueOrNull ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            CircleAvatar(
              backgroundColor: ink,
              foregroundColor: gold,
              child: Text('T'),
            ),
            SizedBox(width: 12),
            Text(
              'TailorMaster',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 21),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Paramètres',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => _settings(context, ref, pending),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: engine.error != null
                        ? const Color(0xffffeee5)
                        : const Color(0xffe9f0e7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        engine.paused
                            ? Icons.cloud_off_outlined
                            : engine.working
                            ? Icons.sync
                            : Icons.check_circle_outline,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          engine.paused
                              ? 'Synchronisation en pause · carnet local'
                              : engine.working
                              ? 'Synchronisation en cours…'
                              : engine.error ??
                                    (pending > 0
                                        ? '$pending modification(s) en attente'
                                        : 'Carnet à jour'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      if (!engine.paused)
                        IconButton(
                          tooltip: 'Synchroniser',
                          onPressed: engine.working ? null : engine.sync,
                          icon: const Icon(Icons.refresh, size: 20),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Votre carnet clients',
                      style: TextStyle(
                        fontSize: 29,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      'Des relations qui durent, des détails conservés.',
                      style: TextStyle(color: Color(0xff52665f)),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      key: const Key('client-search'),
                      onChanged: (v) =>
                          ref.read(searchProvider.notifier).state = v,
                      decoration: const InputDecoration(
                        hintText: 'Nom, téléphone, email…',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: customers.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, s) => const Center(
                    child: Text(
                      'Impossible de lire le carnet local. Réessayez après redémarrage.',
                    ),
                  ),
                  data: (rows) => rows.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.people_outline,
                                  size: 56,
                                  color: ink,
                                ),
                                const SizedBox(height: 18),
                                const Text(
                                  'Votre prochain client commence ici.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Ajoutez sa fiche. Elle restera disponible sans connexion.',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 24),
                                FilledButton.icon(
                                  onPressed: () => _edit(context, ref),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Ajouter un client'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                          itemCount: rows.length,
                          itemBuilder: (context, index) {
                            final c = rows[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Material(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 9,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xffede9db),
                                    foregroundColor: ink,
                                    child: Text('${c.prenom[0]}${c.nom[0]}'),
                                  ),
                                  title: Text(
                                    '${c.prenom} ${c.nom}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(c.telephone),
                                  trailing: c.serverShadow != null
                                      ? const Icon(
                                          Icons.compare_arrows,
                                          color: Colors.deepOrange,
                                        )
                                      : c.syncError != null
                                      ? const Icon(
                                          Icons.error_outline,
                                          color: Colors.deepOrange,
                                        )
                                      : const Icon(Icons.chevron_right),
                                  onTap: () => _detail(context, ref, c),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: customers.valueOrNull?.isNotEmpty == true
          ? FloatingActionButton.extended(
              backgroundColor: ink,
              foregroundColor: Colors.white,
              onPressed: () => _edit(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Nouveau client'),
            )
          : null,
      bottomNavigationBar: const SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'Lot 2 · Carnet clients · SMS et paiements différés',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Color(0xff52665f)),
          ),
        ),
      ),
    );
  }

  void _settings(BuildContext context, WidgetRef ref, int pending) {
    final container = ProviderScope.containerOf(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, child) {
            final engine = ref.watch(syncProvider);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Votre atelier',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(email),
                    const SizedBox(height: 16),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mettre la synchronisation en pause'),
                      subtitle: const Text(
                        'Les sauvegardes restent locales. Pour un essai réseau réel, utilisez le mode avion.',
                      ),
                      value: engine.paused,
                      onChanged: engine.setPaused,
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Synchroniser maintenant'),
                      leading: const Icon(Icons.sync),
                      enabled: !engine.paused && !engine.working,
                      onTap: () => engine.sync(),
                    ),
                    if (onLogout != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Se déconnecter'),
                        leading: const Icon(Icons.logout),
                        onTap: () async {
                          final count =
                              (await ref.read(repositoryProvider).pending())
                                  .length;
                          if (!context.mounted) return;
                          if (count > 0) {
                            await showDialog<void>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text(
                                  'Des modifications restent à envoyer',
                                ),
                                content: Text(
                                  '$count opération(s) enregistrée(s). Synchronisez-les avant de vous déconnecter.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('Rester'),
                                  ),
                                ],
                              ),
                            );
                            return;
                          }
                          Navigator.pop(context);
                          await onLogout!();
                        },
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _detail(BuildContext context, WidgetRef ref, LocalCustomer c) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${c.prenom} ${c.nom}',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                Text(c.telephone),
                if (c.email.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(c.email),
                  ),
                const SizedBox(height: 24),
                const Text(
                  'Notes',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(c.notes.isEmpty ? 'Aucune note pour le moment.' : c.notes),
                const SizedBox(height: 24),
                if (c.syncError != null)
                  Container(
                    padding: const EdgeInsets.all(14),
                    color: const Color(0xffffeee5),
                    child: Text(
                      c.serverShadow != null
                          ? 'Une autre version de cette fiche existe. Comparez avant de choisir.'
                          : 'Modification conservée, statut : ${c.syncError}',
                    ),
                  ),
                const SizedBox(height: 16),
                if (c.serverShadow != null)
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _conflict(context, ref, c);
                    },
                    icon: const Icon(Icons.compare_arrows),
                    label: const Text('Comparer les versions'),
                  )
                else
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _edit(context, ref, c);
                    },
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Modifier la fiche'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    LocalCustomer? c,
  ]) async {
    final container = ProviderScope.containerOf(context);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UncontrolledProviderScope(
          container: container,
          child: CustomerForm(customer: c),
        ),
      ),
    );
  }

  void _conflict(BuildContext context, WidgetRef ref, LocalCustomer c) {
    final server = jsonDecode(c.serverShadow!);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Comparer les versions'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Sur cet appareil',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                '${c.prenom} ${c.nom}\n${c.telephone}\n${c.email}\n${c.notes}',
              ),
              const Divider(height: 32),
              const Text(
                'Version Supabase',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                server == null
                    ? 'Client distant manquant.'
                    : '${server['prenom']} ${server['nom']}\n${server['telephone']}\n${server['email']}\n${server['notes']}',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Plus tard'),
          ),
          TextButton(
            onPressed: server == null
                ? null
                : () async {
                    await ref
                        .read(repositoryProvider)
                        .resolve(c.id, keepLocal: false);
                    if (ctx.mounted) Navigator.pop(ctx);
                    await ref.read(syncProvider).sync();
                  },
            child: const Text('Garder Supabase'),
          ),
          FilledButton(
            onPressed: server == null
                ? null
                : () async {
                    await ref
                        .read(repositoryProvider)
                        .resolve(c.id, keepLocal: true);
                    if (ctx.mounted) Navigator.pop(ctx);
                    await ref.read(syncProvider).sync();
                  },
            child: const Text('Garder ma version'),
          ),
        ],
      ),
    );
  }
}

class CustomerForm extends ConsumerStatefulWidget {
  const CustomerForm({super.key, this.customer});
  final LocalCustomer? customer;
  @override
  ConsumerState<CustomerForm> createState() => _CustomerFormState();
}

class _CustomerFormState extends ConsumerState<CustomerForm> {
  final form = GlobalKey<FormState>();
  late final TextEditingController nom, prenom, phone, email, notes;
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    final c = widget.customer;
    nom = TextEditingController(text: c?.nom ?? '');
    prenom = TextEditingController(text: c?.prenom ?? '');
    phone = TextEditingController(text: c?.telephone ?? '+237');
    email = TextEditingController(text: c?.email ?? '');
    notes = TextEditingController(text: c?.notes ?? '');
  }

  @override
  void dispose() {
    for (final c in [nom, prenom, phone, email, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.customer == null ? 'Nouveau client' : 'Modifier le client',
      ),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Form(
          key: form,
          child: ListView(
            key: const Key('client-form-scroll'),
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Les détails font la différence.',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Votre fiche est d’abord enregistrée sur cet appareil.',
              ),
              const SizedBox(height: 24),
              _field('Prénom', prenom, 'client-prenom', maxLength: 100),
              _field('Nom', nom, 'client-nom', maxLength: 100),
              _field(
                'Téléphone international',
                phone,
                'client-phone',
                keyboard: TextInputType.phone,
                validator: (v) =>
                    RegExp(
                      r'^\+[1-9][0-9]{7,14}$',
                    ).hasMatch(v?.replaceAll(' ', '') ?? '')
                    ? null
                    : 'Exemple : +237690123456',
              ),
              _field(
                'Email (facultatif)',
                email,
                'client-email',
                keyboard: TextInputType.emailAddress,
                validator: (v) =>
                    v == null ||
                        v.trim().isEmpty ||
                        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v.trim())
                    ? null
                    : 'Email invalide',
              ),
              _field(
                'Notes (facultatif)',
                notes,
                'client-notes',
                lines: 4,
                maxLength: 4000,
                validator: (_) => null,
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              FilledButton.icon(
                key: const Key('save-client'),
                onPressed: saving ? null : _save,
                icon: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
                label: const Text('Enregistrer le client'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget _field(
    String label,
    TextEditingController controller,
    String key, {
    TextInputType? keyboard,
    int lines = 1,
    int? maxLength,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: TextFormField(
      key: Key(key),
      controller: controller,
      keyboardType: keyboard,
      maxLines: lines,
      maxLength: maxLength,
      decoration: InputDecoration(labelText: label),
      validator:
          validator ??
          (v) => v == null || v.trim().isEmpty ? 'Champ requis' : null,
    ),
  );
  Future<void> _save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ref
          .read(repositoryProvider)
          .save(
            id: widget.customer?.id,
            nom: nom.text,
            prenom: prenom.text,
            telephone: phone.text,
            email: email.text,
            notes: notes.text,
          );
      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message
              : 'Échec de la sauvegarde locale. Votre saisie est conservée.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
}
