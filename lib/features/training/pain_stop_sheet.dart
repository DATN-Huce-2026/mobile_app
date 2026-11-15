import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

class PainReport {
  const PainReport({required this.painLevel, this.bodyArea, this.note});
  final int painLevel;
  final String? bodyArea;
  final String? note;
}

const painAreas = ['Thắt lưng', 'Lưng trên', 'Cổ', 'Vai', 'Khuỷu tay', 'Hông', 'Gối', 'Cổ chân', 'Khác'];

/// Hỏi mức độ đau sau khi bấm dừng khẩn cấp. Trả về null nếu tập tiếp.
Future<PainReport?> showPainStopSheet(BuildContext context) {
  return showModalBottomSheet<PainReport>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => const _PainSheet(),
  );
}

class _PainSheet extends StatefulWidget {
  const _PainSheet();

  @override
  State<_PainSheet> createState() => _PainSheetState();
}

class _PainSheetState extends State<_PainSheet> {
  int _level = 6;
  String? _area;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.pan_tool, color: AppColors.danger, size: 40),
            const SizedBox(height: 8),
            Text('Đã tạm dừng bài tập',
                textAlign: TextAlign.center,
                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text(
              'Hệ thống đã ghi lại thời điểm và tư thế lúc bạn dừng để báo cho bác sĩ.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Text('Mức độ đau: $_level/10', style: t.titleSmall),
            Slider(
              value: _level.toDouble(),
              min: 0,
              max: 10,
              divisions: 10,
              label: '$_level',
              activeColor: Color.lerp(AppColors.warning, AppColors.danger, _level / 10),
              onChanged: (v) => setState(() => _level = v.round()),
            ),
            const SizedBox(height: 8),
            Text('Vị trí đau', style: t.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final a in painAreas)
                ChoiceChip(
                  label: Text(a),
                  selected: _area == a,
                  onSelected: (s) => setState(() => _area = s ? a : null),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Mô tả thêm (không bắt buộc)'),
            ),
            if (_level >= 7) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Đau nhiều: hãy nghỉ ngơi, chườm lạnh và liên hệ bác sĩ. '
                  'Gọi 115 nếu đau dữ dội, tê yếu chân tay hoặc khó thở.',
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: () => Navigator.pop(
                context,
                PainReport(
                  painLevel: _level,
                  bodyArea: _area,
                  note: _note.text.trim().isEmpty ? null : _note.text.trim(),
                ),
              ),
              child: const Text('Kết thúc & báo bác sĩ'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hết đau, tập tiếp'),
            ),
          ]),
        ),
      ),
    );
  }
}
