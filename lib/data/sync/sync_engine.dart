import '../database.dart';
import 'sync_backend.dart';

class SyncResult {
  const SyncResult({required this.pulled, required this.pushed});

  /// Remote changes were merged into this device.
  final bool pulled;

  /// This device's changes were written to the remote.
  final bool pushed;
}

/// Two-way sync: pull the remote snapshot, merge it record by record, and
/// push only if this device now holds something the remote does not.
///
/// The remote has no compare-and-swap, so two devices pushing at once can
/// overwrite each other. That is safe here: every device keeps its own
/// records, notices on its next pass that the remote is missing them, and
/// pushes the merged result again. Because merging is commutative the
/// devices converge.
class SyncEngine {
  SyncEngine(this._db, this._backend);

  final Database _db;
  final SyncBackend _backend;
  String? _etag;
  String? _remoteCanonical;
  Future<SyncResult>? _running;

  /// Concurrent calls share one in-flight pass.
  Future<SyncResult> sync() => _running ??= _sync().whenComplete(() {
    _running = null;
  });

  Future<SyncResult> _sync() async {
    var pulled = false;
    final RemoteDoc? remote;
    try {
      remote = await _backend.pull(etag: _etag);
    } on UnsupportedSchema {
      throw const SyncException(
        SyncFailure.incompatible,
        'Another device is on a newer version of Cadence. Update this one to '
        'keep syncing.',
      );
    }
    if (remote != null) {
      final Map<String, dynamic> raw;
      try {
        raw = Database.decode(remote.content);
      } on UnsupportedSchema {
        throw const SyncException(
          SyncFailure.incompatible,
          'Another device is on a newer version of Cadence. Update this one '
          'to keep syncing.',
        );
      }
      pulled = await _db.merge(raw);
      _remoteCanonical = _db.canonical(raw);
      _etag = remote.etag;
    }

    await _db.purgeTombstones();
    final local = _db.encode();
    if (local == _remoteCanonical) {
      return SyncResult(pulled: pulled, pushed: false);
    }
    await _backend.push(local);
    _remoteCanonical = local;
    // Our write changed the document, so the old tag no longer describes it.
    _etag = null;
    return SyncResult(pulled: pulled, pushed: true);
  }
}
