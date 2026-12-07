import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

/// Biểu cảm của linh vật theo tình trạng tập luyện.
enum MascotMood {
  waiting, // chưa tập hôm nay
  cheering, // đang tập dở
  happy, // đã xong kế hoạch
  sad, // bỏ tập vài ngày
}

/// Linh vật "Bin": vẽ bằng code, đổi mắt, miệng, tay và chuyển động theo [mood].
class Mascot extends StatefulWidget {
  const Mascot({super.key, required this.mood, this.size = 120, this.animate = true});
  final MascotMood mood;
  final double size;
  final bool animate;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with SingleTickerProviderStateMixin {
  // Một vòng 2,4 giây: vẫy/nhún 2 lần, chớp mắt 1 lần
  late final _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Mascot old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Tắt chuyển động khi máy bật "giảm chuyển động".
  void _sync() {
    final on = widget.animate && !MediaQuery.disableAnimationsOf(context);
    if (on && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!on && _ctrl.isAnimating) {
      _ctrl.reset();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: RepaintBoundary(child: CustomPaint(painter: _MascotPainter(widget.mood, _ctrl))),
  );
}

class _MascotPainter extends CustomPainter {
  _MascotPainter(this.mood, this.anim) : super(repaint: anim);
  final MascotMood mood;
  final Animation<double> anim;

  static const _body = AppColors.primaryLight;
  static const _bodyDark = AppColors.primary;
  static const _belly = Color(0xFFCCFBF1);
  static const _band = Color(0xFFF97316);
  static const _ink = Color(0xFF134E4A);
  static const _cheek = Color(0xFFFDA4AF);

  @override
  void paint(Canvas canvas, Size size) {
    // Vẽ trên khung 100x100 rồi co giãn theo kích thước thật
    canvas.scale(size.width / 100, size.height / 100);
    final fill = Paint()..isAntiAlias = true;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = _ink;

    final t = anim.value;
    final beat = math.sin(t * 4 * math.pi); // 2 nhịp mỗi vòng
    final hop = switch (mood) {
      MascotMood.happy => 7 * beat.abs(),
      MascotMood.cheering => 3 * beat.abs(),
      _ => 0.0,
    };
    // Thở: thân phồng xẹp nhẹ, buồn thì chậm và sâu hơn
    final breath = mood == MascotMood.sad
        ? 0.025 * math.sin(t * 2 * math.pi)
        : 0.015 * math.sin(t * 4 * math.pi);
    final blink = mood != MascotMood.happy && t > 0.9 && t < 0.95;

    // Bóng dưới chân nhỏ lại khi nhảy lên
    fill.color = Colors.black.withValues(alpha: 0.12);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 95), width: 52 - hop * 2, height: 7),
      fill,
    );

    canvas.save();
    canvas.translate(0, -hop);
    // Co giãn quanh chân để chân không trượt khỏi mặt đất
    canvas.translate(50, 94);
    canvas.scale(1 - breath / 2, 1 + breath);
    canvas.translate(-50, -94);

