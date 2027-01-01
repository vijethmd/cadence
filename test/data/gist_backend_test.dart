import 'dart:convert';

import 'package:cadence/data/sync/gist_backend.dart';
import 'package:cadence/data/sync/sync_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response json(
  Object body, {
  int status = 200,
  Map<String, String> headers = const {},
}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json', ...headers},
);

void main() {
  test('finds the existing sync gist so a second device joins it', () async {
    final seen = <String>[];
    String? resolved;
    final backend = GistBackend(
      token: 't0ken',
      onGistResolved: (id) => resolved = id,
      client: MockClient((req) async {
        seen.add('${req.method} ${req.url.path}');
        expect(req.headers['Authorization'], 'Bearer t0ken');
        if (req.url.path == '/gists') {
          return json([
            {
              'id': 'other',
              'files': {'notes.txt': {}},
            },
            {
              'id': 'abc',
              'files': {GistBackend.fileName: {}},
            },
          ]);
        }
        return json(
          {
            'files': {
              GistBackend.fileName: {'content': '{"v":1}'},
            },
          },
          headers: {'etag': '"e1"'},
        );
      }),
    );
    final doc = await backend.pull();
    expect(doc!.content, '{"v":1}');
    expect(doc.etag, '"e1"');
    expect(resolved, 'abc');
    expect(seen, ['GET /gists', 'GET /gists/abc']);
  });

  test('creates a secret gist on first use', () async {
    Map<String, dynamic>? created;
    final backend = GistBackend(
      token: 't',
      client: MockClient((req) async {
        if (req.method == 'GET' && req.url.path == '/gists') return json([]);
        if (req.method == 'POST') {
          created = jsonDecode(req.body) as Map<String, dynamic>;
          return json({'id': 'new1'}, status: 201);
        }
        return json({});
      }),
    );
    await backend.push('{"v":1,"tasks":{}}');
    expect(created!['public'], isFalse);
    expect(backend.gistId, 'new1');
  });

  test('sends the etag and reports "not modified" as null', () async {
    final backend = GistBackend(
      token: 't',
      gistId: 'abc',
      client: MockClient((req) async {
        expect(req.headers['If-None-Match'], '"e1"');
        return http.Response('', 304);
      }),
    );
    expect(await backend.pull(etag: '"e1"'), isNull);
  });

  test('follows raw_url when GitHub truncates a large file', () async {
    final backend = GistBackend(
      token: 't',
      gistId: 'abc',
      client: MockClient((req) async {
        if (req.url.host == 'gist.githubusercontent.com') {
          return http.Response('FULL', 200);
        }
        return json({
          'files': {
            GistBackend.fileName: {
              'content': 'FU',
              'truncated': true,
              'raw_url': 'https://gist.githubusercontent.com/raw/abc',
            },
          },
        });
      }),
    );
    expect((await backend.pull())!.content, 'FULL');
  });

  test('push writes the snapshot into the sync file', () async {
    late Map<String, dynamic> body;
    final backend = GistBackend(
      token: 't',
      gistId: 'abc',
      client: MockClient((req) async {
        expect(req.method, 'PATCH');
        body = jsonDecode(req.body) as Map<String, dynamic>;
        return json({});
      }),
    );
    await backend.push('DATA');
    expect(body['files'][GistBackend.fileName]['content'], 'DATA');
  });

  group('errors become actionable messages', () {
    Future<SyncException> failure(http.Response res) async {
      final backend = GistBackend(
        token: 't',
        gistId: 'abc',
        client: MockClient((_) async => res),
      );
      try {
        await backend.push('x');
      } on SyncException catch (e) {
        return e;
      }
      fail('expected a SyncException');
    }

    test('bad token', () async {
      expect((await failure(http.Response('', 401))).kind, SyncFailure.auth);
    });

    test('rate limit', () async {
      final e = await failure(
        http.Response('', 403, headers: {'x-ratelimit-remaining': '0'}),
      );
      expect(e.kind, SyncFailure.rateLimited);
    });

    test('missing gist permission', () async {
      expect((await failure(http.Response('', 403))).kind, SyncFailure.auth);
    });

    test('no connection', () async {
      final backend = GistBackend(
        token: 't',
        gistId: 'abc',
        client: MockClient((_) async => throw http.ClientException('down')),
      );
      expect(
        () => backend.push('x'),
        throwsA(
          isA<SyncException>().having(
            (e) => e.kind,
            'kind',
            SyncFailure.network,
          ),
        ),
      );
    });
  });
}
