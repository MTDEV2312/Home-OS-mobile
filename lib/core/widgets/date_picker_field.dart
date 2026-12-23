import 'package:material_ui/material_ui.dart';

/// Formats a [DateTime] as an ISO `YYYY-MM-DD` date string.
String formatIsoDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Parses a `YYYY-MM-DD` string (optionally with an ISO `T...` suffix) into a
/// date-only [DateTime], or returns `null` when missing or invalid.
DateTime? tryParseIsoDate(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final datePart = trimmed.contains('T') ? trimmed.split('T').first : trimmed;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(datePart);
  if (match == null) return null;

  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final candidate = DateTime(year, month, day);
  if (candidate.year != year ||
      candidate.month != month ||
      candidate.day != day) {
    return null;
  }
  return candidate;
}

/// Read-only form field that opens a Spanish calendar picker to select an ISO
/// `YYYY-MM-DD` date without allowing manual text input.
class DatePickerField extends StatefulWidget {
  const DatePickerField({
    super.key,
    required this.labelText,
    required this.value,
    required this.onChanged,
    this.now,
    this.firstDate,
    this.lastDate,
    this.hintText,
    this.enabled = true,
    this.allowClear = false,
    this.clearButtonKey,
    this.validator,
  });

  final String labelText;
  final String? value;
  final ValueChanged<String?> onChanged;
  final DateTime? now;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String? hintText;
  final bool enabled;
  final bool allowClear;
  final Key? clearButtonKey;
  final FormFieldValidator<String>? validator;

  @override
  State<DatePickerField> createState() => _DatePickerFieldState();
}

class _DatePickerFieldState extends State<DatePickerField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value ?? '');
  }

  @override
  void didUpdateWidget(covariant DatePickerField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextText = widget.value ?? '';
    if (_controller.text != nextText) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          final current = widget.value ?? '';
          if (_controller.text != current) {
            _controller.text = current;
          }
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openCalendar() async {
    final nowSource = widget.now ?? DateTime.now();
    final today = DateTime(nowSource.year, nowSource.month, nowSource.day);
    final firstDate = widget.firstDate ?? DateTime(1900, 1, 1);
    final lastDate = widget.lastDate ?? DateTime(2100, 12, 31);
    var initialDate = tryParseIsoDate(widget.value) ?? today;
    if (initialDate.isBefore(firstDate)) {
      initialDate = firstDate;
    } else if (initialDate.isAfter(lastDate)) {
      initialDate = lastDate;
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      currentDate: today,
      locale: const Locale('es'),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (picked != null && mounted) {
      final formatted = formatIsoDate(picked);
      _controller.text = formatted;
      widget.onChanged(formatted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canClear =
        widget.allowClear &&
        widget.enabled &&
        (widget.value?.trim().isNotEmpty ?? false);

    return TextFormField(
      controller: _controller,
      readOnly: true,
      showCursor: false,
      enabled: widget.enabled,
      onTap: widget.enabled ? _openCalendar : null,
      validator: widget.validator,
      decoration: InputDecoration(
        labelText: widget.labelText,
        hintText: widget.hintText ?? 'Seleccionar fecha',
        prefixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
        suffixIcon: canClear
            ? IconButton(
                key: widget.clearButtonKey,
                tooltip: 'Limpiar fecha',
                icon: const Icon(Icons.clear, size: 18),
                onPressed: () {
                  _controller.clear();
                  widget.onChanged(null);
                },
              )
            : null,
      ),
    );
  }
}
