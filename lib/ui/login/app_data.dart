import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show IconData;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../main_menu/mock_data.dart';
import '../reimburse/reimburse_store.dart' show ReimburseCategory;
import '../trip/trip_detail_screen.dart' show cancelReasons;
import 'session.dart';

class AppData extends ChangeNotifier {
  AppData({SessionStore? referenceStore})
    : _referenceStore = referenceStore ?? secureStore('moover_reference');

  final SessionStore _referenceStore;

  Map<String, Object?>? _me, _vehicle, _reference, _support;
  bool _vehicleMissing = false;
  bool _loading = false;

  bool get _live => session.driver != null;

  bool get loading => _loading;
  bool get vehicleReady => !_live || _vehicleMissing || _vehicle != null;
  bool get supportReady => !_live || _support != null;

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    unawaited(_restoreReference());
    Future<Map<String, Object?>?> get(String path) async {
      try {
        return await session.authed('GET', path) as Map<String, Object?>?;
      } on ApiException catch (e) {
        if (path == '/app/me/vehicle' && e.status == 404) {
          _vehicleMissing = true;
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
    if (r[1] != null) _vehicleMissing = false;
    _vehicle = r[1] ?? _vehicle;
    _reference = r[2] ?? _reference;
    _support = r[3] ?? _support;
    _loading = false;
    notifyListeners();
    if (r[2] case final reference?) {
      try {
        await _referenceStore.write(jsonEncode(reference));
      } on Object catch (e) {
        debugPrint('Referensi gagal disimpan: ${e.runtimeType}');
      }
    }
  }

  Future<void> _restoreReference() async {
    if (_reference != null) return;
    try {
      final raw = await _referenceStore.read();
      if (raw == null || _reference != null) return;
      _reference = jsonDecode(raw) as Map<String, Object?>;
      notifyListeners();
    } on Object catch (e) {
      debugPrint('Referensi tersimpan tidak terbaca: ${e.runtimeType}');
    }
  }

  void clear() {
    _me = _vehicle = _reference = _support = null;
    _vehicleMissing = false;
    notifyListeners();
  }

  String? get phone => _me?['phone'] as String? ?? session.driver?.phone;

  Vehicle? get myVehicle {
    if (_vehicleMissing) return null;
    final v = _vehicle;
    if (v == null) return _live ? null : vehicle;
    return (
      model: v['model'] as String? ?? '',
      plate: v['plate_number'] as String? ?? '',
      capacity: '${v['capacity'] ?? '-'} kursi',
      image: vehicle.image,
    );
  }

  String get operatingHours {
    final h = _reference?['operating_hours'];
    if (h case {'start': final String start, 'end': final String end}) {
      return '${start.replaceAll(':', '.')}–${end.replaceAll(':', '.')}';
    }
    return _live ? '–' : '07.30–16.30';
  }

  /// Jam tutup "17.00"; null = belum diketahui.
  String? get closingTime => switch (operatingHours.split('–').last) {
    '' => null,
    final t => t,
  };

  int? get shiftEndMinutes {
    final end = (_reference?['operating_hours'] as Map?)?['end'];
    if (end case final String e) {
      final [h, m] = e.split(':');
      return (int.tryParse(h) ?? 16) * 60 + (int.tryParse(m) ?? 30);
    }
    return _live ? null : 16 * 60 + 30;
  }

  int? get tripTarget =>
      (_reference?['daily_trip_target'] as num?)?.toInt() ??
      (_live ? null : dailyTripTarget);

  List<String> get cancelReasonList =>
      _strings(_reference?['cancel_reasons']) ?? cancelReasons;

  List<(String, String)> get reimburseCategoryList =>
      switch (_reference?['reimbursement_categories']) {
        final List l when l.isNotEmpty => [
          for (final c in l)
            if (c case {'code': final String code, 'label': final String label})
              (code, label),
        ],
        _ when _live => const [],
        _ => [for (final c in ReimburseCategory.values) (c.name, c.label)],
      };

  List<String> get reportCategoryList =>
      _strings(_reference?['report_categories']) ?? reportCategories;

  List<Faq> get faqList => switch (_support?['faqs']) {
    final List l => [
      for (final f in l)
        if (f case {'question': final String q, 'answer': final String a})
          (question: q, answer: a),
    ],
    _ when _live => const [],
    _ => faqs,
  };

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
    _ when _live => const [],
    _ => supportContacts,
  };
}

List<String>? _strings(Object? v) =>
    v is List ? [for (final s in v) ?s as String?] : null;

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
  if (uri.toString().isEmpty) return null;
  return (icon: icon, label: label, value: value, uri: uri);
}

AppData appData = AppData();
