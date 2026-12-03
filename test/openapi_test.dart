import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moover/ui/login/login_screen.dart'
    show demoDriverName, demoEmployeeId;
import 'package:moover/ui/main_menu/mock_data.dart';
import 'package:moover/ui/reimburse/reimburse_detail_screen.dart'
    show shortDate;
import 'package:moover/ui/reimburse/reimburse_store.dart';
import 'package:moover/ui/time_log/time_log_screen.dart'
    show isComplete, shiftEnd;
import 'package:moover/ui/trip/trip_detail_screen.dart' show cancelReasons;

// Kontrak API usulan (docs/openapi.json): contoh harus sah menurut skemanya
// sendiri dan sama dengan data dummy app, agar backend membangun endpoint
// untuk data yang benar-benar dipakai layar.

final Map<String, dynamic> spec = jsonDecode(
  File('docs/openapi.json').readAsStringSync(),
) as Map<String, dynamic>;
Map<String, dynamic> get schemas =>
    spec['components']['schemas'] as Map<String, dynamic>;

Map<String, dynamic> resolve(Map<String, dynamic> s) => switch (s[r'$ref']) {
  final String r => resolve(schemas[r.split('/').last] as Map<String, dynamic>),
  _ => s,
};

/// Properti yang dideklarasikan (lewat $ref dan allOf).
Set<String> declared(Map<String, dynamic> s) {
  final r = resolve(s);
  return {
    ...?(r['properties'] as Map?)?.keys.cast<String>(),
    for (final sub in (r['allOf'] as List?) ?? const [])
      ...declared(sub as Map<String, dynamic>),
  };
}

bool _isType(Object? v, String t) => switch (t) {
  'string' => v is String,
  'integer' => v is int,
  'number' => v is num,
  'boolean' => v is bool,
  'array' => v is List,
  'object' => v is Map,
  'null' => v == null,
  _ => false,
};

/// Validator JSON Schema subset yang dipakai docs/openapi.json.
List<String> errors(Object? v, Map<String, dynamic> s, String at) {
  if (s[r'$ref'] case final String r) {
    final t = schemas[r.split('/').last];
    if (t == null) return ['$at: \$ref $r tidak ada'];
    return errors(v, t as Map<String, dynamic>, at);
  }
  final out = <String>[];
  if (v is Map) {
    final keys = declared(s);
    if (keys.isNotEmpty && (s['allOf'] != null || s['properties'] != null)) {
      for (final k in v.keys) {
        if (!keys.contains(k)) out.add('$at: field "$k" tidak ada di skema');
      }
    }
  }
  for (final sub in (s['allOf'] as List?) ?? const []) {
    out.addAll(_inner(v, sub as Map<String, dynamic>, at));
  }
  if (s['oneOf'] case final List one) {
    final ok = one
        .where((x) => errors(v, x as Map<String, dynamic>, at).isEmpty)
        .length;
    if (ok != 1) out.add('$at: cocok $ok dari oneOf');
  }
  if (s['type'] case final type?) {
    final types = type is List ? type : [type];
    if (!types.any((t) => _isType(v, t as String))) {
      return [...out, '$at: $v bukan $types'];
    }
  }
  if (s['enum'] case final List e when !e.contains(v)) {
    out.add('$at: "$v" bukan $e');
  }
  if (v is num) {
    if (s['minimum'] case final num m when v < m) out.add('$at: < $m');
    if (s['maximum'] case final num m when v > m) out.add('$at: > $m');
  }
  if (v is String) {
    if (s['minLength'] case final int m when v.length < m) out.add('$at: <$m');
    if (s['maxLength'] case final int m when v.length > m) out.add('$at: >$m');
  }
  if (v is List) {
    if (s['minItems'] case final int m when v.length < m) {
      out.add('$at: < $m item');
    }
    if (s['items'] case final Map<String, dynamic> item) {
      for (final (i, x) in v.indexed) {
        out.addAll(errors(x, item, '$at[$i]'));
      }
    }
  }
  if (v is Map) {
    for (final r in (s['required'] as List?) ?? const []) {
      if (!v.containsKey(r)) out.add('$at: field wajib "$r" tidak ada');
    }
    final props = (s['properties'] as Map?) ?? const {};
    for (final MapEntry(:key, :value) in v.entries) {
      if (props[key] case final Map<String, dynamic> p) {
        out.addAll(errors(value, p, '$at.$key'));
      }
    }
  }
  return out;
}

