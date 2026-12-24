import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sqflite/sqflite.dart';

import '../core/themes/theme.dart';
import '../login/session.dart';

/// Tipe reimburse (KAK §5.1.15–16, §6.4, §6.7). Login: API
/// /app/reimbursements (pemilik project 2026-12-24, staging); tanpa sesi
/// (tes/demo): SQLite perangkat (2026-10-14, docs/REIMBURSE_DATA.md).

/// Kategori demo KAK §5.1.15 (tanpa sesi). Kode DB = [name]. Login:
/// kategori dari /app/reference (kode CAT-*, bisa bertambah).
enum ReimburseCategory {
  // Lucide tidak punya ikon tol: karcis (pemilik project 2026-10-11).
  toll('Tol', LucideIcons.ticket),
  parking('Parkir', LucideIcons.circleParking),
  fuel('BBM', LucideIcons.fuel),
  other('Lainnya', LucideIcons.receipt);

  const ReimburseCategory(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Status KAK §6.7; label DESIGN.md §4.7, tone Lampiran A.2. DB = [name].
enum ReimburseStatus {
  submitted('Diajukan', StatusTone.neutral),
  approved('Disetujui', StatusTone.info),
  rejected('Ditolak', StatusTone.err),
  paid('Dibayar', StatusTone.ok);

  const ReimburseStatus(this.label, this.tone);
  final String label;
  final StatusTone tone;
}

/// Tahap timeline (KAK §6.4 l.5); riwayat penolakan tetap (§6.4 l.3).
typedef TimelineEntry = ({
  ReimburseStatus status,
  DateTime at,
  String actor,
  String? note,
});

/// Bukti transfer saat Dibayar (KAK §5.6.2), diunggah Finance di web.
/// [proof] URL presigned 15 mnt, null = contoh; [proofMime] image/* / PDF.
typedef Transfer = ({
  DateTime date,
  int amount,
  String? proof,
  String? proofMime,
});

/// Batas server: 1–5 foto nota, masing-masing ≤1 MB.
const maxReceiptPhotos = 5;
const maxReceiptBytes = 1024 * 1024;

/// Ikon kategori dari labelnya; kategori baru dari server = nota.
IconData categoryIcon(String label) =>
    ReimburseCategory.values
        .where((c) => c.label.toLowerCase() == label.toLowerCase())
        .firstOrNull
        ?.icon ??
    LucideIcons.receipt;

typedef ReimburseDraft = ({
  DateTime date,
  // Kode kategori: demo = [ReimburseCategory.name], server = CAT-*.
  String category,
  String categoryLabel,
  int amount,
  String description,
  String? tripNumber,
  // Path file HP (baru difoto / demo) atau URL server (presigned 15 mnt).
  // Kosong = simulasi (demo) / belum ada.
  List<String> receiptPhotos,
});

typedef Reimbursement = ({
  // Server: "RMB-00158"; demo: id SQLite sebagai teks.
  String id,
  // Format mock web (Belum terverifikasi); server yang menerbitkan.
  String number,
  ReimburseDraft draft,
  ReimburseStatus status,
  List<TimelineEntry> timeline,
  Transfer? transfer,
});

String? rejectionNote(Reimbursement r) => r.timeline.reversed
    .where((e) => e.status == ReimburseStatus.rejected)
    .firstOrNull
    ?.note;

/// Format D4: "Rp 1.234.567".
String formatRupiah(int amount) =>
    'Rp ${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.')}';

String _day(DateTime d) => d.toIso8601String().substring(0, 10);

/// Pelaku timeline. Nama pelaku dari server: Belum terverifikasi.
const driverActor = 'Anda (driver)';

/// Path DB; tes menggantinya dengan [inMemoryDatabasePath].
@visibleForTesting
String reimburseDbPath = 'moover.db';

/// Status muat: [items] null + [failed] false = memuat.
class ReimburseStore extends ChangeNotifier {
  Database? _db;
  List<Reimbursement>? items;
  bool failed = false;

  /// Login: data dari server.
  bool get _server => session.driver != null;

  /// Server: daftar hanya ringkasan; id yang rinciannya sudah dimuat.
  final _detailed = <String>{};

  Reimbursement? byId(String id) => items?.where((r) => r.id == id).firstOrNull;

  /// Rincian (keterangan, timeline, nota, transfer) sudah ada.
  bool isDetailed(String id) => !_server || _detailed.contains(id);

