# Dépôt mobile

Ce dépôt peut être cloné, testé et versionné sans le dossier TailorWorkSpace parent. Les dépendances SDK/npm et l'API Supabase restent des dépendances normales. Les données métier et le schéma ne sont pas modifiés par la séparation Git.

Les tokens de design et les endpoints publics sont copiés et versionnés localement pour rendre chaque application autonome. Toute évolution commune doit être propagée explicitement et revue dans chaque dépôt. Aucun lien symbolique vers un autre dépôt n'est utilisé.

Branche locale : `main`. Un commit initial propre est créé après vérification. Aucun distant GitHub n'est créé ou inventé ; ajouter le distant correspondant lorsque vous l'aurez choisi. Les fichiers de comptes/mots de passe, caches, builds et APK sont exclus de Git.