/// Cabang allOf: tanpa cek field asing (field tersebar antar cabang).
List<String> _inner(Object? v, Map<String, dynamic> s, String at) {
  final r = resolve(s);
  return errors(v, {...r}..remove('properties'), at).followedBy([
    if (v is Map)
      for (final MapEntry(:key, :value) in v.entries)
        if ((r['properties'] as Map?)?[key] case final Map<String, dynamic> p)
          ...errors(value, p, '$at.$key'),
  ]).toList();
}

/// (nama, contoh, skema) dari semua respons, body, dan skema.
Iterable<(String, Object?, Map<String, dynamic>)> examples() sync* {
  for (final MapEntry(key: path, value: ops)
      in (spec['paths'] as Map).entries) {
    for (final MapEntry(key: method, value: op) in (ops as Map).entries) {
      final contents = [
        if (op['requestBody'] case {'content': final Map c})
          ('$method $path body', c),
        for (final MapEntry(key: code, value: r)
            in (op['responses'] as Map).entries)
          if (r case {'content': final Map c}) ('$method $path $code', c),
      ];
      for (final (name, content) in contents) {
        for (final media in content.values) {
          final schema = media['schema'] as Map<String, dynamic>;
          if ((media as Map).containsKey('example')) {
            yield (name, media['example'], schema);
          }
          for (final MapEntry(key: k, value: e)
              in ((media['examples'] as Map?) ?? const {}).entries) {
            yield ('$name ($k)', e['value'], schema);
          }
        }
      }
    }
  }
  for (final MapEntry(key: name, value: s) in schemas.entries) {
    if ((s as Map).containsKey('example')) {
      yield ('schema $name', s['example'], s as Map<String, dynamic>);
    }
  }
}

dynamic ex(String path, [String method = 'get', String code = '200']) =>
    spec['paths'][path][method]['responses'][code]['content']['application/json']['example'];

const tripStatusCode = {
  'Terjadwal': 'scheduled',
  'Dalam Perjalanan': 'on_trip',
  'Menunggu Feedback': 'waiting_feedback',
  'Selesai': 'completed',
  'Dibatalkan': 'canceled',
};

/// "2026-10-09T09:30:00+07:00" → "09.30 WIB" (format app D4).
String? wib(Object? iso) => iso == null
    ? null
    : '${(iso as String).substring(11, 16).replaceAll(':', '.')} WIB';

String iso(DateTime t) => '${t.toIso8601String().substring(0, 16)}:00+07:00';

Map<String, double>? coords(Object? p) => switch (p) {
  final dynamic ll? => {
    'lat': ll.latitude as double,
    'lng': ll.longitude as double,
  },
  _ => null,
};

