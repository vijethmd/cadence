/// The remote copy of the data and the tag identifying that version.
class RemoteDoc {
  const RemoteDoc(this.content, {this.etag});
  final String content;
  final String? etag;
}

enum SyncFailure { auth, network, rateLimited, incompatible, unknown }

class SyncException implements Exception {
  const SyncException(this.kind, this.message);
  final SyncFailure kind;
  final String message;

  @override
  String toString() => message;
}

/// Where the shared snapshot lives. The app only needs "read the document"
/// and "replace the document", so a different service (Firebase, WebDAV, a
/// self-hosted server) can be dropped in by implementing this.
abstract interface class SyncBackend {
  /// Returns null when the document has not changed since [etag].
  Future<RemoteDoc?> pull({String? etag});

  Future<void> push(String content);
}
