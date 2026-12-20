part of 'trip_detail_screen.dart';

/// Titik dan nama tempat hasil [LocationPickerScreen].
typedef PickedLocation = ({LatLng point, String name});

/// Nama tempat dari titik peta; null = tidak ditemukan. Tes menggantinya.
/// API Moover GET /app/geo/reverse (proxy Nominatim di server, 2026-12-17);
/// 404 = tidak ditemukan → app memakai "Titik lat, lng".
@visibleForTesting
Future<String?> Function(LatLng) reverseGeocode = (p) async {
  try {
    final json = await session.authed(
      'GET',
      '/app/geo/reverse?lat=${p.latitude}&lng=${p.longitude}',
    );
    return switch (json) {
      {'name': final String name} when name.trim().isNotEmpty => name,
      _ => null,
    };
  } on ApiException catch (e) {
    if (e.status == 404) return null;
    rethrow;
  }
};

/// Cari tempat dari teks (Indonesia, maks. 8). Tes menggantinya.
/// API Moover GET /app/geo/search (cache 24 jam di server, 2026-12-17);
/// server meminta 3–120 karakter.
@visibleForTesting
Future<List<PickedLocation>> Function(String) searchPlaces = (q) async =>
    placesFromApi(
      await session.authed(
        'GET',
        '/app/geo/search?q=${Uri.encodeQueryComponent(q)}',
      ),
    );

/// `MPlace[]` dari server; entri rusak dilewati.
@visibleForTesting
List<PickedLocation> placesFromApi(Object? json) => [
  if (json is List)
    for (final p in json)
      if (p case {
        'name': final String name,
        'coords': {'lat': final num lat, 'lng': final num lng},
      })
        (point: LatLng(lat.toDouble(), lng.toDouble()), name: name),
];