void sameTrip(Map api, Trip t) {
  final n = t.number;
  expect(api['number'], n);
  final at = api['scheduled_at'] as String;
  expect(at, endsWith('+07:00'), reason: n);
  expect(shortDate(DateTime.parse(at.substring(0, 10))), t.date, reason: n);
  expect(wib(at), t.time, reason: n);
  expect(api['origin'], tripOrigin(t), reason: n);
  expect(api['destination'], tripDestination(t), reason: n);
  expect(api['destination_address'], t.address, reason: n);
  expect(api['status'], tripStatusCode[t.status], reason: n);
  expect(api['passengers'], [
    for (final p in tripPassengers[n]!)
      {'name': p.name, 'division': p.division},
  ], reason: n);
  if (t.passengers case final label?) {
    expect('${(api['passengers'] as List).length} penumpang', label);
  }
  expect(api['origin_coords'], coords(tripPoints[n]?.$1), reason: n);
  expect(api['destination_coords'], coords(tripPoints[n]?.$2), reason: n);
  final r = tripResults[n];
  expect(wib(api['started_at']), r?.start, reason: n);
  expect(wib(api['ended_at']), r?.arrival, reason: n);
  expect(api['cancel_reason'], r?.reason, reason: n);
  expect(api['feedback']?['rating'], r?.rating, reason: n);
  expect(api['feedback']?['comment'], r?.comment, reason: n);
  // QR demo = nomor trip (pemilik project 2026-11-02).
  expect(
    api['feedback_qr'],
    api['status'] == 'waiting_feedback' ? n : null,
    reason: n,
  );
}

