import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/day_log.dart';
import '../logic/dates.dart';
import '../theme.dart';
import '../widgets/common.dart';

class LogDayScreen extends StatefulWidget {
  const LogDayScreen({super.key, required this.date});

  final DateTime date;

  @override
  State<LogDayScreen> createState() => _LogDayScreenState();
}

class _LogDayScreenState extends State<LogDayScreen> {
  late DayLog _log;
  late bool _isPeriod;
  late final TextEditingController _temp;
  late final TextEditingController _weight;
  late final TextEditingController _note;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    final store = StoreScope.read(context);
    _log = store.logFor(widget.date);
    _isPeriod = store.periodDays.contains(dateOnly(widget.date));
    _temp = TextEditingController(text: _log.temperature?.toStringAsFixed(2) ?? '');
    _weight = TextEditingController(text: _log.weight?.toString() ?? '');
    _note = TextEditingController(text: _log.note);
    _loaded = true;
  }

  @override
  void dispose() {
    _temp.dispose();
    _weight.dispose();
    _note.dispose();
    super.dispose();
  }

  double? _parse(String s) {
    final v = double.tryParse(s.trim().replaceAll(',', '.'));
    return v;
  }

  void _save() {
    final store = StoreScope.read(context);
    final temp = _parse(_temp.text);
    final weight = _parse(_weight.text);
    _log
      ..temperature = (temp != null && temp > 30 && temp < 45) ? temp : null
      ..weight = (weight != null && weight > 0 && weight < 500) ? weight : null
      ..note = _note.text;
    final day = dateOnly(widget.date);
    final wasPeriod = store.periodDays.contains(day);
    if (wasPeriod != _isPeriod) store.setPeriodDay(day, _isPeriod);
    store.saveLog(day, _log);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isToday = sameDay(widget.date, todayDate());
    return Scaffold(
      appBar: AppBar(
        title: Text(isToday ? 'Today' : fmtShort(widget.date)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
              onPressed: _save,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Text(fmtLong(widget.date), style: const TextStyle(color: BloomColors.muted)),
            ),
            BloomCard(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: SwitchListTile(
                value: _isPeriod,
                title: const Text('Period day', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Mark this day as part of your period'),
                secondary: const Text('🩸', style: TextStyle(fontSize: 24)),
                onChanged: (v) => setState(() => _isPeriod = v),
              ),
            ),
            const SizedBox(height: 14),
            _categoryCard(LogCatalog.flow),
            const SizedBox(height: 14),
            _categoryCard(LogCatalog.lh),
            for (final c in LogCatalog.multi) ...[
              const SizedBox(height: 14),
              _categoryCard(c),
            ],
            const SizedBox(height: 14),
            BloomCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionTitle('Body'),
                  const Text(
                    'Take your temperature right after waking, before getting up. '
                    'Bloom uses it to detect ovulation.',
                    style: TextStyle(fontSize: 12, color: BloomColors.muted, height: 1.35),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _numberField(
                          controller: _temp,
                          label: 'Basal temp.',
                          suffix: '°C',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _numberField(
                          controller: _weight,
                          label: 'Weight',
                          suffix: 'kg',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Text('🥤', style: TextStyle(fontSize: 22)),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text('Water', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      NumberStepper(
                        value: _log.water,
                        min: 0,
                        max: 20,
                        suffix: 'glasses',
                        onChanged: (v) => setState(() => _log.water = v),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            BloomCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionTitle('Notes'),
                  TextField(
                    controller: _note,
                    minLines: 3,
                    maxLines: 8,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Anything else you want to remember about today…',
                      filled: true,
                      fillColor: BloomColors.blush,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }

  Widget _numberField({
    required TextEditingController controller,
    required String label,
    required String suffix,
  }) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        filled: true,
        fillColor: BloomColors.blush,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _categoryCard(LogCategory category) {
    final selected = _log.selectionFor(category.id);
    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(category.title),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [
              for (final o in category.options)
                _OptionChip(
                  option: o,
                  color: category.color,
                  selected: selected.contains(o.id),
                  onTap: () => setState(() => _log.toggle(category, o.id)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.option,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final LogOption option;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? color : color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(40),
        child: InkWell(
          borderRadius: BorderRadius.circular(40),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(option.emoji, style: const TextStyle(fontSize: 15)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : BloomColors.plum,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
