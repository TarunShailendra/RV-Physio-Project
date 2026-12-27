import 'dart:async';
import 'dart:convert';

// package:http arrives with supabase_flutter, which takes an http.Client for
// exactly this purpose. It is not listed in pubspec.yaml, hence the ignores.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Answers one request the app made to Supabase.
typedef FakeHandler = FutureOr<http.Response> Function(http.Request request);

/// A Supabase backend that lives in the test, so a suite can decide what the
/// auth and REST endpoints answer instead of every request failing.
///
/// Supabase is a singleton, so this is installed once per test file with
/// [installFakeSupabase] and reprogrammed per test through [handler].
class FakeSupabaseBackend {
  /// Called for every request. Unset, every request gets a 404.
  FakeHandler? handler;

  /// Every request made, in order.
  final List<http.Request> requests = [];

  late final http.Client client = MockClient((request) async {
    requests.add(request);
    final handle = handler;
    if (handle == null) return jsonResponse(request, 404, {'message': 'none'});
    return handle(request);
  });

  /// Requests to [path] with [method], e.g. `('POST', '/rest/v1/profiles')`.
  List<http.Request> requestsTo(String method, String path) => [
    for (final r in requests)
      if (r.method == method && r.url.path == path) r,
  ];

  void reset() {
    handler = null;
    requests.clear();
  }
}

/// Initialises Supabase against [FakeSupabaseBackend], with no stored session.
Future<FakeSupabaseBackend> installFakeSupabase() async {
  SharedPreferences.setMockInitialValues({});
  final backend = FakeSupabaseBackend();
  await Supabase.initialize(
    url: 'http://fake.supabase.test',
    anonKey: 'test-anon-key',
    httpClient: backend.client,
    authOptions: const FlutterAuthClientOptions(
      detectSessionInUri: false,
      localStorage: EmptyLocalStorage(),
      autoRefreshToken: false,
    ),
  );
  return backend;
}

http.Response jsonResponse(http.Request request, int status, Object? body) {
  return http.Response(
    body == null ? '' : jsonEncode(body),
    status,
    request: request,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      // Tells gotrue to read error codes from `code`, as current servers send.
      'x-supabase-api-version': '2024-01-01',
    },
  );
}

/// The auth record for a user, as gotrue returns it.
Map<String, dynamic> userJson(
  String id,
  String email, {
  Map<String, dynamic> metadata = const {},
  bool withIdentity = true,
}) => {
  'id': id,
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': email,
  'app_metadata': <String, dynamic>{},
  'user_metadata': metadata,
  'created_at': '2026-01-01T00:00:00Z',
  'identities': withIdentity
      ? [
          {
            'id': id,
            'user_id': id,
            'identity_id': id,
            'identity_data': {'sub': id, 'email': email},
            'provider': 'email',
            'created_at': '2026-01-01T00:00:00Z',
            'last_sign_in_at': '2026-01-01T00:00:00Z',
            'updated_at': '2026-01-01T00:00:00Z',
          },
        ]
      : <Object>[],
};

/// A session for a user, as gotrue returns it from sign-in.
Map<String, dynamic> sessionJson(String id, String email) => {
  'access_token': 'access-$id',
  'token_type': 'bearer',
  'expires_in': 3600,
  'expires_at': 4102444800,
  'refresh_token': 'refresh-$id',
  'user': userJson(id, email),
};

/// A gotrue error body, the shape `_handleError` in gotrue parses.
Map<String, dynamic> authError(String code, String message) => {
  'code': code,
  'msg': message,
};

/// Whether [request] is the password sign-in for [email].
bool isPasswordSignIn(http.Request request, [String? email]) {
  if (request.method != 'POST' || request.url.path != '/auth/v1/token') {
    return false;
  }
  if (email == null) return true;
  return (jsonDecode(request.body) as Map)['email'] == email;
}

/// Whether [request] reads or writes the profiles table.
bool isProfilesSelect(http.Request request) =>
    request.method == 'GET' && request.url.path == '/rest/v1/profiles';

bool isProfilesUpsert(http.Request request) =>
    request.method == 'POST' && request.url.path == '/rest/v1/profiles';

/// Lets queued microtasks and zero-delay timers run.
Future<void> settle([int rounds = 20]) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
