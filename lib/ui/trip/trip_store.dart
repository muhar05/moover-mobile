import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:sqflite/sqflite.dart';

import '../core/themes/theme.dart';
import '../login/session.dart';
import '../main_menu/main_menu_screen.dart' show formatDate;
import '../main_menu/mock_data.dart';
import '../time_log/time_log_screen.dart' show formatHm;
import 'trip_tracker.dart';

typedef NewTrip = ({
  String passengerName,
  String passengerDivision,
  String origin,
  String destination,
  LatLng originPoint,
  LatLng destinationPoint,
  String? destinationAddress,
});

@visibleForTesting
String tripDbPath = 'trip.db';

const _statuses = {
  'on_trip': onTrip,
  'waiting_feedback': waitingFeedback,
  'canceled': canceled,
};

class TripStore {
  Future<Database>? _db;
  Database? _opened;
  Future<void>? _loaded;

  Future<Database> _open() => _db ??= _openNew();

  Future<Database> _openNew() async => _opened = await openDatabase(
    tripDbPath,
    version: 6,
    singleInstance: false,
    onCreate: (db, _) async {
      for (final sql in [
        ...tripSchema,
        ..._addPoints,
        _addStops,
        ..._addAddress,
        _addReports,
        _addPositions,
      ]) {
        await db.execute(sql);
      }
    },
    onUpgrade: (db, from, _) async {
      if (from < 2) {
        for (final sql in _addPoints) {
          await db.execute(sql);
        }
      }
      if (from < 3) await db.execute(_addStops);
      if (from < 4) {
        for (final sql in _addAddress) {
          await db.execute(sql);
        }
      }
      if (from < 5) await db.execute(_addReports);
      if (from < 6) await db.execute(_addPositions);
    },
  );

  Future<void> load() => _loaded ??= _load();

  Future<void> _load() async {
    try {
      final db = await _open();
      extraTrips.value = [
        for (final r in await db.query('trip', orderBy: 'created_at'))
          _tripFromRow(r),
        ...extraTrips.value,
      ];
      final trips = {for (final t in todayTrips()) t.number: t};
      final statuses = <String, TripStatus>{};
      for (final s in await db.query('trip_state')) {
        final number = s['trip_number']! as String;
        final status = _statuses[s['status']! as String]!;
        statuses[number] = status;
        tripResults.putIfAbsent(
          number,
          () => (
            start: s['start_time'] as String?,
            arrival: s['arrival_time'] as String?,
            rating: s['rating'] as int?,
            comment: s['comment'] as String?,
            reason: s['cancel_reason'] as String?,
          ),
        );
        if ((status, s['started_at'], trips[number]) case (
          onTrip,
          final String at,
          final trip?,
        )) {
          activeTrip.value ??= (trip: trip, startedAt: DateTime.parse(at));
        }
      }
      final stops = <String, List<TripStop>>{};
      for (final r in await db.query('trip_stop', orderBy: 'seq')) {
        (stops[r['trip_number']! as String] ??= []).add((
          name: r['name']! as String,
          address: r['address'] as String?,
          point: switch ((r['lat'], r['lng'])) {
            (final num lat, final num lng) => LatLng(
              lat.toDouble(),
              lng.toDouble(),
            ),
            _ => null,
          },
          arrivedAt: switch (r['arrived_at']) {
            final String at => DateTime.parse(at),
            _ => null,
          },
        ));
      }
      tripStops.value = {...stops, ...tripStops.value};
      final reports = <String, List<TripReport>>{};
      for (final r in await db.query('trip_report', orderBy: 'reported_at')) {
        (reports[r['trip_number']! as String] ??= []).add((
          category: r['category']! as String,
          note: r['note']! as String,
          reassign: r['reassign'] == 1,
          at: DateTime.parse(r['reported_at']! as String),
        ));
      }
      tripReports.value = {...reports, ...tripReports.value};
      tripStatus.value = {...statuses, ...tripStatus.value};
    } on Exception catch (e) {
      debugPrint('Trip gagal dimuat dari perangkat: $e');
    }
  }

