import 'package:moover/ui/login/session.dart';

// Server palsu untuk tes: bentuk respons = server asli (diuji langsung
// 2026-12-08, akun DRV001). Tidak ada panggilan jaringan di tes.

const fakePn = 'DRV001';
const fakePassword = 'uji-sandi-aman';
const fakeEmployeePn = 'EMP001';

Map<String, Object?> fakeDriverJson({String role = 'driver'}) => {
  'id': 'DRV-001',
  'employee_id': role == 'driver' ? fakePn : fakeEmployeePn,
  'name': role == 'driver' ? 'Driver Uji' : 'Pegawai Uji',
  'email': '',
  'phone': '081200000000',
  'photo_url': null,
  'role': role,
};

Map<String, Object?> fakeSessionJson({
  String role = 'driver',
  String access = 'akses-1',
  String refresh = 'segar-1',
  Duration valid = const Duration(hours: 12),
}) => {
  'access_token': access,
  'refresh_token': refresh,
  'expires_at': DateTime.now().add(valid).toIso8601String(),
  'driver': fakeDriverJson(role: role),
};

ApiResponse err(int status, String code, String message, [List? fields]) => (
  status: status,
  body: {
    'status': status,
    'code': code,
    'message': message,
    'field_errors': ?fields,
    'request_id': 'uji',
  },
);

// Bentuk = respons server asli 2026-12-17 (nilai fiktif).
const fakeVehicleJson = {
  'id': 'VH-001',
  'model': 'Mobil Uji Zenix',
  'plate_number': 'B 1111 UJI',
  'capacity': 7,
  'photo_url': null,
};

const fakeReferenceJson = {
  'operating_hours': {'start': '08:00', 'end': '17:00'},
  'daily_trip_target': 2,
  'cancel_reasons': ['Alasan uji A', 'Alasan uji B'],
  'report_categories': ['Kategori uji 1', 'Kategori uji 2'],
  'reimbursement_categories': [
    {'code': 'CAT-TOL', 'label': 'Tol'},
  ],
};

const fakeSupportJson = {
  'faqs': [
    {'question': 'Pertanyaan uji?', 'answer': 'Jawaban uji.'},
  ],
  'contacts': <Object?>[],
};

/// Catatan panggilan: (method, path, json, token).
typedef Call = (String, String, Object?, String?);

class FakeApi {
  final calls = <Call>[];
  bool offline = false;

  /// URI lengkap panggilan terakhir (query page/page_size).
  String? lastUri;

  /// Respons khusus per path; null = perilaku bawaan.
  final overrides = <String, ApiResponse Function(Object? json)>{};

  Future<ApiResponse> call(
    String method,
    Uri uri, {
    Object? json,
    String? token,
    Multipart? form,
  }) async {
    final path = uri.path.replaceFirst('/api/v1', '');
    calls.add((method, path, json ?? form, token));
    lastUri = uri.toString();
    if (offline) throw Exception('SocketException: tidak ada jaringan');
    if (overrides[path] case final o?) return o(json ?? form);
    switch (path) {
      case '/app/auth/login':
        final m = json! as Map;
        final pn = m['employee_id'] as String? ?? '';
        final pw = m['password'] as String? ?? '';
        if (pn.isEmpty || pw.isEmpty) {
          return err(422, 'VALIDATION', 'Data tidak valid.', [
            if (pn.isEmpty) {'field': 'employee_id', 'message': 'Wajib diisi'},
            if (pw.isEmpty) {'field': 'password', 'message': 'Wajib diisi'},
          ]);
        }
        if (pw != fakePassword) {
          return err(
            401,
            'INVALID_CREDENTIALS',
            'Personal Number (PN) atau password salah.',
          );
        }
        if (pn == fakeEmployeePn) {
          return (status: 200, body: fakeSessionJson(role: 'employee'));
        }
        if (pn != fakePn) {
          return err(
            401,
            'INVALID_CREDENTIALS',
            'Personal Number (PN) atau password salah.',
          );
        }
        return (status: 200, body: fakeSessionJson());
      case '/app/auth/refresh':
        return (
          status: 200,
          body: fakeSessionJson(access: 'akses-2', refresh: 'segar-2'),
        );
      case '/app/auth/logout':
        return (status: 204, body: null);
      case '/app/me':
        return (status: 200, body: fakeDriverJson());
      case '/app/me/vehicle':
        return (status: 200, body: fakeVehicleJson);
      case '/app/reference':
        return (status: 200, body: fakeReferenceJson);
      case '/app/support':
        return (status: 200, body: fakeSupportJson);
      // Akun uji tanpa data (bentuk = server 2026-12-24).
      case '/app/attendance/today':
        return (
          status: 200,
          body: {'date': '2030-01-02', 'clock_in': null, 'clock_out': null},
        );
      case '/app/trips/today':
        return (status: 200, body: <Object?>[]);
      case '/app/attendance' || '/app/trips' || '/app/reimbursements':
        return (
          status: 200,
          body: {'items': <Object?>[], 'page': 1, 'page_size': 100, 'total': 0},
        );
    }
    return err(404, 'NOT_FOUND', 'Tidak ditemukan.');
  }
}

/// Penyimpanan memori pengganti flutter_secure_storage.
class MemoryStore {
  String? value;
  SessionStore get store => (
    read: () async => value,
    write: (v) async => value = v,
    delete: () async => value = null,
  );
}
