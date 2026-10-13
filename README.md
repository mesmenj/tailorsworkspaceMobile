# TailorWorkSpace Mobile

Dépôt Git indépendant : Flutter offline-first, Riverpod, Drift/SQLite et Supabase.

```bash
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter run --dart-define-from-file=config/development.json
```

Les fichiers `design/tokens.json` et `config/environments/registry.json` sont locaux à ce dépôt. Génération : `python3 tools/generate_design_tokens.py` et `python3 tools/generate_environment_registry.py`. Les sorties Dart sont versionnées. La CI propre au mobile se trouve dans `.github/workflows/ci.yml`.

Les identifiants de développement sont locaux et ignorés par Git : `python3 tools/print_dev_login.py`. Ce fichier privé n'est pas disponible lors d'un clone ; utiliser un compte de recette fourni séparément. Première connexion avec Internet, puis essai en mode avion : créer/modifier, fermer et rouvrir, reconnecter, vérifier la synchronisation sans doublon.

Pour staging/production : `python3 tools/configure_environment.py ENV --project-ref REF --public-key CLE_PUBLIQUE`. Ne jamais partager un projet entre environnements. Aucun secret serveur dans le mobile.