  Future<Trip> add(NewTrip n) async {
    await load();
    final db = await _open();
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final day = '${now.year}-${two(now.month)}-${two(now.day)}';
    final prefix = 'TRP-${day.replaceAll('-', '')}-';
    String clean(String v) => v.trim().replaceAll('→', '-');
    final trip = await db.transaction((tx) async {
      final taken = {
        for (final t in [...tripsToday, ...tripHistory]) t.number,
        for (final r in await tx.query('trip', columns: ['number']))
          r['number']! as String,
      }.where((number) => number.startsWith(prefix)).length;
      final row = {
        'number': '$prefix${(taken + 1).toString().padLeft(4, '0')}',
        'trip_date': day,
        'pickup_time': '${two(now.hour)}:${two(now.minute)}',
        'origin': clean(n.origin),
        'destination': clean(n.destination),
        'passenger_name': clean(n.passengerName),
        'passenger_division': clean(n.passengerDivision),
        'created_at': now.toIso8601String(),
        'origin_lat': n.originPoint.latitude,
        'origin_lng': n.originPoint.longitude,
        'destination_lat': n.destinationPoint.latitude,
        'destination_lng': n.destinationPoint.longitude,
        'destination_address': n.destinationAddress,
      };
      await tx.insert('trip', row);
      return _tripFromRow(row);
    });
    extraTrips.value = [...extraTrips.value, trip];
    return trip;
  }