/// Pilih lokasi S11 (KAK §9.2); nama otomatis dari titik (pemilik project
/// 2026-10-14), offline = koordinat. GPS: Q-T4, Belum ditentukan.
/// ponytail: cari saat tombol Cari (server antre 1 req/dtk ke Nominatim).
class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({super.key, required this.title, this.initial});

  final String title;
  final LatLng? initial;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final _map = MapController();
  final _query = TextEditingController();
  bool _failed = false;
  bool _busy = false;

  /// Hasil yang dipilih; dihapus bila peta digeser sesudahnya.
  PickedLocation? _chosen;

  /// null = daftar hasil tertutup; [_searching] = sedang mencari.
  List<PickedLocation>? _results;
  bool _searching = false;
  String? _searchError;

  Future<void> _search(String q) async {
    if (q.trim().isEmpty) return;
    // Batas server 3–120 karakter (422 bila kurang).
    if (q.trim().length < 3) {
      setState(() {
        _results = const [];
        _searchError = 'Ketik minimal 3 huruf.';
      });
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
      _results = const [];
    });
    try {
      final found = await searchPlaces(q.trim())
          .timeout(const Duration(seconds: 8));
      if (mounted) setState(() => _results = found);
    } on ApiException catch (e) {
      if (mounted) setState(() => _searchError = e.message);
    } on Exception {
      if (mounted) {
        setState(
          () => _searchError = 'Pencarian gagal. Periksa koneksi internet.',
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _choose(PickedLocation place) {
    FocusScope.of(context).unfocus();
    _map.move(place.point, 17);
    setState(() {
      _chosen = place;
      _results = null;
    });
  }

  void _closeResults() => setState(() {
    _query.clear();
    _results = null;
    _searchError = null;
  });

  Future<void> _confirm() async {
    final point = _map.camera.center;
    if (_chosen case final chosen?) {
      Navigator.of(context).pop<PickedLocation>(chosen);
      return;
    }
    setState(() => _busy = true);
    String? name;
    try {
      name = await reverseGeocode(point).timeout(const Duration(seconds: 8));
    } on Exception {
      // offline / timeout: koordinat
    }
    if (!mounted) return;
    Navigator.of(context).pop<PickedLocation>((
      point: point,
      name: (name ?? '').trim().isNotEmpty
          ? name!.trim()
          : 'Titik ${point.latitude.toStringAsFixed(5)}, '
                '${point.longitude.toStringAsFixed(5)}',
    ));
  }

  @override
  void dispose() {
    _map.dispose();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: MooverColors.textMuted);
    final results = _results;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              MooverSpace.screen,
              0,
              MooverSpace.screen,
              MooverSpace.md,
            ),
            child: TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: _search,
              decoration: InputDecoration(
                hintText: 'Cari nama tempat atau alamat',
                prefixIcon: const Icon(LucideIcons.search),
                suffixIcon: results == null
                    ? null
                    : IconButton(
                        tooltip: 'Tutup pencarian',
                        onPressed: _closeResults,
                        icon: const Icon(LucideIcons.x),
                      ),
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                ExcludeSemantics(
                  child: FlutterMap(
                    mapController: _map,
                    options: MapOptions(
                      initialCenter: widget.initial ?? kantorPusat,
                      initialZoom: 16,
                      backgroundColor: MooverColors.blueTint,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                      // Peta digeser setelah memilih hasil: titik baru.
                      onPositionChanged: (_, gesture) {
                        if (gesture && _chosen != null) {
                          setState(() => _chosen = null);
                        }
                      },
                    ),
                    children: [
                      _osmTiles(() {
                        if (!_failed && mounted) {
                          setState(() => _failed = true);
                        }
                      }),
                      _osmAttribution(context),
                    ],
                  ),
                ),
                // Pin tetap di tengah; ujung bawah pin = titik terpilih.
                const IgnorePointer(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 40),
                      child: Icon(
                        LucideIcons.mapPin,
                        size: 40,
                        color: MooverColors.navy,
                      ),
                    ),
                  ),
                ),
                if (_failed) _mapError(context),
                // Daftar hasil menutupi peta (peta tetap ada untuk [_choose]).
                if (results != null)
                  Positioned.fill(
                    child: Material(
                      color: MooverColors.surface,
                      child: _searching
                          // Maskot Memuat/Kosong/Terkendala (pemilik project
                          // 2026-12-20). Scroll: keyboard terbuka + teks 200%.
                          ? const Center(
                              child: MooverMascot(mood: MascotMood.loading),
                            )
                          : _searchError != null || results.isEmpty
                          ? SingleChildScrollView(
                              child: EmptyView(
                                mood: _searchError != null
                                    ? MascotMood.alert
                                    : MascotMood.notFound,
                                message:
                                    _searchError ??
                                    'Tempat tidak ditemukan. Coba kata lain '
                                        'atau pilih dari peta.',
                              ),
                            )
                          : ListView(
                              children: [
                                for (final place in results)
                                  ListTile(
                                    leading: const Icon(LucideIcons.mapPin),
                                    title: Text(place.name),
                                    onTap: () => _choose(place),
                                  ),
                              ],
                            ),
                    ),
                  ),
              ],
            ),
          ),
          // Keyboard terbuka: sembunyikan agar peta/hasil tetap muat.
          if (MediaQuery.viewInsetsOf(context).bottom == 0 && results == null)
            // Teks besar: panel digulir. ponytail: batas 40% empiris
            // (320dp, teks 200%).
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.4,
              ),
              child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    MooverSpace.screen,
                    MooverSpace.lg,
                    MooverSpace.screen,
                    MooverSpace.lg + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: MooverSpace.md,
                    children: [
                      Text(
                        _chosen?.name ??
                            'Cari tempat, atau geser peta sampai pin '
                                'berada di lokasi.',
                        textAlign: TextAlign.center,
                        style: _chosen == null ? muted : textTheme.titleSmall,
                      ),
                      PrimaryButton(
                        label: 'Pilih titik ini',
                        onPressed: _confirm,
                        busy: _busy,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
