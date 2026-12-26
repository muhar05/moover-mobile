import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/themes/theme.dart';
import '../core/widgets/widgets.dart';
import '../login/app_data.dart';
import '../login/session.dart' show ApiException, session;
import '../main_menu/mock_data.dart' show pastTrips, tripDestination;
import 'reimburse_detail_screen.dart' show RejectionNote, shortDate;
import 'reimburse_store.dart';

/// Foto nota dari kamera belakang (galeri Q-B6 Perlu konfirmasi); null =
/// dibatalkan. Tes menggantinya.
Future<String?> Function() takeReceiptPhoto = () async =>
    (await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 1600,
      imageQuality: 75,
    ))?.path;

/// S15 Form Reimburse, baru/ajukan ulang (KAK §5.1.15, §6.4). Usulan aktif;
/// SQLite (pemilik project 2026-10-14), tanpa "berhasil" (D10). Batas
/// nominal dan galeri: Q-B6. Pop: nomor baru atau '' (ajukan ulang).
class ReimburseFormScreen extends StatefulWidget {
  const ReimburseFormScreen({super.key, this.resubmit});

  final Reimbursement? resubmit;

  @override
  State<ReimburseFormScreen> createState() => _ReimburseFormScreenState();
}

class _ReimburseFormScreenState extends State<ReimburseFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _old = widget.resubmit?.draft;
  late DateTime _date = _old?.date ?? DateUtils.dateOnly(DateTime.now());

  /// Kode kategori (demo: nama enum; server: CAT-*).
  late String? _category = _old?.category;
  late final _amount = TextEditingController(text: _old?.amount.toString());
  late final _description = TextEditingController(text: _old?.description);
  late String? _trip = _old?.tripNumber;

  /// Foto nota 1–5 (server; pemilik project 2026-12-24): path file HP atau
  /// URL nota lama. [_simulated] = foto simulasi (non-release, demo).
  late final _photos = [...?_old?.receiptPhotos];
  late bool _simulated = _old != null && _old.receiptPhotos.isEmpty;
  bool _photoMissing = false;
  String? _cameraError;
  String? _saveError;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    // ponytail: batas tanggal mundur Belum ditentukan; 1 tahun ke belakang.
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(today.year - 1, today.month, today.day),
      lastDate: today,
      helpText: 'Tanggal pengeluaran',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _takePhoto() async {
    setState(() => _cameraError = null);
    try {
      final photo = await takeReceiptPhoto();
      if (photo == null) return; // dibatalkan
      if (await File(photo).length() > maxReceiptBytes) {
        if (mounted) {
          setState(
            () => _cameraError = 'Ukuran foto lebih dari 1 MB. Foto ulang.',
          );
        }
        return;
      }
      final kept = await keepReceiptPhoto(photo);
      if (!mounted) return;
      setState(() {
        // Nota lama dari server diganti seluruhnya saat difoto ulang.
        _photos
          ..removeWhere((p) => p.startsWith('http'))
          ..add(kept);
        _simulated = false;
        _photoMissing = false;
      });
    } on Exception {
      if (mounted) {
        setState(
          () => _cameraError = 'Kamera tidak dapat dibuka. Izinkan akses kamera, lalu coba lagi.',
        );
      }
    }
  }

  Future<void> _submit() async {
    // Server mewajibkan file foto asli (simulasi hanya demo).
    final server = session.driver != null;
    final hasPhoto = _photos.isNotEmpty || (_simulated && !server);
    setState(() {
      _photoMissing = !hasPhoto;
      _saveError = null;
    });
    if (!_form.currentState!.validate() || !hasPhoto) return;
    setState(() => _busy = true);
    final categories = appData.reimburseCategoryList;
    final ReimburseDraft draft = (
      date: _date,
      category: _category!,
      categoryLabel: categories
          .firstWhere((c) => c.$1 == _category, orElse: () => ('', ''))
          .$2,
      amount: int.parse(_amount.text),
      description: _description.text.trim(),
      tripNumber: _trip,
      receiptPhotos: List.of(_photos),
    );
    try {
      final old = widget.resubmit;
      final number = old == null
          ? await reimburseStore.submit(draft)
          : await reimburseStore.resubmit(old.id, draft).then((_) => '');
      if (mounted) Navigator.of(context).pop(number);
    } on ApiException catch (e) {
      debugPrint('Reimburse ditolak: ${e.status} ${e.code} ${e.requestId}');
      if (mounted) {
        setState(() {
          _busy = false;
          _saveError = e.detail;
        });
      }
    } on Exception {
      if (mounted) {
        setState(() {
          _busy = false;
          _saveError = 'Pengajuan gagal disimpan. Coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final old = widget.resubmit;
    final note = old == null ? null : rejectionNote(old);
    final errorStyle = textTheme.bodySmall?.copyWith(
      color: StatusTone.err.foreground, // 6,54:1 di putih
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          old == null ? 'Ajukan reimburse' : 'Ajukan ulang',
          style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            MooverSpace.screen,
            MooverSpace.sm,
            MooverSpace.screen,
            MooverSpace.xxl,
          ),
          children: [
            if (old != null) ...[
              Text(
                old.number,
                style: textTheme.bodySmall?.copyWith(
                  color: MooverColors.textMuted,
                  fontFeatures: tabularFigures,
                ),
              ),
              const SizedBox(height: MooverSpace.sm),
              if (note != null) RejectionNote(note),
              const SizedBox(height: MooverSpace.lg),
            ],
            MooverField(
              label: 'Tanggal',
              child: TextFormField(
                key: ValueKey(_date),
                initialValue: shortDate(_date),
                readOnly: true,
                onTap: _busy ? null : _pickDate,
                decoration: const InputDecoration(
                  prefixIcon: Icon(LucideIcons.calendar),
                ),
              ),
            ),
            const SizedBox(height: MooverSpace.lg),
            MooverField(
              label: 'Kategori',
              child: DropdownButtonFormField<String>(
                // Kategori lama sudah tidak ada di server: pilih ulang.
                initialValue:
                    appData.reimburseCategoryList.any((c) => c.$1 == _category)
                    ? _category
                    : null,
                isExpanded: true, // teks 200% di 320dp
                hint: const Text('Pilih kategori'),
                decoration: const InputDecoration(
                  prefixIcon: Icon(LucideIcons.tag),
                ),
                items: [
                  for (final (code, label) in appData.reimburseCategoryList)
                    DropdownMenuItem(value: code, child: Text(label)),
                ],
                onChanged: _busy ? null : (c) => setState(() => _category = c),
                validator: (c) => c == null ? 'Pilih kategori.' : null,
              ),
            ),
            const SizedBox(height: MooverSpace.lg),
            MooverField(
              label: 'Nominal',
              child: TextFormField(
                controller: _amount,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: const InputDecoration(
                  hintText: '0',
                  prefixIcon: Icon(LucideIcons.banknote),
                  prefixText: 'Rp ',
                ),
                validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                    ? 'Isi nominal lebih dari 0.'
                    : null,
              ),
            ),
            const SizedBox(height: MooverSpace.lg),
            MooverField(
              label: 'Keterangan',
              child: TextFormField(
                controller: _description,
                enabled: !_busy,
                minLines: 2,
                maxLines: 4,
                maxLength: 200, // ponytail: batas panjang Belum ditentukan.
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Untuk apa biaya ini',
                  prefixIcon: Icon(LucideIcons.fileText),
                ),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Isi keterangan.' : null,
              ),
            ),
            const SizedBox(height: MooverSpace.sm),
            MooverField(
              label: 'Trip terkait (opsional)',
              child: DropdownButtonFormField<String?>(
                initialValue: _trip,
                isExpanded: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(LucideIcons.car),
                ),
                items: [
                  const DropdownMenuItem(child: Text('Tanpa trip')),
                  for (final t in pastTrips())
                    DropdownMenuItem(
                      value: t.number,
                      child: Text(
                        '${t.date} · ${tripDestination(t)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _busy ? null : (t) => setState(() => _trip = t),
              ),
            ),
            const SizedBox(height: MooverSpace.xl),
            Semantics(
              header: true,
              child: Text('Foto nota', style: textTheme.titleSmall),
            ),
            const SizedBox(height: MooverSpace.sm),
            if (_simulated && _photos.isEmpty) ...[
              const ReceiptPhoto(null),
              const SizedBox(height: MooverSpace.sm),
            ],
            for (final (i, p) in _photos.indexed) ...[
              Stack(
                children: [
                  ReceiptPhoto(p),
                  Positioned(
                    top: MooverSpace.xs,
                    right: MooverSpace.xs,
                    child: IconButton.filled(
                      tooltip: 'Hapus foto nota ${i + 1}',
                      onPressed: _busy
                          ? null
                          : () => setState(() => _photos.removeAt(i)),
                      style: IconButton.styleFrom(
                        backgroundColor: MooverColors.surface,
                        foregroundColor: StatusTone.err.foreground,
                      ),
                      icon: const Icon(LucideIcons.trash2),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MooverSpace.sm),
            ],
            if (_photos.length < maxReceiptPhotos)
              OutlinedButton.icon(
                onPressed: _busy ? null : _takePhoto,
                icon: const Icon(LucideIcons.camera),
                label: Text(
                  _photos.isEmpty
                      ? 'Ambil foto nota'
                      : 'Tambah foto (${_photos.length}/$maxReceiptPhotos)',
                ),
              )
            else
              Text(
                'Maksimal $maxReceiptPhotos foto nota.',
                style: textTheme.bodySmall?.copyWith(
                  color: MooverColors.textMuted,
                ),
              ),
            if (_photos.any((p) => p.startsWith('http')))
              Padding(
                padding: const EdgeInsets.only(top: MooverSpace.sm),
                child: Text(
                  'Foto baru menggantikan semua nota lama.',
                  style: textTheme.bodySmall?.copyWith(
                    color: MooverColors.textMuted,
                  ),
                ),
              ),
            // Emulator tanpa kamera; tidak ada di build release.
            if (!kReleaseMode && _photos.isEmpty && !_simulated)
              TextButton(
                onPressed: () => setState(() {
                  _simulated = true;
                  _photoMissing = false;
                }),
                child: const Text('Simulasi tanpa kamera'),
              ),
            for (final e in [
              if (_photoMissing) 'Ambil foto nota.',
              ?_cameraError,
            ])
              Padding(
                padding: const EdgeInsets.only(top: MooverSpace.sm),
                child: Text(e, style: errorStyle),
              ),
            const SizedBox(height: MooverSpace.xl),
            if (_saveError case final error?) ...[
              Text(error, style: errorStyle, textAlign: TextAlign.center),
              const SizedBox(height: MooverSpace.sm),
            ],
            PrimaryButton(
              label: old == null ? 'Kirim pengajuan' : 'Kirim ulang',
              onPressed: _submit,
              busy: _busy,
            ),
            if (session.driver == null) ...[
              const SizedBox(height: MooverSpace.sm),
              Text(
                'Demo: pengajuan disimpan di perangkat, belum dikirim ke '
                'server.',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: MooverColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Foto nota / bukti: path file HP, URL server, atau null (contoh).
class ReceiptPhoto extends StatelessWidget {
  const ReceiptPhoto(this.path, {super.key, this.label = 'Foto nota'});

  final String? path;
  final String label;

  @override
  Widget build(BuildContext context) {
    final path = this.path;
    final file = path == null || path.startsWith('http') ? null : File(path);
    return ClipRRect(
      borderRadius: BorderRadius.circular(MooverRadius.md),
      child: Container(
        height: 180,
        color: MooverColors.blueTint,
        alignment: Alignment.center,
        child: path != null && path.startsWith('http')
            // Server: URL presigned 15 menit.
            ? Image.network(
                path,
                fit: BoxFit.cover,
                width: double.infinity,
                semanticLabel: label,
                errorBuilder: (_, _, _) => Icon(
                  LucideIcons.imageOff,
                  size: 48,
                  color: MooverColors.primary,
                  semanticLabel: '$label tidak dapat dimuat',
                ),
              )
            : file != null && file.existsSync()
            ? Image.file(
                file,
                fit: BoxFit.cover,
                width: double.infinity,
                semanticLabel: label,
                errorBuilder: (_, _, _) => Icon(
                  LucideIcons.imageOff,
                  size: 48,
                  color: MooverColors.primary,
                  semanticLabel: '$label tidak dapat dimuat',
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                spacing: MooverSpace.sm,
                children: [
                  const Icon(
                    LucideIcons.receipt,
                    size: 48,
                    color: MooverColors.primary,
                  ),
                  // muted di blueTint 5,58:1.
                  Text(
                    'Foto nota contoh',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: MooverColors.textMuted),
                  ),
                ],
              ),
      ),
    );
  }
}