    // Chân
    fill.color = _bodyDark;
    for (final x in [38.0, 62.0]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, 90), width: 16, height: 9), fill);
    }

    // Tay vẽ sau thân để gốc tay khuất sau người
    final (left, right) = switch (mood) {
      MascotMood.waiting => (160.0, 295.0 + 22 * beat), // tay phải vẫy
      MascotMood.cheering => (165.0, 250.0 + 15 * beat), // một tay giơ lên cổ vũ
      MascotMood.happy => (235.0 - 12 * beat, 305.0 + 12 * beat), // hai tay giơ cao
      MascotMood.sad => (110.0, 70.0), // buông thõng
    };
    _arm(canvas, const Offset(24, 62), left);
    _arm(canvas, const Offset(76, 62), right);

    // Thân tròn
    final body = Rect.fromCenter(center: const Offset(50, 58), width: 64, height: 66);
    fill.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [_body, _bodyDark],
    ).createShader(body);
    canvas.drawOval(body, fill);
    fill.shader = null;

    // Bụng
    fill.color = _belly;
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 77), width: 32, height: 20), fill);

    // Băng đô thể thao
    canvas.save();
    canvas.clipPath(Path()..addOval(body));
    fill.color = _band;
    canvas.drawRect(const Rect.fromLTWH(10, 33, 80, 8), fill);
    canvas.restore();
    final tie = Paint()
      ..color = _band
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(80, 37), const Offset(90, 31), tie);
    canvas.drawLine(const Offset(80, 37), const Offset(91, 40), tie);

    _face(canvas, fill, stroke, blink: blink);
    canvas.restore();
  }

  void _arm(Canvas canvas, Offset root, double deg) {
    final a = deg * math.pi / 180;
    final tip = root + Offset(math.cos(a), math.sin(a)) * 20;
    final p = Paint()
      ..color = _bodyDark
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(root, tip, p);
  }

  void _face(Canvas canvas, Paint fill, Paint stroke, {required bool blink}) {
    const le = Offset(39, 52), re = Offset(61, 52);

    // Mắt
    if (blink) {
      for (final c in [le, re]) {
        canvas.drawLine(c - const Offset(4, 0), c + const Offset(4, 0), stroke);
      }
      if (mood == MascotMood.sad) {
        canvas.drawLine(const Offset(34, 48), const Offset(43, 45), stroke);
        canvas.drawLine(const Offset(66, 48), const Offset(57, 45), stroke);
      }
    } else {
      switch (mood) {
        case MascotMood.happy:
          // Mắt cười hình vòm
          for (final c in [le, re]) {
            canvas.drawArc(
              Rect.fromCenter(center: c, width: 10, height: 9),
              math.pi,
              math.pi,
              false,
              stroke,
            );
          }
        case MascotMood.sad:
          for (final c in [le, re]) {
            fill.color = _ink;
            canvas.drawCircle(c + const Offset(0, 2), 3.6, fill);
          }
          // Lông mày xệ
          canvas.drawLine(const Offset(34, 48), const Offset(43, 45), stroke);
          canvas.drawLine(const Offset(66, 48), const Offset(57, 45), stroke);
        case MascotMood.waiting || MascotMood.cheering:
          for (final c in [le, re]) {
            fill.color = _ink;
            canvas.drawCircle(c, mood == MascotMood.cheering ? 5 : 4.4, fill);
            fill.color = Colors.white;
            canvas.drawCircle(c + const Offset(1.5, -1.6), 1.5, fill);
          }
      }
    }

    // Má hồng
    if (mood != MascotMood.sad) {
      fill.color = _cheek.withValues(alpha: 0.8);
      canvas.drawOval(Rect.fromCenter(center: const Offset(31, 61), width: 8, height: 5), fill);
      canvas.drawOval(Rect.fromCenter(center: const Offset(69, 61), width: 8, height: 5), fill);
    }

    // Miệng
    switch (mood) {
      case MascotMood.happy:
        final m = Path()
          ..moveTo(42, 59)
          ..quadraticBezierTo(50, 70, 58, 59)
          ..close();
        fill.color = _ink;
        canvas.drawPath(m, fill);
      case MascotMood.cheering:
        fill.color = _ink;
        canvas.drawOval(Rect.fromCenter(center: const Offset(50, 62), width: 9, height: 8), fill);
      case MascotMood.waiting:
        canvas.drawArc(
          Rect.fromCenter(center: const Offset(50, 58), width: 10, height: 8),
          0.2,
          math.pi - 0.4,
          false,
          stroke,
        );
      case MascotMood.sad:
        canvas.drawArc(
          Rect.fromCenter(center: const Offset(50, 65), width: 10, height: 7),
          math.pi + 0.3,
          math.pi - 0.6,
          false,
          stroke,
        );
    }
  }

  @override
  bool shouldRepaint(_MascotPainter old) => old.mood != mood || old.anim != anim;
}

/// Bin kèm bong bóng lời nói, dùng ở trang chủ và màn kết quả.
class MascotSays extends StatelessWidget {
  const MascotSays({super.key, required this.mood, required this.text, this.onTap, this.size = 88});
  final MascotMood mood;
  final String text;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Mascot(mood: mood, size: size),
        const SizedBox(width: 6),
        Expanded(
          child: Material(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            // Góc dưới trái nhỏ để bong bóng "chỉ" về phía Bin
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