  /// Logout: akun berikutnya tidak melihat data akun ini.
  void clear() {
    items = null;
    failed = false;
    _detailed.clear();
    notifyListeners();
  }

  Future<Database> _open() async => _db ??= await openDatabase(
    reimburseDbPath,
    version: 1,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, _) async {
      for (final sql in schema) {
        await db.execute(sql);
      }
      await _seed(db);
    },
  );

  Future<void> load() async {
    failed = false;
    notifyListeners();
    if (_server) {
      try {
        items = await _loadServer();
        _detailed.clear();
      } on Exception catch (e) {
        debugPrint('Reimburse belum dimuat: $e');
        failed = true;
      }
      notifyListeners();
      return;
    }
    try {
      final db = await _open();
      final rows = await db.query(
        'reimbursement',
        orderBy: 'expense_date DESC, id DESC',
      );
      final steps = await db.query('reimbursement_timeline', orderBy: 'id');
      items = [
        for (final r in rows)
          _fromRow(r, [
            for (final s in steps)
              if (s['reimbursement_id'] == r['id'])
                (
                  status: ReimburseStatus.values.byName(s['status']! as String),
                  at: DateTime.parse(s['at']! as String),
                  actor: s['actor']! as String,
                  note: s['note'] as String?,
                ),
          ]),
      ];
    } on Exception {
      failed = true;
    }
    notifyListeners();
  }

  /// GET /app/reimbursements semua halaman (ringkasan & filter di HP).
  Future<List<Reimbursement>> _loadServer() async => [
    for (final r in await session.allPages('/app/reimbursements'))
      reimbursementFromApi(_map(r)),
  ];

  /// GET /app/reimbursements/{id}: rincian ke [items]. Gagal = pesan.
  Future<String?> loadDetail(String id) async {
    if (!_server) return null;
    try {
      final r = reimbursementFromApi(
        _map(await session.authed('GET', '/app/reimbursements/$id')),
      );
      _detailed.add(id);
      _replace(r);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  void _replace(Reimbursement r) {
    items = [for (final x in items ?? <Reimbursement>[]) x.id == r.id ? r : x];
    notifyListeners();
  }

  /// Simpan pengajuan baru (status Diajukan); kembalikan nomornya. Server:
  /// multipart, gagal = [ApiException] dengan pesan siap tampil.
  Future<String> submit(ReimburseDraft d) async {
    if (_server) {
      final j = await session.authed(
        'POST',
        '/app/reimbursements',
        form: _form(d),
      );
      await load();
      return _map(j)['number']! as String;
    }
    final db = await _open();
    final month = '${d.date.year}${d.date.month.toString().padLeft(2, '0')}';
    final number = await db.transaction((tx) async {
      final count = Sqflite.firstIntValue(
        await tx.rawQuery(
          'SELECT COUNT(*) FROM reimbursement WHERE number LIKE ?',
          ['RMB-$month-%'],
        ),
      )!;
      final number = 'RMB-$month-${(count + 1).toString().padLeft(4, '0')}';
      final id = await tx.insert('reimbursement', {
        'number': number,
        ..._draftRow(d),
        'status': ReimburseStatus.submitted.name,
      });
      await _step(tx, id, ReimburseStatus.submitted, DateTime.now(), null);
      return number;
    });
    await load();
    return number;
  }

  /// Ajukan ulang yang Ditolak (KAK §6.4); timeline penolakan tetap.
  /// Server: foto opsional (tidak difoto ulang = nota lama).
  Future<void> resubmit(String id, ReimburseDraft d) async {
    if (_server) {
      final j = await session.authed(
        'POST',
        '/app/reimbursements/$id/resubmit',
        form: _form(d),
      );
      _detailed.add(id);
      _replace(reimbursementFromApi(_map(j)));
      return;
    }
    final db = await _open();
    await db.transaction((tx) async {
      await tx.update(
        'reimbursement',
        {..._draftRow(d), 'status': ReimburseStatus.submitted.name},
        where: 'id = ?',
        whereArgs: [int.parse(id)],
      );
      await _step(
        tx,
        int.parse(id),
        ReimburseStatus.submitted,
        DateTime.now(),
        'Diajukan ulang setelah diperbaiki.',
      );
    });
    await load();
  }

  @visibleForTesting
  Future<void> reset() async {
    await _db?.close();
    _db = null;
    items = null;
    failed = false;
    _detailed.clear();
  }
}

final reimburseStore = ReimburseStore();

/// Folder salinan foto nota; null = folder DB. Tes menggantinya.
@visibleForTesting
String? receiptDir;

/// Folder foto nota (folder DB, tetap ada saat cache dibersihkan).
/// ponytail: tanpa path_provider; file lama tidak dihapus. Upload: Q-T1.
Future<String> keepReceiptPhoto(String tempPath) async {
  final dir = receiptDir ?? await getDatabasesPath();
  final file = await File(tempPath)
      .copy('$dir/nota_${DateTime.now().microsecondsSinceEpoch}.jpg');
  return file.path;
}

/// Skema SQLite (cermin tipe di atas; lihat docs/REIMBURSE_DATA.md).
const schema = [
  '''
CREATE TABLE reimbursement (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  number TEXT NOT NULL UNIQUE,
  expense_date TEXT NOT NULL,
  category TEXT NOT NULL CHECK (category IN ('toll','parking','fuel','other')),
  amount INTEGER NOT NULL CHECK (amount > 0),
  description TEXT NOT NULL,
  trip_number TEXT,
  receipt_photo TEXT,
  status TEXT NOT NULL
    CHECK (status IN ('submitted','approved','rejected','paid')),
  transfer_date TEXT,
  transfer_amount INTEGER,
  transfer_proof TEXT
)''',
  '''
CREATE TABLE reimbursement_timeline (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  reimbursement_id INTEGER NOT NULL
    REFERENCES reimbursement(id) ON DELETE CASCADE,
  status TEXT NOT NULL
    CHECK (status IN ('submitted','approved','rejected','paid')),
  at TEXT NOT NULL,
  actor TEXT NOT NULL,
  note TEXT
)''',
];

Map<String, Object?> _draftRow(ReimburseDraft d) => {
  'expense_date': _day(d.date),
  'category': d.category,
  'amount': d.amount,
  'description': d.description,
  'trip_number': d.tripNumber,
  // ponytail: demo menyimpan banyak path dipisah baris baru di satu kolom.
  'receipt_photo': d.receiptPhotos.isEmpty ? null : d.receiptPhotos.join('\n'),
};

Future<void> _step(
  DatabaseExecutor db,
  int id,
  ReimburseStatus status,
  DateTime at,
  String? note, {
  String actor = driverActor,
}) => db.insert('reimbursement_timeline', {
  'reimbursement_id': id,
  'status': status.name,
  'at': at.toIso8601String(),
  'actor': actor,
  'note': note,
});

Reimbursement _fromRow(Map<String, Object?> r, List<TimelineEntry> timeline) {
  final transferDate = r['transfer_date'] as String?;
  final category = ReimburseCategory.values.byName(r['category']! as String);
  return (
    id: '${r['id']}',
    number: r['number']! as String,
    draft: (
      date: DateTime.parse(r['expense_date']! as String),
      category: category.name,
      categoryLabel: category.label,
      amount: r['amount']! as int,
      description: r['description']! as String,
      tripNumber: r['trip_number'] as String?,
      receiptPhotos: [...?(r['receipt_photo'] as String?)?.split('\n')],
    ),
    status: ReimburseStatus.values.byName(r['status']! as String),
    timeline: timeline,
    transfer: transferDate == null
        ? null
        : (
            date: DateTime.parse(transferDate),
            amount: r['transfer_amount']! as int,
            proof: r['transfer_proof'] as String?,
            proofMime: null,
          ),
  );
}

Map<String, Object?> _map(Object? j) => (j! as Map).cast<String, Object?>();

/// Isian multipart server. Foto hanya bila file HP (bukan URL nota lama).
Multipart _form(ReimburseDraft d) => (
  fields: {
    'expense_date': _day(d.date),
    'category': d.category,
    'amount': '${d.amount}',
    'description': d.description,
    'trip_number': ?d.tripNumber,
  },
  files: [
    for (final p in d.receiptPhotos)
      if (!p.startsWith('http')) ('receipt_photo', p),
  ],
);

DateTime _at(Object? v) => DateTime.parse(v! as String).toLocal();

/// `MReimbursementSummary` / `MReimbursement` → [Reimbursement]. Ringkasan
/// tanpa keterangan/timeline (dimuat lewat [ReimburseStore.loadDetail]).
@visibleForTesting
Reimbursement reimbursementFromApi(Map<String, Object?> j) => (
  id: j['id']! as String,
  number: j['number']! as String,
  draft: (
    date: DateTime.parse(j['expense_date']! as String),
    category: j['category']! as String,
    categoryLabel: (j['category_label'] as String?) ?? '${j['category']}',
    amount: (j['amount']! as num).toInt(),
    description: (j['description'] as String?) ?? '',
    tripNumber: j['trip_number'] as String?,
    receiptPhotos: switch (j['receipt_photo_urls']) {
      final List urls when urls.isNotEmpty => [for (final u in urls) '$u'],
      _ => [?j['receipt_photo_url'] as String?],
    },
  ),
  status: ReimburseStatus.values.byName(j['status']! as String),
  timeline: [
    for (final e in (j['timeline'] as List?) ?? const [])
      if (e case {'status': final String status, 'at': final String at})
        (
          status: ReimburseStatus.values.byName(status),
          at: _at(at),
          // Driver = "Anda (driver)", seperti data perangkat.
          actor: e['actor_role'] == 'driver'
              ? driverActor
              : (e['actor_name'] as String?) ?? '-',
          note: e['note'] as String?,
        ),
  ],
  transfer: switch (j['transfer']) {
    {'transfer_date': final String date, 'transfer_amount': final num amt} => (
      date: DateTime.parse(date),
      amount: amt.toInt(),
      proof: (j['transfer'] as Map)['proof_url'] as String?,
      proofMime: (j['transfer'] as Map)['proof_mime'] as String?,
    ),
    _ => null,
  },
);

/// MOCK/DEMO: contoh awal satu per status; pelaku fiktif (peran KAK).
Future<void> _seed(Database db) async {
  const approver = 'Group Head HC (contoh)';
  const finance = 'Finance (contoh)';
  final seeds =
      <
        (
          String,
          String,
          ReimburseCategory,
          int,
          String,
          String?,
          ReimburseStatus,
          List<(ReimburseStatus, String, String, String?)>,
        )
      >[
        (
          'RMB-202610-0001',
          '2026-10-01',
          ReimburseCategory.other,
          75000,
          'Cuci kendaraan dinas (contoh)',
          null,
          ReimburseStatus.rejected,
          [
            (ReimburseStatus.submitted, '2026-10-01T17:05', driverActor, null),
            (
              ReimburseStatus.rejected,
              '2026-10-02T09:20',
              approver,
              'Foto nota buram, nominal tidak terbaca. Unggah ulang foto nota.',
            ),
          ],
        ),
        (
          'RMB-202610-0002',
          '2026-10-03',
          ReimburseCategory.parking,
          20000,
          'Parkir di Kantor Cabang (contoh)',
          null,
          ReimburseStatus.paid,
          [
            (ReimburseStatus.submitted, '2026-10-03T16:40', driverActor, null),
            (ReimburseStatus.approved, '2026-10-04T08:15', approver, null),
            (
              ReimburseStatus.paid,
              '2026-10-06T11:00',
              finance,
              'Ditransfer ke rekening driver.',
            ),
          ],
        ),
        (
          'RMB-202610-0003',
          '2026-10-06',
          ReimburseCategory.fuel,
          300000,
          'Isi BBM sebelum trip luar kota (contoh)',
          null,
          ReimburseStatus.approved,
          [
            (ReimburseStatus.submitted, '2026-10-06T18:10', driverActor, null),
            (ReimburseStatus.approved, '2026-10-07T10:30', approver, null),
          ],
        ),
        (
          'RMB-202610-0004',
          '2026-10-08',
          ReimburseCategory.toll,
          45000,
          'Tol Kantor Pusat → Bandara (contoh)',
          'TRP-20261008-0003',
          ReimburseStatus.submitted,
          [(ReimburseStatus.submitted, '2026-10-08T17:30', driverActor, null)],
        ),
      ];
  for (final (number, date, category, amount, desc, trip, status, steps)
      in seeds) {
    final id = await db.insert('reimbursement', {
      'number': number,
      'expense_date': date,
      'category': category.name,
      'amount': amount,
      'description': desc,
      'trip_number': trip,
      'status': status.name,
      if (status == ReimburseStatus.paid) ...{
        'transfer_date': '2026-10-06',
        'transfer_amount': amount,
      },
    });
    for (final (s, at, actor, note) in steps) {
      await _step(db, id, s, DateTime.parse(at), note, actor: actor);
    }
  }
}
