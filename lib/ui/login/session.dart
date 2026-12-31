import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const apiBase = String.fromEnvironment(
  'MOOVER_API',
  defaultValue: 'https://moover-api.dinulfatahryan.my.id/api/v1',
);

typedef Driver = ({
  String id,
  String employeeId,
  String name,
  String email,
  String? phone,
  String? photoUrl,
});

Driver driverFromJson(Map<String, Object?> j) => (
  id: j['id']! as String,
  employeeId: j['employee_id']! as String,
  name: j['name']! as String,
  email: (j['email'] as String?) ?? '',
  phone: j['phone'] as String?,
  photoUrl: j['photo_url'] as String?,
);

Map<String, Object?> driverToJson(Driver d) => {
  'id': d.id,
  'employee_id': d.employeeId,
  'name': d.name,
  'email': d.email,
  'phone': d.phone,
  'photo_url': d.photoUrl,
};

class ApiException implements Exception {
  const ApiException(
    this.status,
    this.code,
    this.message, [
    this.fieldErrors = const {},
    this.requestId,
  ]);

  factory ApiException.fromBody(int status, Object? body) => switch (body) {
    {'code': final String code, 'message': final String message} =>
      ApiException(status, code, message, {
        for (final e in (body['field_errors'] as List?) ?? const [])
          if (e case {'field': final String f, 'message': final String m}) f: m,
      }, body['request_id'] as String?),
    _ => ApiException(status, 'UNKNOWN', 'Terjadi kesalahan. Coba lagi.'),
  };

  static const offline = ApiException(
    0,
    'OFFLINE',
    'Tidak dapat terhubung. Periksa koneksi internet.',
  );

  final int status;
  final String code;

  final String message;

  final Map<String, String> fieldErrors;

  final String? requestId;

  String get detail => [
    message,
    for (final m in fieldErrors.values) m.endsWith('.') ? m : '$m.',
    if (status >= 500 && requestId != null) '(Kode: $requestId)',
  ].join(' ');

  @override
  String toString() => 'ApiException($status $code)';
}

typedef ApiResponse = ({int status, Object? body});

typedef Multipart = ({
  Map<String, String> fields,
  List<(String, String)> files,
});

typedef HttpCall = Future<ApiResponse> Function(
  String method,
  Uri uri, {
  Object? json,
  String? token,
  Multipart? form,
});

typedef SessionStore = ({
  Future<String?> Function() read,
  Future<void> Function(String) write,
  Future<void> Function() delete,
});

class Session extends ChangeNotifier {
  Session({HttpCall? http, SessionStore? store})
    : _http = http ?? ioCall,
      _store = store ?? _secureStore();

  final HttpCall _http;
  final SessionStore _store;

  Driver? _driver;
  String? _access, _refresh;
  DateTime? _expires;

  Driver? get driver => _driver;

  bool _ended = false;

  /// Sesi berakhir sendiri (token ditolak server), bukan karena logout.
  bool get ended => _ended;

  static const endedError = ApiException(
    401,
    'UNAUTHENTICATED',
    'Sesi berakhir, silakan login kembali.',
  );

  @visibleForTesting
  set driver(Driver? d) {
    _driver = d;
    notifyListeners();
  }

  Future<void> restore() async {
    try {
      final raw = await _store.read();
      if (raw == null) return await _clear(save: false);
      _apply(jsonDecode(raw) as Map<String, Object?>);
    } on Object catch (e) {
      debugPrint('Sesi tersimpan tidak terbaca: ${e.runtimeType}');
      return _clear();
    }
    if (!_expired) return;
    try {
      await _renew();
    } on ApiException catch (e) {
      debugPrint('Sesi belum diperbarui: ${e.status} ${e.code}');
    }
  }

  Future<void> login(String personalNumber, String password) async {
    final body = await _call('POST', '/app/auth/login', {
      'employee_id': personalNumber.trim(),
      'password': password,
    });
    final map = body! as Map<String, Object?>;
    if ((map['driver'] as Map?)?['role'] != 'driver') {
      unawaited(
        _http(
          'POST',
          Uri.parse('$apiBase/app/auth/logout'),
          token: map['access_token'] as String?,
        ).catchError((_) => (status: 0, body: null)),
      );
      throw const ApiException(
        403,
        'NOT_DRIVER',
        'Akun ini bukan akun driver. Masuk dengan akun driver.',
      );
    }
    _apply(map);
    await _save();
    notifyListeners();
  }

  Future<void> logout() async {
    final token = _access;
    await _clear();
    if (token == null) return;
    try {
      await _http('POST', Uri.parse('$apiBase/app/auth/logout'), token: token);
    } on Object catch (e) {
      debugPrint('Logout server gagal: ${e.runtimeType}');
    }
  }

  Future<Object?> authed(
    String method,
    String path, {
    Object? json,
    Multipart? form,
  }) async {
    if (_expired) await _renew();
    final sent = _access;
    try {
      return await _call(method, path, json, token: sent, form: form);
    } on ApiException catch (e) {
      if (e.status != 401 || _refresh == null) rethrow;
      if (_access == sent) await _renew();
      return _call(method, path, json, token: _access, form: form);
    }
  }

