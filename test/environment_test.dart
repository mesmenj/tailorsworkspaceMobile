import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:tailor_workspace/config/environment.dart';
import 'package:tailor_workspace/config/environment_registry.dart';

void main() {
  String key(String role, [String? ref]) =>
      'header.${base64Url.encode(utf8.encode(jsonEncode({'role': role, 'ref': ref ?? environmentProjectRefs['development']})))}.signature';
  final url = environmentUrls['development']!;
  test('Configuration dev publique explicite acceptée', () {
    expect(
      () => validatePublicConfiguration('development', url, key('anon')),
      returnsNormally,
    );
  });
  test('Clé serveur refusée dans le mobile', () {
    expect(
      () =>
          validatePublicConfiguration('development', url, key('service_role')),
      throwsFormatException,
    );
    expect(
      () => validatePublicConfiguration('development', url, 'sb_secret_test'),
      throwsFormatException,
    );
  });
  test('Production ne réutilise pas automatiquement le projet dev', () {
    expect(
      () => validatePublicConfiguration('production', url, key('anon')),
      throwsFormatException,
    );
    expect(
      () => validatePublicConfiguration('', url, key('anon')),
      throwsFormatException,
    );
  });
  test('URL et clé doivent provenir du même projet déclaré', () {
    expect(
      () => validatePublicConfiguration(
        'development',
        'https://wrong.supabase.co',
        key('anon'),
      ),
      throwsFormatException,
    );
    expect(
      () =>
          validatePublicConfiguration('development', url, key('anon', 'wrong')),
      throwsFormatException,
    );
  });
}
