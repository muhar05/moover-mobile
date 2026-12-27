import 'dart:math';

import 'package:flutter/material.dart';

import '../themes/theme.dart' show mooverFontFamily;

/// Ekspresi maskot, dari lembar assets/maskot/maskot_moover.jpeg (pemilik
/// project 2026-12-20).
enum MascotMood {
  /// Senang: Beranda, login.
  happy,

  /// Bingung: 404 / tidak ditemukan.
  confused,

  /// Tidur: data kosong.
  sleeping,

  /// Terkendala: lapor admin.
  alert,

  /// Berhasil: selesai.
  success,

  /// Memuat: proses.
  loading,

  /// Offline: putus koneksi.
  offline,

  /// Kosong: pencarian tidak ada hasil.
  notFound,
}

/// Maskot Moover digambar ulang dengan kode (bukan gambar) agar bisa
/// bergerak sederhana: melayang, berkedip, dan gerak per ekspresi. Reduced
/// motion: diam. Dekoratif: tidak dibaca pembaca layar (pesan tetap di teks
/// layar). ponytail: versi flat dari ilustrasi asli (tanpa tekstur/shading);
/// ganti dengan aset vektor/Lottie dari desainer bila perlu lebih detail.
class MooverMascot extends StatefulWidget {
  const MooverMascot({
    super.key,
    required this.mood,
    this.size = 120,
    this.background = true,
  });

  final MascotMood mood;

  /// Lebar; tinggi = lebar × [aspect].
  final double size;

  /// Lingkaran biru lembut di belakang (seperti lembar asli).
  final bool background;

  static const aspect = 140 / 120;

  /// Satu siklus gerak.
  static const period = Duration(milliseconds: 2400);

  @override
  State<MooverMascot> createState() => _MooverMascotState();
}

class _MooverMascotState extends State<MooverMascot>
    with SingleTickerProviderStateMixin {
  late final _t = AnimationController(
    vsync: this,
    duration: MooverMascot.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _t
        ..stop()
        ..value = 0.25; // pose diam, mata terbuka
    } else if (!_t.isAnimating) {
      _t.repeat();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: widget.size,
      height: widget.size * MooverMascot.aspect,
      child: CustomPaint(
        painter: MascotPainter(widget.mood, _t, background: widget.background),
      ),
    ),
  );
}

// Warna ilustrasi dari lembar maskot (bukan token UI, seperti
// road_illustration): kepala biru, jas navy, dasi ∞ biru muda.
const _blue = Color(0xFF2F63B5);
const _ink = Color(0xFF13233F);
const _suit = Color(0xFF1D2D4A);
const _lapel = Color(0xFF34486C);
const _tie = Color(0xFF86B8EA);
const _tieInk = Color(0xFF3B74BA);
const _cheek = Color(0x66F08A8A);
const _mouth = Color(0xFF7A2230);
const _tongue = Color(0xFFE77F8C);
const _white = Color(0xFFF8F5EF);
const _gold = Color(0xFFE3A33B);
const _glow = Color(0xFFDCE8F6);
const _drop = Color(0xFF8FBFEA);

/// Pelukis maskot di kotak desain 120×140, diskalakan ke ukuran widget.
@visibleForTesting
class MascotPainter extends CustomPainter {
  MascotPainter(this.mood, this.t, {this.background = true})
    : super(repaint: t);

  final MascotMood mood;
  final Animation<double> t;
  final bool background;

  static const _head = Offset(60, 50);
  static const _r = 38.0;
  static const _tip = Offset(60, 132);
  static const _lens = [Offset(45, 54), Offset(75, 54)];

