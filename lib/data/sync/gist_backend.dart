import 'dart:convert';

import 'package:http/http.dart' as http;

import 'sync_backend.dart';

/// Stores the snapshot as one file in a secret GitHub gist in the user's own
/// account. Works from every platform, including the browser, with no server
/// to run: all it needs is a token with the `gist` scope.
class GistBackend implements SyncBackend {
  GistBackend({
    required this.token,
    this.gistId,
    http.Client? client,
    this.onGistResolved,
  }) : _client = client ?? http.Client();

  static const fileName = 'cadence-sync.json';
  static const _api = 'https://api.github.com';

  final String token;
  String? gistId;
  final http.Client _client;

  /// Called once the gist id is known so it can be remembered.
  final void Function(String gistId)? onGistResolved;

  Map<String, String> get _headers => {
    'Authorization': 'Bearer $token',
    'Accept': 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
  };

  @override
  Future<RemoteDoc?> pull({String? etag}) async {
    final id = await _resolveGist();
    // Without an etag we want the true latest copy, so step around any HTTP
    // cache between us and GitHub.
    final uri = etag == null
        ? Uri.parse(
            '$_api/gists/$id?_=${DateTime.now().millisecondsSinceEpoch}',
          )
        : Uri.parse('$_api/gists/$id');
    final res = await _send(
      () => _client.get(uri, headers: {..._headers, 'If-None-Match': ?etag}),
    );
    if (res.statusCode == 304) return null;
    if (res.statusCode == 404) {
      // The gist was deleted out from under us; start a fresh one next time.
      gistId = null;
      throw const SyncException(
        SyncFailure.unknown,
        'The sync gist no longer exists. Sync again to create a new one.',
      );
    }
    _check(res);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final file = (body['files'] as Map?)?[fileName] as Map?;
    var content = file?['content'] as String? ?? '';
    if (file?['truncated'] == true && file?['raw_url'] is String) {
      final raw = await _send(
        () => _client.get(Uri.parse(file!['raw_url'] as String)),
      );
      _check(raw);
      content = raw.body;
    }
    return RemoteDoc(content, etag: res.headers['etag']);
  }

  @override
  Future<void> push(String content) async {
    final id = await _resolveGist();
    final res = await _send(
      () => _client.patch(
        Uri.parse('$_api/gists/$id'),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'files': {
            fileName: {'content': content},
          },
        }),
      ),
    );
    _check(res);
  }

  /// Finds this account's sync gist, creating it on first use. A second
  /// device given the same token lands on the same gist automatically.
  Future<String> _resolveGist() async {
    final known = gistId;
    if (known != null && known.isNotEmpty) return known;
    for (var page = 1; page <= 5; page++) {
      final res = await _send(
        () => _client.get(
          Uri.parse('$_api/gists?per_page=100&page=$page'),
          headers: _headers,
        ),
      );
      _check(res);
      final list = jsonDecode(res.body) as List;
      for (final gist in list) {
        if (((gist as Map)['files'] as Map?)?.containsKey(fileName) ?? false) {
          return _remember(gist['id'] as String);
        }
      }
      if (list.length < 100) break;
    }
    final res = await _send(
      () => _client.post(
        Uri.parse('$_api/gists'),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'description': 'Cadence sync data (managed by the Cadence app)',
          'public': false,
          'files': {
            fileName: {'content': '{"v":1}'},
          },
        }),
      ),
    );
    _check(res);
    return _remember((jsonDecode(res.body) as Map)['id'] as String);
  }

  String _remember(String id) {
    gistId = id;
    onGistResolved?.call(id);
    return id;
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(const Duration(seconds: 20));
    } on SyncException {
      rethrow;
    } catch (_) {
      throw const SyncException(
        SyncFailure.network,
        'Could not reach GitHub. Check your connection.',
      );
    }
  }

  void _check(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    if (res.statusCode == 401) {
      throw const SyncException(
        SyncFailure.auth,
        'GitHub rejected the token. Check that it is valid.',
      );
    }
    if (res.statusCode == 403 || res.statusCode == 429) {
      if (res.headers['x-ratelimit-remaining'] == '0' ||
          res.statusCode == 429) {
        throw const SyncException(
          SyncFailure.rateLimited,
          'GitHub rate limit reached. Sync will resume shortly.',
        );
      }
      throw const SyncException(
        SyncFailure.auth,
        'The token is missing the "gist" permission.',
      );
    }
    if (res.statusCode == 404) {
      throw const SyncException(
        SyncFailure.auth,
        'GitHub could not find the gist. The token may lack the "gist" '
        'permission.',
      );
    }
    throw SyncException(
      SyncFailure.unknown,
      'GitHub returned an unexpected error (${res.statusCode}).',
    );
  }

  void close() => _client.close();
}
