import 'dart:async';
import 'package:flutter/foundation.dart';
import 'customer_repository.dart';
import 'remote_gateway.dart';

class SyncEngine extends ChangeNotifier {
  SyncEngine(this.repository, this.remote);
  final CustomerRepository repository;
  final RemoteGateway remote;
  bool paused = false;
  bool working = false;
  String? error;
  DateTime? lastSuccess;
  Future<void>? _running;
  Timer? _retry;
  int _failures = 0;
  bool _closed = false;

  void setPaused(bool value) {
    paused = value;
    _retry?.cancel();
    notifyListeners();
    if (!paused) unawaited(sync());
  }

  Future<void> sync() {
    if (_closed || paused) return Future.value();
    if (_running != null) return _running!;
    final future = _run();
    _running = future;
    return future.whenComplete(() => _running = null);
  }

  Future<void> _run() async {
    working = true;
    error = null;
    notifyListeners();
    try {
      final atelier = await remote.ensureAtelier().timeout(
        const Duration(seconds: 15),
      );
      if (_closed) return;
      final generation = (atelier['generation'] as num).toInt();
      final known = await repository.meta('generation');
      if (known != null && int.parse(known) != generation) {
        throw const FormatException(
          'Le carnet a été réinitialisé ailleurs. Les modifications locales sont conservées ; réconciliation nécessaire.',
        );
      }
      await repository.setMeta('generation', '$generation');
      await repository.setMeta('atelier_id', atelier['id'] as String);
      var processed = 0;
      while (!paused && !_closed && processed < 100) {
        final op = await repository.nextReady();
        if (op == null) break;
        final response = await remote
            .push(op, generation)
            .timeout(const Duration(seconds: 15));
        if (_closed) return;
        final status = response['status'];
        if (status == 'applied' || status == 'already_applied') {
          await repository.acknowledge(
            op,
            Map<String, dynamic>.from(response['server'] as Map),
          );
        } else {
          await repository.reject(op, response);
          if (status != 'conflict') {
            error = 'Modification conservée : ${response['message'] ?? status}';
          }
        }
        processed++;
      }
      var hasMore = true;
      while (hasMore && !paused && !_closed) {
        final cursor = int.parse(await repository.meta('cursor') ?? '0');
        final response = await remote
            .pull(cursor, generation)
            .timeout(const Duration(seconds: 15));
        if (_closed) return;
        if (response['status'] != 'ok') {
          throw FormatException(
            'Synchronisation à vérifier : ${response['status']}',
          );
        }
        await repository.applyPull(
          (response['changes'] as List)
              .map((r) => Map<String, dynamic>.from(r as Map))
              .toList(),
          (response['cursor'] as num).toInt(),
        );
        hasMore = response['has_more'] as bool;
      }
      if (!paused) {
        lastSuccess = DateTime.now();
        _failures = 0;
      }
      // More than a bounded batch: schedule continuation rather than block UI indefinitely.
      if (processed == 100 && !paused) _schedule(const Duration(seconds: 1));
    } catch (e) {
      if (_closed) return;
      error = e is FormatException
          ? e.message
          : 'Serveur momentanément inaccessible. Votre carnet reste enregistré sur cet appareil.';
      _failures++;
      if (e is! FormatException && !paused) {
        _schedule(
          Duration(seconds: (2 << (_failures.clamp(0, 5))).clamp(4, 60)),
        );
      }
    } finally {
      if (!_closed) {
        working = false;
        notifyListeners();
      }
    }
  }

  void _schedule(Duration duration) {
    _retry?.cancel();
    _retry = Timer(duration, () => unawaited(sync()));
  }

  Future<void> stop() async {
    _closed = true;
    _retry?.cancel();
    await _running;
  }

  @override
  void dispose() {
    _closed = true;
    _retry?.cancel();
    super.dispose();
  }
}
