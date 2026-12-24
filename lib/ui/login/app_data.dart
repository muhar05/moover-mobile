import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show IconData;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../main_menu/mock_data.dart';
import '../reimburse/reimburse_store.dart' show ReimburseCategory;
import '../trip/trip_detail_screen.dart' show cancelReasons;
import 'session.dart';

/// Data baca dari API (pemilik project 2026-12-17): profil, kendaraan,
/// referensi, bantuan. Dimuat sekali setelah login / sesi pulih, dikosongkan
/// saat logout. Belum ada / gagal = nilai demo ([vehicle], [faqs], dst.)
/// agar layar tetap jalan offline.
class AppData extends ChangeNotifier {
  Map<String, Object?>? _me, _vehicle, _reference, _support;
  bool _vehicleMissing = false;

  /// Muat keempat endpoint sekaligus; satu gagal tidak menggagalkan lainnya.
  Future<void> load() async {
    Future<Map<String, Object?>?> get(String path) async {
      try {
        return await session.authed('GET', path) as Map<String, Object?>?;
      } on ApiException catch (e) {
        if (path == '/app/me/vehicle' && e.status == 404) {
          _vehicleMissing = true; // driver tanpa kendaraan default
        }
        debugPrint('Data $path belum dimuat: ${e.code}');
        return null;
      }
    }

    final r = await Future.wait([
      get('/app/me'),
      get('/app/me/vehicle'),
      get('/app/reference'),
      get('/app/support'),
    ]);
    _me = r[0] ?? _me;
    _vehicle = r[1] ?? _vehicle;
    _reference = r[2] ?? _reference;
    _support = r[3] ?? _support;
    notifyListeners();
  }

  void clear() {
    _me = _vehicle = _reference = _support = null;
    _vehicleMissing = false;
    notifyListeners();
  }

  /// Nomor HP driver (S18); null = tidak ada.
  String? get phone => _me?['phone'] as String? ?? session.driver?.phone;

  /// Kendaraan default (S19, kartu Akun, S08). null = tidak ada kendaraan
  /// (404 dari server). Foto: placeholder sampai `photo_url` dari server.
  Vehicle? get myVehicle {
    if (_vehicleMissing) return null;
    final v = _vehicle;
    if (v == null) return vehicle; // belum dimuat: demo
    return (
      model: v['model'] as String? ?? '',
      plate: v['plate_number'] as String? ?? '',
      capacity: '${v['capacity'] ?? '-'} kursi',
      image: vehicle.image,
    );
  }

  /// Jam operasional "08.00–17.00" (format D4). Demo: 07.30–16.30 (KAK).
  String get operatingHours {
    final h = _reference?['operating_hours'];
    if (h case {'start': final String start, 'end': final String end}) {
      return '${start.replaceAll(':', '.')}–${end.replaceAll(':', '.')}';
    }
    return '07.30–16.30';
  }

  /// Akhir jam operasional dalam menit (Lengkap/Tidak Lengkap, Time Log).
  int get shiftEndMinutes {
    final end = (_reference?['operating_hours'] as Map?)?['end'];
    if (end case final String e) {
      final [h, m] = e.split(':');
      return (int.tryParse(h) ?? 16) * 60 + (int.tryParse(m) ?? 30);
    }
    return 16 * 60 + 30;
  }

  int get tripTarget =>
      (_reference?['daily_trip_target'] as num?)?.toInt() ?? dailyTripTarget;

  List<String> get cancelReasonList =>
      _strings(_reference?['cancel_reasons']) ?? cancelReasons;

  /// Kategori reimburse (kode, label). Login: /app/reference (CAT-*);
  /// tanpa sesi / belum dimuat: 4 kategori demo.
  List<(String, String)> get reimburseCategoryList =>
      switch (_reference?['reimbursement_categories']) {
        final List l when l.isNotEmpty => [
          for (final c in l)
            if (c case {'code': final String code, 'label': final String label})
              (code, label),
        ],
        _ => [for (final c in ReimburseCategory.values) (c.name, c.label)],
      };

  List<String> get reportCategoryList =>
      _strings(_reference?['report_categories']) ?? reportCategories;

  /// FAQ S20.
  List<Faq> get faqList => switch (_support?['faqs']) {
    final List l => [
      for (final f in l)
        if (f case {'question': final String q, 'answer': final String a})
          (question: q, answer: a),
    ],
    _ => faqs,
  };

  /// Kontak S21; kosong dari server = tampilan kosong.
  List<SupportContact> get contactList => switch (_support?['contacts']) {
    final List l => [
      for (final c in l)
        if (c case {
          'type': final String type,
          'label': final String label,
          'value': final String value,
        })
          ?_contact(type, label, value),
    ],
    _ => supportContacts,
  };
}

List<String>? _strings(Object? v) =>
    v is List ? [for (final s in v) ?s as String?] : null;

/// Ikon + cara buka per jenis kontak (wa.me, mailto:, tel:).
SupportContact? _contact(String type, String label, String value) {
  final digits = value.replaceAll(RegExp(r'[^0-9+]'), '');
  final (IconData icon, Uri uri) = switch (type) {
    'whatsapp' => (
      LucideIcons.messageCircle,
      Uri.https('wa.me', '/${digits.replaceFirst(RegExp(r'^\+'), '')}'),
    ),
    'email' => (LucideIcons.mail, Uri(scheme: 'mailto', path: value)),
    'phone' => (LucideIcons.phone, Uri(scheme: 'tel', path: digits)),
    _ => (LucideIcons.circleHelp, Uri()),
  };
  if (uri.toString().isEmpty) return null; // jenis tidak dikenal
  return (icon: icon, label: label, value: value, uri: uri);
}

/// Satu untuk app; tes menggantinya.
AppData appData = AppData();