void main() {
  test('OpenAPI 3.1: semua \$ref ada, semua operasi punya operationId', () {
    expect(spec['openapi'], '3.1.0');
    final refs = <String>[];
    void walk(Object? v) {
      if (v is Map) {
        if (v[r'$ref'] case final String r) refs.add(r);
        v.values.forEach(walk);
      } else if (v is List) {
        v.forEach(walk);
      }
    }

    walk(spec);
    expect(refs, isNotEmpty);
    for (final r in refs) {
      expect(r, startsWith('#/components/schemas/'));
      expect(schemas, contains(r.split('/').last), reason: r);
    }
    final ids = [
      for (final ops in (spec['paths'] as Map).values)
        for (final op in (ops as Map).values) op['operationId'],
    ];
    expect(ids.toSet(), hasLength(ids.length), reason: 'operationId unik');
    expect(ids, everyElement(isA<String>()));
  });

  test('setiap contoh sah menurut skemanya', () {
    final all = examples().toList();
    expect(all.length, greaterThan(25));
    for (final (name, value, schema) in all) {
      expect(errors(value, schema, name), isEmpty, reason: name);
    }
  });

  test('validator menolak contoh yang salah (cek alat cek)', () {
    final trip = {'\$ref': '#/components/schemas/Trip'};
    final good = Map<String, dynamic>.from(ex('/trips/{number}') as Map);
    expect(errors(good, trip, 't'), isEmpty);
    expect(errors({...good, 'status': 'done'}, trip, 't'), isNotEmpty);
    expect(errors({...good, 'typo': 1}, trip, 't'), isNotEmpty);
    expect(errors({...good}..remove('number'), trip, 't'), isNotEmpty);
    expect(errors({...good, 'passengers': []}, trip, 't'), isNotEmpty);
  });

  test('contoh profil, kendaraan, referensi, support = data dummy app', () {
    final me = ex('/me');
    expect(
      (me['employee_id'], me['name'], me['email']),
      (demoEmployeeId, demoDriverName, demoDriverEmail),
    );
    expect(ex('/auth/login', 'post')['driver'], me);

    final v = ex('/me/vehicle');
    expect((v['model'], v['plate_number']), (vehicle.model, vehicle.plate));
    expect('${v['capacity']} kursi', vehicle.capacity);

    final ref = ex('/reference');
    expect(ref['cancel_reasons'], cancelReasons);
    expect(ref['report_categories'], reportCategories);
    expect(ref['daily_trip_target'], dailyTripTarget);
    expect(ref['reimbursement_categories'], [
      for (final c in ReimburseCategory.values)
        {'code': c.name, 'label': c.label},
    ]);
    final end = (ref['operating_hours']['end'] as String).split(':');
    expect(int.parse(end[0]) * 60 + int.parse(end[1]), shiftEnd);

    final support = ex('/support');
    expect(support['faqs'], [
      for (final f in faqs) {'question': f.question, 'answer': f.answer},
    ]);
    expect(
      [for (final c in support['contacts'] as List) (c['label'], c['value'])],
      [for (final c in supportContacts) (c.label, c.value)],
    );

    final summary = ex('/me/summary/today');
    expect(summary['trips_total'], tripsToday.length);
    expect(summary['daily_trip_target'], dailyTripTarget);
  });

  test('contoh trip hari ini dan riwayat = jadwal dan riwayat dummy', () {
    final today = ex('/trips/today') as List;
    expect(today, hasLength(tripsToday.length));
    for (final (i, t) in tripsToday.indexed) {
      sameTrip(today[i] as Map, t);
    }
    final history = ex('/trips')['items'] as List;
    expect(history, hasLength(tripHistory.length));
    for (final (i, t) in tripHistory.indexed) {
      sameTrip(history[i] as Map, t);
    }
    sameTrip(ex('/trips/{number}') as Map, tripHistory.first);
  });

  test('contoh Time Log = riwayat absensi dummy + aturan Lengkap', () {
    final days = ex('/attendance')['items'] as List;
    expect(days, hasLength(pastTimeLogs.length));
    for (final (i, log) in pastTimeLogs.indexed) {
      final d = days[i];
      expect(d['clock_in']['at'], iso(log.clockIn.at));
      expect(d['clock_out']['at'], iso(log.clockOut.at));
      expect(d['status'], isComplete(log) ? 'completed' : 'incomplete');
      expect(
        d['work_minutes'],
        log.clockOut.at.difference(log.clockIn.at).inMinutes,
      );
    }
  });

  test('contoh reimburse = seed SQLite app (daftar, detail, ringkasan)', () async {
    await reimburseStore.load();
    final items = reimburseStore.items!;
    expect(
      [for (final r in ex('/reimbursements')['items'] as List) r['number']],
      [for (final r in items) r.number],
    );
    final details =
        spec['paths']['/reimbursements/{id}']['get']['responses']['200']['content']['application/json']['examples']
            as Map;
    for (final r in items) {
      final api = details[r.number]['value'] as Map;
      expect(api['id'], r.id, reason: r.number);
      expect(
        api['expense_date'],
        r.draft.date.toIso8601String().substring(0, 10),
      );
      expect(api['category'], r.draft.category.name);
      expect(api['amount'], r.draft.amount);
      expect(api['description'], r.draft.description);
      expect(api['trip_number'], r.draft.tripNumber);
      expect(api['status'], r.status.name);
      expect(api['rejection_note'], rejectionNote(r));
      final timeline = api['timeline'] as List;
      expect(timeline, hasLength(r.timeline.length), reason: r.number);
      for (final (i, e) in r.timeline.indexed) {
        final a = timeline[i];
        expect(a['status'], e.status.name);
        expect(a['at'], iso(e.at));
        expect(a['note'], e.note);
        if (e.actor == driverActor) {
          expect(a['actor_role'], 'driver');
        } else {
          expect(a['actor_name'], e.actor);
        }
      }
      expect(
        api['transfer']?['transfer_date'],
        r.transfer?.date.toIso8601String().substring(0, 10),
      );
      expect(api['transfer']?['transfer_amount'], r.transfer?.amount);
    }
    int sum(Set<ReimburseStatus> s) => items
        .where((r) => s.contains(r.status))
        .fold(0, (n, r) => n + r.draft.amount);
    final totals = ex('/reimbursements/summary');
    expect(
      totals['processing_amount'],
      sum({ReimburseStatus.submitted, ReimburseStatus.approved}),
    );
    expect(totals['paid_amount'], sum({ReimburseStatus.paid}));
    expect(
      totals['rejected_count'],
      items.where((r) => r.status == ReimburseStatus.rejected).length,
    );
    expect(totals['count_by_status'], {
      for (final s in ReimburseStatus.values)
        s.name: items.where((r) => r.status == s).length,
    });
  });
}