  Future<List<Object?>> allPages(String path, {int maxPages = 20}) async {
    final sep = path.contains('?') ? '&' : '?';
    final all = <Object?>[];
    for (var page = 1; page <= maxPages; page++) {
      final j =
          await authed('GET', '$path${sep}page=$page&page_size=100') as Map;
      final items = j['items'] as List;
      all.addAll(items);
      if (items.length < 100 || all.length >= (j['total'] as num)) break;
    }
    return all;
  }

  bool get _expired =>
      _expires != null &&
      DateTime.now().isAfter(_expires!.subtract(const Duration(minutes: 1)));

  Future<void>? _renewing;

  /// Wajib satu refresh untuk semua request bersamaan: refresh token sekali
  /// pakai, refresh kedua ditolak 401 dan driver ter-logout sendiri (bug).
  Future<void> _renew() =>
      _renewing ??= _renewOnce().whenComplete(() => _renewing = null);

  Future<void> _renewOnce() async {
    final refresh = _refresh;
    if (refresh == null) {
      await _clear(ended: true);
      throw endedError;
    }
    try {
      final body = await _call('POST', '/app/auth/refresh', {
        'refresh_token': refresh,
      });
      if (_refresh != refresh) throw endedError;
      _apply(body! as Map<String, Object?>);
      await _save();
    } on ApiException catch (e) {
      if (_refresh == refresh && (e.status == 401 || e.status == 403)) {
        await _clear(ended: true);
      }
      rethrow;
    }
  }

  Future<Object?> _call(
    String method,
    String path,
    Object? json, {
    String? token,
    Multipart? form,
  }) async {
    final ApiResponse r;
    try {
      r = await _http(
        method,
        Uri.parse('$apiBase$path'),
        json: json,
        token: token,
        form: form,
      ).timeout(Duration(seconds: form == null ? 20 : 40));
    } on ApiException {
      rethrow;
    } on Object {
      throw ApiException.offline;
    }
    if (r.status >= 200 && r.status < 300) return r.body;
    throw ApiException.fromBody(r.status, r.body);
  }

  void _apply(Map<String, Object?> m) {
    _access = m['access_token'] as String?;
    _refresh = m['refresh_token'] as String?;
    _expires = DateTime.tryParse('${m['expires_at']}');
    _driver = driverFromJson(m['driver']! as Map<String, Object?>);
    _ended = false;
  }

  Future<void> _save() => _store.write(
    jsonEncode({
      'access_token': _access,
      'refresh_token': _refresh,
      'expires_at': _expires?.toIso8601String(),
      'driver': driverToJson(_driver!),
    }),
  );

  Future<void> _clear({bool save = true, bool ended = false}) async {
    _access = _refresh = null;
    _expires = null;
    _driver = null;
    _ended = ended;
    notifyListeners();
    if (save) {
      try {
        await _store.delete();
      } on Object catch (e) {
        debugPrint('Sesi gagal dihapus: ${e.runtimeType}');
      }
    }
  }
}

Session session = Session();

SessionStore _secureStore() {
  const storage = FlutterSecureStorage();
  const key = 'moover_session';
  return (
    read: () => storage.read(key: key),
    write: (v) => storage.write(key: key, value: v),
    delete: () => storage.delete(key: key),
  );
}

@visibleForTesting
Future<ApiResponse> ioCall(
  String method,
  Uri uri, {
  Object? json,
  String? token,
  Multipart? form,
}) async {
  final client = HttpClient()
    ..userAgent = 'Moover/1.0 (com.siagaabdiutama.moover)'
    ..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.openUrl(method, uri);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (token != null) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (json != null) {
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(json)));
    }
    if (form != null) await _writeMultipart(req, form);
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    return (
      status: res.statusCode,
      body: text.isEmpty ? null : jsonDecode(text),
    );
  } finally {
    client.close();
  }
}

Future<void> _writeMultipart(HttpClientRequest req, Multipart form) async {
  final boundary = 'moover-${DateTime.now().microsecondsSinceEpoch}';
  req.headers.contentType = ContentType(
    'multipart',
    'form-data',
    parameters: {'boundary': boundary},
  );
  void text(String s) => req.add(utf8.encode(s));
  for (final MapEntry(:key, :value) in form.fields.entries) {
    text(
      '--$boundary\r\nContent-Disposition: form-data; name="$key"\r\n\r\n'
      '$value\r\n',
    );
  }
  for (final (key, path) in form.files) {
    final name = path.split(Platform.pathSeparator).last;
    final type = name.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';
    text(
      '--$boundary\r\nContent-Disposition: form-data; name="$key"; '
      'filename="$name"\r\nContent-Type: image/$type\r\n\r\n',
    );
    req.add(await File(path).readAsBytes());
    text('\r\n');
  }
  text('--$boundary--\r\n');
}
