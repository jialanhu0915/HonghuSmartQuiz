import 'package:flutter/material.dart';

/// 用户在底部 sheet 选定的练习配置。
/// [singleCount] / [multipleCount] 为该题型本次要练多少题；填 0 表示不练该题型。
/// [random] 为 true 时随机抽题；false 时按题库 position 升序取前 N 道。
class PracticeConfig {
  final int singleCount;
  final int multipleCount;
  final bool random;

  const PracticeConfig({
    required this.singleCount,
    required this.multipleCount,
    required this.random,
  });

  bool get includesSingle => singleCount > 0;
  bool get includesMultiple => multipleCount > 0;
  bool get isEmpty => !includesSingle && !includesMultiple;
  int get totalCount => singleCount + multipleCount;

  /// 缺省键视为 0；负数/非法值也视为 0；上限钳到题库数的工作由调用方负责。
  factory PracticeConfig.fromQuery(Map<String, String> q) {
    int parse(String? raw) {
      final n = int.tryParse(raw ?? '');
      return (n == null || n < 0) ? 0 : n;
    }

    return PracticeConfig(
      singleCount: parse(q['single']),
      multipleCount: parse(q['multiple']),
      random: q['random'] == '1',
    );
  }

  Map<String, String> toQuery() => {
        'single': singleCount.toString(),
        'multiple': multipleCount.toString(),
        if (random) 'random': '1',
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PracticeConfig &&
          other.singleCount == singleCount &&
          other.multipleCount == multipleCount &&
          other.random == random;

  @override
  int get hashCode => Object.hash(singleCount, multipleCount, random);
}

Future<PracticeConfig?> showPracticeSetupSheet(
  BuildContext context, {
  required int singlesInBank,
  required int multiplesInBank,
}) {
  return showModalBottomSheet<PracticeConfig>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _PracticeSetupSheet(
      singlesInBank: singlesInBank,
      multiplesInBank: multiplesInBank,
    ),
  );
}

class _PracticeSetupSheet extends StatefulWidget {
  final int singlesInBank;
  final int multiplesInBank;
  const _PracticeSetupSheet({
    required this.singlesInBank,
    required this.multiplesInBank,
  });

  @override
  State<_PracticeSetupSheet> createState() => _PracticeSetupSheetState();
}

class _PracticeSetupSheetState extends State<_PracticeSetupSheet> {
  late final TextEditingController _singleCtrl;
  late final TextEditingController _multipleCtrl;
  bool _random = false;

  @override
  void initState() {
    super.initState();
    _singleCtrl = TextEditingController(text: widget.singlesInBank.toString());
    _multipleCtrl =
        TextEditingController(text: widget.multiplesInBank.toString());
  }

  @override
  void dispose() {
    _singleCtrl.dispose();
    _multipleCtrl.dispose();
    super.dispose();
  }

  int _parse(String text, int pool) {
    final n = int.tryParse(text.trim());
    if (n == null || n < 0) return 0;
    return n > pool ? pool : n;
  }

  int _single() => _parse(_singleCtrl.text, widget.singlesInBank);
  int _multiple() => _parse(_multipleCtrl.text, widget.multiplesInBank);

  @override
  Widget build(BuildContext context) {
    final single = _single();
    final multiple = _multiple();
    final canStart = single > 0 || multiple > 0;
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('自选练习', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            '题库共 ${widget.singlesInBank} 道单选，${widget.multiplesInBank} 道多选',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          _NumberRow(
            label: '单选',
            controller: _singleCtrl,
            pool: widget.singlesInBank,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 12),
          _NumberRow(
            label: '多选',
            controller: _multipleCtrl,
            pool: widget.multiplesInBank,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                label: Text('顺序'),
                icon: Icon(Icons.format_list_numbered),
              ),
              ButtonSegment(
                value: true,
                label: Text('随机'),
                icon: Icon(Icons.shuffle),
              ),
            ],
            selected: {_random},
            onSelectionChanged: (s) => setState(() => _random = s.first),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: canStart ? _submit : null,
            child: Text(canStart ? '开始练习 ($single + $multiple)' : '至少练一题'),
          ),
        ],
      ),
    );
  }

  void _submit() {
    Navigator.of(context).pop(PracticeConfig(
      singleCount: _single(),
      multipleCount: _multiple(),
      random: _random,
    ));
  }
}

class _NumberRow extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final int pool;
  final VoidCallback onChanged;
  const _NumberRow({
    required this.label,
    required this.controller,
    required this.pool,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 40, child: Text(label)),
        Expanded(
          child: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              isDense: true,
              helperText: '0 = 不练；上限 $pool 道',
            ),
            onChanged: (_) => onChanged(),
          ),
        ),
      ],
    );
  }
}