  Paint get _stroke => Paint()
    ..color = _ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.6
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    final wave = sin(2 * pi * v);
    canvas
      ..save()
      ..scale(size.width / 120);
    if (background) {
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(60, 72), width: 116, height: 136),
        Paint()
          ..shader =
              const RadialGradient(
                colors: [_glow, Color(0x00DCE8F6)],
                stops: [0.65, 1],
              ).createShader(
                Rect.fromCenter(
                  center: const Offset(60, 72),
                  width: 116,
                  height: 136,
                ),
              ),
      );
    }
    // Melayang naik-turun; tidur = bernapas.
    if (mood == MascotMood.sleeping) {
      final s = 1 + 0.015 * wave;
      canvas
        ..translate(60, 132)
        ..scale(s, 1 + 0.025 * wave)
        ..translate(-60, -132);
    } else {
      canvas.translate(0, 2 * wave);
    }
    _body(canvas);
    _face(canvas, v);
    _hands(canvas, v);
    _props(canvas, v);
    canvas.restore();
  }

  Path _pin() {
    final d = (_tip - _head).distance;
    final theta = acos(_r / d);
    final left = _head + Offset(-_r * sin(theta), _r * cos(theta));
    final right = _head + Offset(_r * sin(theta), _r * cos(theta));
    final start = atan2(left.dy - _head.dy, left.dx - _head.dx);
    final end = atan2(right.dy - _head.dy, right.dx - _head.dx) + 2 * pi;
    return Path()
      ..moveTo(_tip.dx, _tip.dy)
      ..lineTo(left.dx, left.dy)
      ..arcTo(
        Rect.fromCircle(center: _head, radius: _r),
        start,
        end - start,
        false,
      )
      ..close();
  }

  void _body(Canvas canvas) {
    // Telinga di belakang kepala.
    for (final x in [21.0, 99.0]) {
      final ear = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, 54), width: 7, height: 13),
        const Radius.circular(3.5),
      );
      canvas
        ..drawRRect(ear, Paint()..color = _blue)
        ..drawRRect(ear, _stroke..strokeWidth = 2);
    }
    final pin = _pin();
    canvas
      ..drawPath(pin, Paint()..color = _blue)
      ..save()
      ..clipPath(pin)
      // Kilap kepala.
      ..drawCircle(
        const Offset(46, 30),
        26,
        Paint()..color = const Color(0x1FFFFFFF),
      );
    // Jas dengan kerah V, kemeja putih, garis lapel.
    final suit = Path()
      ..moveTo(0, 72)
      ..lineTo(45, 80)
      ..lineTo(60, 99)
      ..lineTo(75, 80)
      ..lineTo(120, 72)
      ..lineTo(120, 140)
      ..lineTo(0, 140)
      ..close();
    canvas
      ..drawPath(suit, Paint()..color = _suit)
      ..drawPath(
        Path()
          ..moveTo(50, 81)
          ..lineTo(60, 95)
          ..lineTo(70, 81)
          ..close(),
        Paint()..color = _white,
      )
      ..drawPath(
        Path()
          ..moveTo(45, 80)
          ..lineTo(60, 120)
          ..lineTo(75, 80),
        Paint()
          ..color = _lapel
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      )
      ..drawPath(
        Path()
          ..moveTo(0, 72)
          ..lineTo(45, 80)
          ..lineTo(60, 99)
          ..lineTo(75, 80)
          ..lineTo(120, 72),
        _stroke..strokeWidth = 2,
      )
      ..restore()
      ..drawPath(pin, _stroke..strokeWidth = 3);
    _tieKnot(canvas, const Offset(60, 88));
  }

  /// Dasi kupu-kupu ∞ (logo Moover): lemniskat.
  void _tieKnot(Canvas canvas, Offset c) {
    final path = Path();
    for (var i = 0; i <= 48; i++) {
      final a = 2 * pi * i / 48;
      final den = 1 + pow(sin(a), 2);
      final p = c + Offset(11 * cos(a) / den, 11 * sin(a) * cos(a) / den);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = _tieInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(
        path,
        Paint()
          ..color = _tie
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
  }

  void _face(Canvas canvas, double v) {
    final blink = (v > 0.90 && v < 0.96) ? 0.12 : 1.0;
    final open = switch (mood) {
      MascotMood.sleeping => 0.0,
      MascotMood.loading || MascotMood.offline => 1.0,
      _ => blink,
    };
    final look = switch (mood) {
      MascotMood.happy || MascotMood.success => const Offset(1.6, -0.4),
      MascotMood.loading => Offset(2.4 * cos(2 * pi * v), -1.6),
      MascotMood.offline => const Offset(0.6, 2.4),
      _ => Offset.zero,
    };
    // Pipi.
    for (final x in [36.0, 84.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 68), width: 11, height: 7),
        Paint()..color = _cheek,
      );
    }
    for (final (i, c) in _lens.indexed) {
      if (mood == MascotMood.sleeping) {
        _closedEye(canvas, c);
      } else if (mood == MascotMood.confused && i == 0) {
        _chevronEye(canvas, c);
      } else {
        final big =
            mood == MascotMood.alert || (mood == MascotMood.notFound && i == 1);
        _eye(canvas, c, look, open, big: big);
      }
    }
    _brows(canvas, v);
    // Kacamata: lensa, jembatan, gagang ke telinga.
    final ring = _stroke..strokeWidth = 3.2;
    for (final c in _lens) {
      canvas.drawCircle(c, 12.5, ring);
    }
    canvas
      ..drawPath(
        Path()
          ..moveTo(57.5, 52)
          ..quadraticBezierTo(60, 48.5, 62.5, 52),
        ring,
      )
      ..drawLine(const Offset(32.5, 53), const Offset(22, 51), ring)
      ..drawLine(const Offset(87.5, 53), const Offset(98, 51), ring);
    _mouthShape(canvas, v);
  }

  void _eye(
    Canvas canvas,
    Offset c,
    Offset look,
    double open, {
    bool big = false,
  }) {
    final w = big ? 14.0 : 12.0;
    final h = (big ? 17.0 : 15.0) * open;
    canvas.drawOval(
      Rect.fromCenter(center: c, width: w, height: max(h, 1.6)),
      Paint()..color = _white,
    );
    if (open < 0.5) return;
    final pr = big ? 3.6 : 4.4;
    final p = c + look;
    canvas
      ..drawCircle(p, pr, Paint()..color = _ink)
      ..drawCircle(
        p + const Offset(-1.4, -1.6),
        1.4,
        Paint()..color = Colors.white,
      );
  }

  void _closedEye(Canvas canvas, Offset c) => canvas.drawPath(
    Path()
      ..moveTo(c.dx - 6, c.dy - 1)
      ..quadraticBezierTo(c.dx, c.dy + 5, c.dx + 6, c.dy - 1),
    _stroke..strokeWidth = 2.2,
  );

  void _chevronEye(Canvas canvas, Offset c) {
    canvas
      ..drawCircle(c, 9, Paint()..color = _white)
      ..drawPath(
        Path()
          ..moveTo(c.dx - 3, c.dy - 4)
          ..lineTo(c.dx + 3, c.dy)
          ..lineTo(c.dx - 3, c.dy + 4),
        _stroke..strokeWidth = 2.4,
      );
  }

  void _brows(Canvas canvas, double v) {
    final s = _stroke..strokeWidth = 2.2;
    switch (mood) {
      case MascotMood.confused:
        canvas.drawLine(const Offset(37, 36), const Offset(50, 39), s);
      case MascotMood.alert:
        canvas
          ..drawLine(const Offset(39, 36), const Offset(50, 35), s)
          ..drawLine(const Offset(70, 35), const Offset(81, 36), s);
      case MascotMood.offline:
        canvas
          ..drawLine(const Offset(38, 39), const Offset(50, 35), s)
          ..drawLine(const Offset(70, 35), const Offset(82, 39), s);
      case MascotMood.loading:
        canvas.drawLine(const Offset(70, 36), const Offset(81, 34), s);
      default:
    }
  }

  void _mouthShape(Canvas canvas, double v) {
    const c = Offset(60, 74);
    final ink = _stroke..strokeWidth = 2.2;
    switch (mood) {
      case MascotMood.happy || MascotMood.success:
        final m = Path()
          ..moveTo(c.dx - 9, c.dy - 2)
          ..quadraticBezierTo(c.dx, c.dy - 3, c.dx + 9, c.dy - 2)
          ..quadraticBezierTo(c.dx + 6, c.dy + 10, c.dx, c.dy + 10)
          ..quadraticBezierTo(c.dx - 6, c.dy + 10, c.dx - 9, c.dy - 2)
          ..close();
        canvas
          ..drawPath(m, Paint()..color = _mouth)
          ..save()
          ..clipPath(m)
          ..drawOval(
            Rect.fromCenter(
              center: c + const Offset(0, 9),
              width: 12,
              height: 8,
            ),
            Paint()..color = _tongue,
          )
          ..drawRect(
            Rect.fromLTWH(c.dx - 9, c.dy - 3, 18, 3),
            Paint()..color = Colors.white,
          )
          ..restore()
          ..drawPath(m, ink);
      case MascotMood.confused || MascotMood.offline:
        final w = Path()..moveTo(c.dx - 7, c.dy + 2);
        for (var i = 1; i <= 4; i++) {
          w.lineTo(c.dx - 7 + i * 3.5, c.dy + (i.isOdd ? -0.5 : 2));
        }
        canvas.drawPath(w, ink);
      case MascotMood.sleeping || MascotMood.notFound:
        canvas
          ..drawOval(
            Rect.fromCenter(
              center: c + const Offset(0, 2),
              width: 5,
              height: 6,
            ),
            Paint()..color = _mouth,
          )
          ..drawOval(
            Rect.fromCenter(
              center: c + const Offset(0, 2),
              width: 5,
              height: 6,
            ),
            ink..strokeWidth = 1.6,
          );
      case MascotMood.alert:
        final o = Rect.fromCenter(
          center: c + const Offset(0, 3),
          width: 8,
          height: 10,
        );
        canvas
          ..drawOval(o, Paint()..color = _mouth)
          ..drawOval(o, ink..strokeWidth = 1.8);
      case MascotMood.loading:
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - 6, c.dy + 3)
            ..quadraticBezierTo(c.dx, c.dy + 4, c.dx + 5, c.dy + 1),
          ink,
        );
    }
  }

  void _hands(Canvas canvas, double v) {
    final wave = sin(2 * pi * v);
    switch (mood) {
      case MascotMood.happy:
        _glove(canvas, const Offset(14, 94), angle: -0.5);
        _glove(canvas, const Offset(106, 76), angle: 0.4 + 0.35 * wave);
      case MascotMood.success:
        final up = -2 * wave.abs();
        _thumb(canvas, Offset(13, 100 + up));
        _thumb(canvas, Offset(107, 100 + up), mirror: true);
      case MascotMood.confused:
        _glove(canvas, Offset(24 + wave, 36 + wave), angle: -0.9);
        _glove(canvas, const Offset(98, 108), angle: 0.2);
      case MascotMood.sleeping:
        _glove(canvas, const Offset(26, 112), angle: -0.2);
        _glove(canvas, const Offset(94, 112), angle: 0.2);
      case MascotMood.alert:
        _glove(canvas, const Offset(16, 96), angle: -1.2);
        _phone(canvas, const Offset(103, 74));
        _glove(canvas, const Offset(102, 84), angle: 0.6);
      case MascotMood.loading:
        _glove(canvas, const Offset(50, 104), angle: -0.3);
      case MascotMood.offline:
        final gap = 3 * wave;
        _plug(canvas, Offset(24 - gap, 104), facingRight: true);
        _plug(canvas, Offset(96 + gap, 104), facingRight: false);
        _glove(canvas, Offset(20 - gap, 116), angle: -0.1);
        _glove(canvas, Offset(100 + gap, 116), angle: 0.1);
      case MascotMood.notFound:
        _glove(canvas, Offset(14, 92 + wave), angle: -0.4 + 0.25 * wave);
    }
  }

  /// Sarung tangan kartun: telapak + ibu jari + manset.
  void _glove(Canvas canvas, Offset c, {double angle = 0}) {
    final shape = Path.combine(
      PathOperation.union,
      Path.combine(
        PathOperation.union,
        Path()..addOval(Rect.fromCenter(center: c, width: 15, height: 13)),
        Path()..addOval(
          Rect.fromCenter(center: c + const Offset(-7, 1), width: 6, height: 9),
        ),
      ),
      Path()..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: c + const Offset(0, 8), width: 11, height: 5),
          const Radius.circular(2),
        ),
      ),
    );
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(angle)
      ..translate(-c.dx, -c.dy)
      ..drawPath(shape, Paint()..color = _white)
      ..drawPath(shape, _stroke..strokeWidth = 1.8)
      ..restore();
  }

  /// Jempol ke atas: kepalan miring (lipatan jari) + jempol di SISI atas
  /// kepalan, condong keluar, + manset. Bukan batang di tengah atas: itu
  /// terbaca jari tengah (pemilik project 2026-12-27). [mirror] = tangan
  /// kanan (jempol condong ke kanan).
  void _thumb(Canvas canvas, Offset c, {bool mirror = false}) {
    final ink = _stroke..strokeWidth = 1.8;
    final fill = Paint()..color = _white;
    canvas
      ..save()
      ..translate(c.dx, c.dy);
    if (mirror) canvas.scale(-1, 1);
    // Desain untuk tangan kiri (jempol condong ke kiri-atas).
    final cuff = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-6, 8, 13, 6),
      const Radius.circular(2),
    );
    final fist = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-7, -3, 15, 13),
      const Radius.circular(5),
    );
    // Jempol: dari sisi kiri-atas kepalan, condong keluar, ujung bulat.
    final thumb = Path()
      ..moveTo(-6, 0)
      ..lineTo(-6.5, -8)
      ..quadraticBezierTo(-6.2, -12.5, -2.5, -11.5)
      ..quadraticBezierTo(0.5, -10.5, 0, -6)
      ..lineTo(0.5, -2)
      ..close();
    final hand = Path.combine(
      PathOperation.union,
      Path()..addRRect(fist),
      thumb,
    );
    canvas
      ..drawRRect(cuff, fill)
      ..drawRRect(cuff, ink)
      ..drawPath(hand, fill)
      ..drawPath(hand, ink);
    // Lipatan jari: tiga garis pendek di sisi kanan kepalan.
    final crease = _stroke..strokeWidth = 1.2;
    for (final y in [1.5, 4.5, 7.5]) {
      canvas.drawLine(Offset(3, y), Offset(7.5, y), crease);
    }
    canvas.restore();
  }

  void _phone(Canvas canvas, Offset c) {
    final r = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: 8, height: 15),
      const Radius.circular(2),
    );
    canvas
      ..drawRRect(r, Paint()..color = _lapel)
      ..drawRRect(r, _stroke..strokeWidth = 1.6);
  }

  void _plug(Canvas canvas, Offset c, {required bool facingRight}) {
    final dir = facingRight ? 1.0 : -1.0;
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c, width: 10, height: 8),
      const Radius.circular(2),
    );
    final prong = _stroke..strokeWidth = 1.8;
    canvas
      ..drawRRect(body, Paint()..color = _lapel)
      ..drawRRect(body, _stroke..strokeWidth = 1.6);
    for (final dy in [-2.0, 2.0]) {
      canvas.drawLine(c + Offset(5 * dir, dy), c + Offset(9 * dir, dy), prong);
    }
  }

  void _props(Canvas canvas, double v) {
    final wave = sin(2 * pi * v);
    switch (mood) {
      case MascotMood.confused:
        _text(canvas, '?', const Offset(103, 12), 22, _gold, angle: 0.2 * wave);
      case MascotMood.sleeping:
        for (final (i, s) in [9.0, 12.0, 15.0].indexed) {
          final phase = (v + i / 3) % 1;
          _text(
            canvas,
            'Z',
            Offset(88 + i * 8 + 3 * phase, 26 - i * 7 - 10 * phase),
            s,
            _tieInk.withValues(alpha: 1 - phase),
          );
        }
      case MascotMood.alert:
        _text(
          canvas,
          '!',
          Offset(106 + 1.5 * sin(2 * pi * v * 4), 12),
          22,
          _gold,
        );
      case MascotMood.success:
        for (final (i, (p, r)) in [
          (const Offset(100, 14), 6.0),
          (const Offset(16, 28), 4.0),
          (const Offset(108, 38), 3.5),
        ].indexed) {
          final tw = 0.6 + 0.4 * sin(2 * pi * (v + i / 3)).abs();
          _sparkle(canvas, p, r * tw);
        }
      case MascotMood.loading:
        _stopwatch(canvas, const Offset(100, 108), 2 * pi * v);
      case MascotMood.offline:
        for (final (i, x) in [16.0, 104.0].indexed) {
          final fall = (v + i / 2) % 1;
          _droplet(canvas, Offset(x, 22 + 8 * fall), 1 - fall);
        }
      case MascotMood.notFound:
        _magnifier(canvas, Offset(80 + 3 * wave, 54));
      default:
    }
  }

  void _text(
    Canvas canvas,
    String s,
    Offset c,
    double size,
    Color color, {
    double angle = 0,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: mooverFontFamily,
          fontSize: size,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(angle);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
    tp.dispose();
  }

  void _sparkle(Canvas canvas, Offset c, double r) {
    final p = Path();
    for (var i = 0; i < 8; i++) {
      final a = -pi / 2 + i * pi / 4;
      final rr = i.isEven ? r : r * 0.32;
      final q = c + Offset(cos(a) * rr, sin(a) * rr);
      i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
    }
    canvas.drawPath(p..close(), Paint()..color = _gold);
  }

  void _stopwatch(Canvas canvas, Offset c, double angle) {
    canvas
      ..drawRect(
        Rect.fromCenter(center: c + const Offset(0, -11), width: 4, height: 3),
        Paint()..color = _gold,
      )
      ..drawCircle(c, 9, Paint()..color = _white)
      ..drawCircle(c, 9, _stroke..strokeWidth = 2)
      ..drawLine(
        c,
        c + Offset(sin(angle) * 6, -cos(angle) * 6),
        _stroke..strokeWidth = 1.8,
      );
  }

  void _droplet(Canvas canvas, Offset c, double alpha) {
    final p = Path()
      ..moveTo(c.dx, c.dy - 4)
      ..quadraticBezierTo(c.dx + 4, c.dy + 1, c.dx, c.dy + 3)
      ..quadraticBezierTo(c.dx - 4, c.dy + 1, c.dx, c.dy - 4)
      ..close();
    canvas.drawPath(p, Paint()..color = _drop.withValues(alpha: alpha));
  }

  void _magnifier(Canvas canvas, Offset c) {
    canvas
      ..drawLine(
        c + const Offset(11, 11),
        c + const Offset(22, 26),
        Paint()
          ..color = const Color(0xFF7A5A3A)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      )
      ..drawCircle(c, 15, Paint()..color = const Color(0x3386B8EA))
      ..drawCircle(c, 15, _stroke..strokeWidth = 3);
    _glove(canvas, c + const Offset(22, 27), angle: 0.5);
  }

  @override
  bool shouldRepaint(MascotPainter old) =>
      old.mood != mood || old.background != background || old.t != t;
}
