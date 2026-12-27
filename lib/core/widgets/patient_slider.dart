import 'package:flutter/material.dart';

import '../locale/digits.dart';
import '../theme/patient_colors.dart';
import 'patient_feedback.dart';

/// A stepped control that keeps its visual and tactile feedback in sync.
class PatientSlider extends StatefulWidget {
  const PatientSlider({
    super.key,
    required this.min,
    required this.max,
    required this.value,
    required this.onChanged,
    this.divisions,
    this.isAnswered = true,
    this.showError = false,
    this.valueLabel,
  });

  final int min;
  final int max;
  final int value;
  final int? divisions;
  final bool isAnswered;
  final bool showError;
  final ValueChanged<int> onChanged;
  final String Function(int)? valueLabel;

  @override
  State<PatientSlider> createState() => _PatientSliderState();
}

class _PatientSliderState extends State<PatientSlider> {
  int? _lastDragValue;
  final Stopwatch _feedbackClock = Stopwatch();

  void _select(double value) {
    final next = value.round();
    if (_lastDragValue == next) return;
    final previous =
        _lastDragValue ?? (widget.isAnswered ? widget.value : null);
    _lastDragValue = next;
    if (previous != next &&
        (!_feedbackClock.isRunning ||
            _feedbackClock.elapsedMilliseconds >= 50)) {
      _feedbackClock
        ..reset()
        ..start();
      PatientFeedback.selection();
    }
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final accent = widget.showError
        ? Theme.of(context).colorScheme.error
        : palette.accent;
    final current = (widget.isAnswered ? widget.value : widget.min)
        .clamp(widget.min, widget.max)
        .toDouble();
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 14,
        trackShape: const RoundedRectSliderTrackShape(),
        activeTickMarkColor: palette.onAccent.withValues(alpha: 0.65),
        inactiveTickMarkColor: palette.teal.withValues(alpha: 0.55),
        activeTrackColor: accent,
        inactiveTrackColor: palette.tint,
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: 0.12),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 14,
          elevation: 2,
          pressedElevation: 5,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
        showValueIndicator: ShowValueIndicator.never,
      ),
      child: Slider(
        min: widget.min.toDouble(),
        max: widget.max.toDouble(),
        divisions: (widget.divisions ?? (widget.max - widget.min)).clamp(
          1,
          1000000,
        ),
        value: current,
        semanticFormatterCallback: (value) {
          final step = value.round();
          return localDigits(context, widget.valueLabel?.call(step) ?? '$step');
        },
        // A stationary tap must still be able to answer an untouched question.
        onChangeStart: (value) {
          _lastDragValue = widget.isAnswered ? widget.value : null;
          if (!widget.isAnswered) _select(value);
        },
        onChanged: _select,
        onChangeEnd: (_) => _lastDragValue = null,
      ),
    );
  }
}