  Future<void> saveState(
    String number,
    TripStatus status,
    TripResult? r,
    DateTime? startedAt,
  ) async {
    try {
      await load();
      final db = await _open();
      await db.insert('trip_state', {
        'trip_number': number,
        'status': _statuses.entries.firstWhere((e) => e.value == status).key,
        'started_at': startedAt?.toIso8601String(),
        'start_time': r?.start,
        'arrival_time': r?.arrival,
        'rating': r?.rating,
        'comment': r?.comment,
        'cancel_reason': r?.reason,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } on Exception catch (e) {
      debugPrint('Status trip $number gagal disimpan: $e');
    }
  }

  Future<void> saveStops(String number, List<TripStop> stops) async {
    try {
      await load();
      final db = await _open();
      await db.transaction((tx) async {
        await tx.delete(
          'trip_stop',
          where: 'trip_number = ?',
          whereArgs: [number],
        );
        for (final (seq, s) in stops.indexed) {
          await tx.insert('trip_stop', {
            'trip_number': number,
            'seq': seq,
            'name': s.name,
            'address': s.address,
            'lat': s.point?.latitude,
            'lng': s.point?.longitude,
            'arrived_at': s.arrivedAt?.toIso8601String(),
          });
        }
      });
    } on Exception catch (e) {
      debugPrint('Tujuan trip $number gagal disimpan: $e');
    }
  }

  Future<void> saveReport(String number, TripReport r) async {
    try {
      await load();
      final db = await _open();
      await db.insert('trip_report', {
        'trip_number': number,
        'category': r.category,
        'note': r.note,
        'reassign': r.reassign ? 1 : 0,
        'reported_at': r.at.toIso8601String(),
      });
    } on Exception catch (e) {
      debugPrint('Laporan trip $number gagal disimpan: $e');
    }
  }

  /// Tidak menunggu [_db]: future dari zona waktu palsu tes sebelumnya bisa
  /// tidak pernah selesai.
  @visibleForTesting
  Future<void> reset() async {
    final db = _opened;
    _db = null;
    _opened = null;
    _loaded = null;
    for (final t in extraTrips.value) {
      tripPoints.remove(t.number);
    }
    extraTrips.value = const [];
    tripStops.value = const {};
    tripReports.value = const {};
    pickedUp.value = const {};
    await db?.close();
  }
}

/// Antrean posisi di SQLite; dipasang sekali (main, sebelum trip mulai).
final PositionQueue sqlitePositionQueue = (
  load: (trip) async {
    final db = await tripStore._open();
    return [
      for (final r in await db.query(
        'trip_position_queue',
        where: 'trip_number = ?',
        whereArgs: [trip],
        orderBy: 'at',
      ))
        (
          at: DateTime.parse(r['at']! as String),
          lat: (r['lat']! as num).toDouble(),
          lng: (r['lng']! as num).toDouble(),
          accuracyM: (r['accuracy_m'] as num?)?.toDouble(),
          speedKmh: (r['speed_kmh'] as num?)?.toDouble(),
          heading: (r['heading'] as num?)?.toDouble(),
          mocked: r['mocked'] == 1,
        ),
    ];
  },
  save: (trip, pending) async {
    final db = await tripStore._open();
    await db.transaction((tx) async {
      await tx.delete(
        'trip_position_queue',
        where: 'trip_number = ?',
        whereArgs: [trip],
      );
      for (final p in pending) {
        await tx.insert('trip_position_queue', {
          'trip_number': trip,
          'at': p.at.toIso8601String(),
          'lat': p.lat,
          'lng': p.lng,
          'accuracy_m': p.accuracyM,
          'speed_kmh': p.speedKmh,
          'heading': p.heading,
          'mocked': p.mocked ? 1 : 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  },
);

final tripStore = TripStore();

const tripSchema = [
  '''
CREATE TABLE trip (
  number TEXT PRIMARY KEY,
  trip_date TEXT NOT NULL,
  pickup_time TEXT NOT NULL,
  origin TEXT NOT NULL CHECK (origin <> ''),
  destination TEXT NOT NULL CHECK (destination <> ''),
  passenger_name TEXT NOT NULL CHECK (passenger_name <> ''),
  passenger_division TEXT NOT NULL CHECK (passenger_division <> ''),
  created_at TEXT NOT NULL
)''',
  '''
CREATE TABLE trip_state (
  trip_number TEXT PRIMARY KEY,
  status TEXT NOT NULL
    CHECK (status IN ('on_trip','waiting_feedback','canceled')),
  started_at TEXT,
  start_time TEXT,
  arrival_time TEXT,
  rating INTEGER CHECK (rating BETWEEN 1 AND 5),
  comment TEXT,
  cancel_reason TEXT
)''',
];

const _addPoints = [
  'ALTER TABLE trip ADD COLUMN origin_lat REAL',
  'ALTER TABLE trip ADD COLUMN origin_lng REAL',
  'ALTER TABLE trip ADD COLUMN destination_lat REAL',
  'ALTER TABLE trip ADD COLUMN destination_lng REAL',
];

const _addStops = '''
CREATE TABLE trip_stop (
  trip_number TEXT NOT NULL,
  seq INTEGER NOT NULL CHECK (seq >= 0),
  name TEXT NOT NULL CHECK (name <> ''),
  lat REAL,
  lng REAL,
  arrived_at TEXT,
  PRIMARY KEY (trip_number, seq)
)''';

const _addAddress = [
  'ALTER TABLE trip ADD COLUMN destination_address TEXT',
  'ALTER TABLE trip_stop ADD COLUMN address TEXT',
];

/// Titik GPS belum terkirim (offline / app ditutup paksa), per trip.
const _addPositions = '''
CREATE TABLE trip_position_queue (
  trip_number TEXT NOT NULL,
  at TEXT NOT NULL,
  lat REAL NOT NULL,
  lng REAL NOT NULL,
  accuracy_m REAL,
  speed_kmh REAL,
  heading REAL,
  mocked INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (trip_number, at)
)''';

const _addReports = '''
CREATE TABLE trip_report (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  trip_number TEXT NOT NULL,
  category TEXT NOT NULL CHECK (category <> ''),
  note TEXT NOT NULL CHECK (length(trim(note)) > 0),
  reassign INTEGER NOT NULL CHECK (reassign IN (0, 1)),
  reported_at TEXT NOT NULL
)''';

Trip _tripFromRow(Map<String, Object?> r) {
  final trip = _tripOf(r);
  tripPassengers[trip.number] = [
    (
      name: r['passenger_name']! as String,
      division: r['passenger_division']! as String,
    ),
  ];
  if (r case {
    'origin_lat': final num oLat,
    'origin_lng': final num oLng,
    'destination_lat': final num dLat,
    'destination_lng': final num dLng,
  }) {
    tripPoints[trip.number] = (
      LatLng(oLat.toDouble(), oLng.toDouble()),
      LatLng(dLat.toDouble(), dLng.toDouble()),
    );
  }
  return trip;
}

Trip _tripOf(Map<String, Object?> r) => (
  number: r['number']! as String,
  date: formatDate(DateTime.parse(r['trip_date']! as String)).split(', ').last,
  time: '${(r['pickup_time']! as String).replaceAll(':', '.')} WIB',
  route: '${r['origin']} → ${r['destination']}',
  address: r['destination_address'] as String?,
  passengers: '${r['passenger_name']} (${r['passenger_division']})',
  status: 'Terjadwal',
  tone: StatusTone.neutral,
);

final serverTrips = ValueNotifier<({List<Trip> today, List<Trip> history})?>(
  null,
);

bool get tripsOnServer => session.driver != null;

/// null = memuat, false = gagal dan belum ada data, true = sudah dimuat.
final todayLoad = ValueNotifier<bool?>(null);
final historyLoad = ValueNotifier<bool?>(null);

/// Jadwal hari ini tampil segera; riwayat (bisa banyak halaman) menyusul
/// tanpa menahan jadwal.
Future<void> loadServerTrips() async {
  if (todayLoad.value == false) todayLoad.value = null;
  if (historyLoad.value == false) historyLoad.value = null;
  final history = session.allPages('/app/trips')..ignore();
  try {
    final today = await session.authed('GET', '/app/trips/today');
    serverTrips.value = (
      today: [for (final j in today! as List) applyTrip(_map(j))],
      history: serverTrips.value?.history ?? const [],
    );
    todayLoad.value = true;
  } on ApiException catch (e) {
    todayLoad.value ??= false;
    debugPrint('Trip belum dimuat: ${e.code}');
  }
  try {
    final past = [for (final j in await history) applyTrip(_map(j))];
    serverTrips.value = (
      today: serverTrips.value?.today ?? const [],
      history: past,
    );
    historyLoad.value = true;
  } on ApiException catch (e) {
    historyLoad.value ??= false;
    debugPrint('Riwayat trip belum dimuat: ${e.code}');
  }
}

void clearServerTrips() {
  serverTrips.value = null;
  todayLoad.value = historyLoad.value = null;
  activeTrip.value = null;
  tripStatus.value = const {};
}

Future<Trip> tripAction(Trip t, String action, [Object? json]) async {
  final j = await session.authed(
    'POST',
    '/app/trips/${t.number}/$action',
    json: json,
  );
  final trip = applyTrip(_map(j));
  final s = serverTrips.value;
  if (s != null) {
    List<Trip> swap(List<Trip> l) => [
      for (final x in l) x.number == trip.number ? trip : x,
    ];
    serverTrips.value = (today: swap(s.today), history: swap(s.history));
  }
  return trip;
}

Future<Trip> createServerTrip(NewTrip n) async {
  Map<String, num> coords(LatLng p) => {'lat': p.latitude, 'lng': p.longitude};
  final j = await session.authed(
    'POST',
    '/app/trips',
    json: {
      'passengers': [
        {
          'name': n.passengerName.trim(),
          'division': n.passengerDivision.trim(),
        },
      ],
      'origin': n.origin.trim(),
      'origin_coords': coords(n.originPoint),
      'destination': n.destination.trim(),
      'destination_coords': coords(n.destinationPoint),
      'destination_address': n.destinationAddress,
    },
  );
  final trip = applyTrip(_map(j));
  final s = serverTrips.value;
  serverTrips.value = (
    today: [...?s?.today, trip],
    history: s?.history ?? const [],
  );
  return trip;
}

Future<void> reportToServer(Trip t, TripReport r) async {
  await session.authed(
    'POST',
    '/app/trips/${t.number}/reports',
    json: {
      'category': r.category,
      'note': r.note,
      'reassign_requested': r.reassign,
      'reported_at': r.at.toIso8601String(),
    },
  );
  tripReports.value = {
    ...tripReports.value,
    t.number: [...?tripReports.value[t.number], r],
  };
}

const _serverStatus = {
  'scheduled': ('Terjadwal', StatusTone.neutral),
  'on_trip': onTrip,
  'waiting_feedback': waitingFeedback,
  'completed': ('Selesai', StatusTone.ok),
  'canceled': canceled,
};

Map<String, Object?> _map(Object? j) => (j! as Map).cast<String, Object?>();

LatLng? _point(Object? c) => switch (c) {
  {'lat': final num lat, 'lng': final num lng} => LatLng(
    lat.toDouble(),
    lng.toDouble(),
  ),
  _ => null,
};

DateTime? _time(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;

@visibleForTesting
Trip applyTrip(Map<String, Object?> j) {
  final number = j['number']! as String;
  final at = _time(j['scheduled_at']) ?? DateTime.now();
  String clean(Object? v) => '${v ?? '-'}'.replaceAll('→', '-');
  final passengers = [
    for (final p in (j['passengers'] as List?) ?? const [])
      if (p case {'name': final String name})
        (name: name, division: (p['division'] as String?) ?? ''),
  ];
  final status = _serverStatus[j['status']] ?? _serverStatus['scheduled']!;
  final trip = (
    number: number,
    date: formatDate(at).split(', ').last,
    time: '${formatHm(at)} WIB',
    route: '${clean(j['origin'])} → ${clean(j['destination'])}',
    address: j['destination_address'] as String?,
    passengers: '${passengers.length} penumpang',
    status: status.$1,
    tone: status.$2,
  );
  tripDays[number] = DateTime(at.year, at.month, at.day);
  tripPassengers[number] = passengers;
  final (from, to) = (
    _point(j['origin_coords']),
    _point(j['destination_coords']),
  );
  if (from != null && to != null) tripPoints[number] = (from, to);
  tripStops.value = {
    ...tripStops.value,
    number: [
      for (final s in (j['stops'] as List?) ?? const [])
        if (s case {'name': final String name})
          (
            name: name,
            address: s['address'] as String?,
            point: _point(s['coords']),
            arrivedAt: _time(s['arrived_at']),
          ),
    ],
  };
  final started = _time(j['started_at']), ended = _time(j['ended_at']);
  final feedback = j['feedback'] as Map?;
  tripResults[number] = (
    start: started == null ? null : '${formatHm(started)} WIB',
    arrival: ended == null ? null : '${formatHm(ended)} WIB',
    rating: (feedback?['rating'] as num?)?.toInt(),
    comment: feedback?['comment'] as String?,
    reason: j['cancel_reason'] as String?,
  );
  if (j['feedback_qr'] case final String qr when qr.isNotEmpty) {
    tripFeedbackQr[number] = qr;
  }
  if (j['reports'] case final List reports) {
    tripReports.value = {
      ...tripReports.value,
      number: [
        for (final r in reports)
          if (r case {'category': final String c, 'note': final String note})
            (
              category: c,
              note: note,
              reassign: r['reassign_requested'] == true,
              at: _time(r['reported_at']) ?? at,
            ),
      ],
    };
  }
  final active = activeTrip.value;
  if (status == onTrip) {
    activeTrip.value = (trip: trip, startedAt: started ?? DateTime.now());
  } else if (active?.trip.number == number) {
    activeTrip.value = null;
  }
  tripStatus.value = {...tripStatus.value, number: status};
  return trip;
}
