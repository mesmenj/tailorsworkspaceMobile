import 'dart:convert';
import 'environment_registry.dart';

void validatePublicConfiguration(String environment, String url, String key) {
  if (!environmentUrls.containsKey(environment) ||
      environmentUrls[environment] == null ||
      environmentUrls[environment] != url ||
      key.isEmpty) {
    throw const FormatException(
      'Configuration incompatible avec cet environnement.',
    );
  }
  if (key.startsWith('sb_publishable_')) return;
  try {
    final payload =
        jsonDecode(
              utf8.decode(
                base64Url.decode(base64Url.normalize(key.split('.')[1])),
              ),
            )
            as Map<String, dynamic>;
    if (payload['role'] != 'anon' ||
        (environmentProjectRefs[environment] != null &&
            payload['ref'] != environmentProjectRefs[environment])) {
      throw const FormatException();
    }
  } catch (_) {
    throw const FormatException('Clé publique Supabase invalide.');
  }
}
