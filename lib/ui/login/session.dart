import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Sesi login driver lewat API backend (docs/openapi.yaml, tag `mobile`).
/// Pemilik project 2026-12-08: login API dulu (endpoint lain menyusul), sesi
/// disimpan (flutter_secure_storage), label "Personal Number (PN)", akun
/// selain driver ditolak. Token tidak pernah ditulis ke log.

/// Base URL API; ganti lewat `--dart-define=MOOVER_API=...`.
const apiBase = String.fromEnvironment(
  'MOOVER_API',
  defaultValue: 'https://moover-api.dinulfatahryan.my.id/api/v1',
);

/// Profil `MProfile` (snake_case dari server).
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

/// Error `MApiError`; [status] 0 = tidak terhubung.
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

  /// Bahasa Indonesia dari server, siap tampil.
  final String message;

  /// field (snake_case) → pesan; untuk pesan di bawah isian.
  final Map<String, String> fieldErrors;

  /// `request_id` server: dicocokkan backend dengan log server.
  final String? requestId;

  /// Pesan + alasan per field ("Data tidak valid. Foto selfie wajib
  /// diunggah."), untuk layar tanpa pesan di bawah isian.
  /// Galat server (5xx): kode laporan agar driver bisa melapor ke admin.
  String get detail => [
    message,
    for (final m in fieldErrors.values) m.endsWith('.') ? m : '$m.',
    if (status >= 500 && requestId != null) '(Kode: $requestId)',
  ].join(' ');

  @override
  String toString() => 'ApiException($status $code)'; // tanpa data pengguna
}

typedef ApiResponse = ({int status, Object? body});

/// Form multipart: isian teks + file (field, path). Field file boleh
/// berulang (nota reimburse 1–5 file).
typedef Multipart = ({
  Map<String, String> fields,
  List<(String, String)> files,
});

/// Satu panggilan HTTP (JSON atau [Multipart]); tes menggantinya.
typedef HttpCall = Future<ApiResponse> Function(
  String method,
  Uri uri, {
  Object? json,
  String? token,
  Multipart? form,
});

/// Penyimpanan kunci–nilai; tes memakai memori.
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

  /// Driver yang sedang login; null = belum/sudah logout.
  Driver? get driver => _driver;

  @visibleForTesting
  set driver(Driver? d) {
    _driver = d;
    notifyListeners();
  }

  /// Splash: pulihkan sesi tersimpan. Token kedaluwarsa diperbarui; gagal
  /// karena offline = sesi tetap (diperbarui di request berikutnya).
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
      if (e.status != 0) await _clear(); // refresh ditolak: login ulang
    }
  }

  /// POST /app/auth/login. Akun selain driver ditolak (pemilik project
  /// 2026-12-08); server sendiri menolak akun dashboard (NO_APP_ACCESS).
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

  /// POST /app/auth/logout lalu hapus sesi; gagal jaringan tetap keluar.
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

  /// Request terautentikasi (dipakai endpoint berikutnya). 401 = refresh
  /// sekali lalu ulangi; refresh ditolak = sesi dihapus.
  Future<Object?> authed(
    String method,
    String path, {
    Object? json,
    Multipart? form,
  }) async {
    if (_expired) await _renew();
    try {
      return await _call(method, path, json, token: _access, form: form);
    } on ApiException catch (e) {
      if (e.status != 401 || _refresh == null) rethrow;
      await _renew();
      return _call(method, path, json, token: _access, form: form);
    }
  }

  /// Semua halaman list `MPage` ([path] tanpa page/page_size), 100 per
  /// halaman. ponytail: maks. [maxPages] halaman (riwayat difilter di HP);
  /// lebih dari itu: muat per halaman saat digulir + filter di server.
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

  Future<void> _renew() async {
    final refresh = _refresh;
    if (refresh == null) {
      await _clear();
      throw const ApiException(
        401,
        'UNAUTHENTICATED',
        'Sesi berakhir, silakan login kembali.',
      );
    }
    try {
      final body = await _call('POST', '/app/auth/refresh', {
        'refresh_token': refresh,
      });
      _apply(body! as Map<String, Object?>);
      await _save();
    } on ApiException catch (e) {
      if (e.status != 0) await _clear();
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
      ).timeout(Duration(seconds: form == null ? 20 : 40)); // upload foto
    } on ApiException {
      rethrow;
    } on Object {
      throw ApiException.offline; // SocketException, timeout, TLS
    }
    if (r.status >= 200 && r.status < 300) return r.body;
    throw ApiException.fromBody(r.status, r.body);
  }

  void _apply(Map<String, Object?> m) {
    _access = m['access_token'] as String?;
    _refresh = m['refresh_token'] as String?;
    _expires = DateTime.tryParse('${m['expires_at']}');
    _driver = driverFromJson(m['driver']! as Map<String, Object?>);
  }

  Future<void> _save() => _store.write(
    jsonEncode({
      'access_token': _access,
      'refresh_token': _refresh,
      'expires_at': _expires?.toIso8601String(),
      'driver': driverToJson(_driver!),
    }),
  );

  Future<void> _clear({bool save = true}) async {
    _access = _refresh = null;
    _expires = null;
    _driver = null;
    if (save) {
      try {
        await _store.delete();
      } on Object catch (e) {
        debugPrint('Sesi gagal dihapus: ${e.runtimeType}');
      }
    }
    notifyListeners();
  }
}

/// Satu sesi untuk app; tes menggantinya.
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

/// HTTP sungguhan (dart:io). Publik hanya untuk tes multipart lokal.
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

/// multipart/form-data (RFC 7578). Tipe file dari ekstensi: .png, selain itu
/// JPEG (kamera). Nama file tanpa folder HP.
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
