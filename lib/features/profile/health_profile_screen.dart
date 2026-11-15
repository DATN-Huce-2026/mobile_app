import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../data/models/patient.dart';
import '../../shared/widgets.dart';
import '../training/pain_stop_sheet.dart' show painAreas;

/// Khai báo / cập nhật tình trạng sức khỏe và tiền sử chấn thương.
class HealthProfileScreen extends ConsumerWidget {
  const HealthProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hồ sơ sức khỏe')),
      body: AsyncView<HealthProfile>(
        value: ref.watch(healthProfileProvider),
        onRetry: () => ref.invalidate(healthProfileProvider),
        data: (p) => _Form(initial: p),
      ),
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.initial});
  final HealthProfile initial;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  final _key = GlobalKey<FormState>();
  late final _height = TextEditingController(text: widget.initial.heightCm?.toStringAsFixed(0));
  late final _weight = TextEditingController(text: widget.initial.weightKg?.toStringAsFixed(0));
  late final _conditions = TextEditingController(text: widget.initial.conditions);
  late final _injury = TextEditingController(text: widget.initial.injuryHistory);
  late final _surgeries = TextEditingController(text: widget.initial.surgeries);
  late final _meds = TextEditingController(text: widget.initial.medications);
  late final _notes = TextEditingController(text: widget.initial.notes);
  late int _pain = widget.initial.painLevel;
  late final Set<String> _areas = {...widget.initial.painAreas};
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_height, _weight, _conditions, _injury, _surgeries, _meds, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(repositoryProvider).updateHealthProfile(widget.initial.copyWith(
            heightCm: double.tryParse(_height.text),
            weightKg: double.tryParse(_weight.text),
            painLevel: _pain,
            painAreas: _areas.toList(),
            conditions: _conditions.text.trim(),
            injuryHistory: _injury.text.trim(),
            surgeries: _surgeries.text.trim(),
            medications: _meds.text.trim(),
            notes: _notes.text.trim(),
          ));
      ref.invalidate(healthProfileProvider);
      if (mounted) {
        showSnack(context, 'Đã lưu hồ sơ sức khỏe');
        context.pop();
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Lỗi: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _num(String? v, double min, double max) {
    if (v == null || v.isEmpty) return null;
    final n = double.tryParse(v);
    return n == null || n < min || n > max ? 'Giá trị không hợp lệ' : null;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    InputDecoration dec(String label, [String? hint]) =>
        InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: true);

    return Form(
      key: _key,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _height,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: dec('Chiều cao (cm)'),
                validator: (v) => _num(v, 50, 250),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _weight,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: dec('Cân nặng (kg)'),
                validator: (v) => _num(v, 10, 300),
              ),
            ),
          ]),
          const SizedBox(height: 20),
          Text('Mức độ đau hiện tại: $_pain/10', style: t.titleSmall),
          Slider(
            value: _pain.toDouble(),
            max: 10,
            divisions: 10,
            label: '$_pain',
            onChanged: (v) => setState(() => _pain = v.round()),
          ),
          Text('Vùng đau', style: t.titleSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final a in painAreas)
              FilterChip(
                label: Text(a),
                selected: _areas.contains(a),
                onSelected: (s) => setState(() => s ? _areas.add(a) : _areas.remove(a)),
              ),
          ]),
          const SizedBox(height: 20),
          TextFormField(
              controller: _conditions,
              maxLines: 3,
              decoration: dec('Tình trạng hiện tại', 'Triệu chứng, hoàn cảnh xuất hiện đau...')),
          const SizedBox(height: 12),
          TextFormField(
              controller: _injury,
              maxLines: 3,
              decoration: dec('Tiền sử chấn thương', 'Tai nạn, té ngã, chấn thương thể thao...')),
          const SizedBox(height: 12),
          TextFormField(controller: _surgeries, maxLines: 2, decoration: dec('Phẫu thuật đã trải qua')),
          const SizedBox(height: 12),
          TextFormField(controller: _meds, maxLines: 2, decoration: dec('Thuốc đang sử dụng')),
          const SizedBox(height: 12),
          TextFormField(controller: _notes, maxLines: 2, decoration: dec('Ghi chú khác cho bác sĩ')),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Lưu hồ sơ'),
          ),
        ],
      ),
    );
  }
}
