import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/locale/digits.dart';
import '../../../l10n/app_localizations.dart';
import '../diary_draft_store.dart';

class BladderDiaryScreen extends StatefulWidget {
  const BladderDiaryScreen({super.key});
  @override
  State<BladderDiaryScreen> createState() => _BladderDiaryScreenState();
}

class BladderDiaryEntry {
  String fluidAmount = '';
  String fluidType = '';
  String urineOutput = ''; // ml or 'LEAK' or empty
  bool cantMeasure = false;
  int? bladderSensation; // 0–4 or null
  bool pad = false;
}

class _BladderDiaryScreenState extends State<BladderDiaryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // 3 days × 24 time slots
  static const List<String> _timeSlotKeys = [
    'time6am',
    'time7am',
    'time8am',
    'time9am',
    'time10am',
    'time11am',
    'timeMidday',
    'time1pm',
    'time2pm',
    'time3pm',
    'time4pm',
    'time5pm',
    'time6pm',
    'time7pm',
    'time8pm',
    'time9pm',
    'time10pm',
    'time11pm',
    'timeMidnight',
    'time1am',
    'time2am',
    'time3am',
    'time4am',
    'time5am',
  ];

  // data[day][slotIndex]
  late List<List<BladderDiaryEntry>> _data;

  // bed/wake markers per day: map of slotIndex -> 'BED' or 'WOKE'
  late List<Map<int, String>> _markers;

  /// Bumped once the previous diary has loaded. The text fields are keyed on
  /// it so they rebuild with the loaded values: TextFormField.initialValue is
  /// read only when the field's state is first created, and the load finishes
  /// after the first build, so the summary line showed the loaded data while
  /// the inputs underneath stayed blank.
  int _loadRevision = 0;

  /// The row this diary was saved as, once it has been submitted.
  ///
  /// Kept so a second submit edits that diary rather than inserting a near
  /// copy of it. Without it the patient had two ways to duplicate three days
  /// of readings: submit twice, or come back to a form still holding them.
  String? _diaryId;

  /// Set while a submit is in flight. The button is disabled and a second
  /// submit — a double tap, or the snackbar's Retry — returns at once.
  /// Without it each one inserted another copy of the same three days.
  bool _isSubmitting = false;

  /// True until the stored diary — the device draft, or failing that the
  /// server copy — has loaded or failed to.
  ///
  /// The form is not shown, and cannot be submitted, meanwhile. The server
  /// copy can take a while to arrive, and a patient who typed first used to
  /// lose it: either it replaced what they had typed, or (once that was
  /// stopped) it was dropped along with its row id, and submit inserted a
  /// second, partial diary beside it.
  bool _restoring = true;

  /// How long the server copy may take before the form opens without it. A
  /// stalled request otherwise left the patient looking at a spinner.
  static const _serverLoadTimeout = Duration(seconds: 15);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _data = List.generate(
      3,
      (_) => List.generate(_timeSlotKeys.length, (_) => BladderDiaryEntry()),
    );
    _markers = List.generate(3, (_) => {});
    _restoreDraft();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// Applies [fn] and writes the diary to device storage.
  ///
  /// Three days of entries lived only in memory, so backgrounding the app or
  /// leaving the screen discarded the lot. shared_preferences was already a
  /// dependency and had no imports anywhere in lib/.
  void _edit(VoidCallback fn) {
    setState(fn);
    unawaited(DiaryDraftStore.save(_draftJson()));
  }

  Map<String, dynamic> _draftJson() => {
    'diaryId': _diaryId,
    'data': [
      for (var day = 0; day < 3; day++)
        [
          for (var slot = 0; slot < _timeSlotKeys.length; slot++)
            {
              'fluidAmount': _data[day][slot].fluidAmount,
              'fluidType': _data[day][slot].fluidType,
              'urineOutput': _data[day][slot].urineOutput,
              'cantMeasure': _data[day][slot].cantMeasure,
              'bladderSensation': _data[day][slot].bladderSensation,
              'pad': _data[day][slot].pad,
            },
        ],
    ],
    'markers': [
      for (var day = 0; day < 3; day++)
        _markers[day].map((slot, marker) => MapEntry('$slot', marker)),
    ],
  };

  /// Restores the diary the patient is part-way through, from the device if
  /// there is a draft and from Supabase otherwise.
  ///
  /// The draft is cleared on sign-out, because the next patient to use the
  /// device must not find the previous one's diary. That makes the server the
  /// only copy after a sign-out, so it has to be read back — otherwise
  /// signing in again presented an empty diary and three days of readings
  /// looked lost.
  ///
  /// Reading it back used to create its own problem: submit always inserted,
  /// so a form refilled from an earlier diary stored those three days a
  /// second time. It carries the row's id now, and submit updates that row.
  Future<void> _restoreDraft() async {
    try {
      await _restore();
    } catch (e) {
      debugPrint('bladder diary restore failed: $e');
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _restore() async {
    final draft = await DiaryDraftStore.load();

    if (draft == null) {
      await _loadSubmittedDiary();
      return;
    }

    if (!mounted) return;
    setState(() {
      _diaryId = draft['diaryId'] as String?;
      final days = draft['data'] as List<dynamic>? ?? const [];
      for (var day = 0; day < days.length && day < 3; day++) {
        final slots = days[day] as List<dynamic>? ?? const [];
        for (
          var slot = 0;
          slot < slots.length && slot < _timeSlotKeys.length;
          slot++
        ) {
          final v = slots[slot] as Map<String, dynamic>? ?? const {};
          _data[day][slot]
            ..fluidAmount = v['fluidAmount'] as String? ?? ''
            ..fluidType = v['fluidType'] as String? ?? ''
            ..urineOutput = v['urineOutput'] as String? ?? ''
            ..cantMeasure = v['cantMeasure'] as bool? ?? false
            ..bladderSensation = v['bladderSensation'] as int?
            ..pad = v['pad'] as bool? ?? false;
        }
      }
      final markers = draft['markers'] as List<dynamic>? ?? const [];
      for (var day = 0; day < markers.length && day < 3; day++) {
        final m = markers[day] as Map<String, dynamic>? ?? const {};
        m.forEach((slot, marker) {
          final index = int.tryParse(slot);
          if (index != null && marker is String) _markers[day][index] = marker;
        });
      }
      _loadRevision++;
    });
  }

  /// Loads the patient's most recent diary, and the id of the row holding it.
  Future<void> _loadSubmittedDiary() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;

      final row = await Supabase.instance.client
          .from('bladder_diaries')
          .select('id, diary')
          .eq('user_id', userId)
          .order('submitted_at', ascending: false)
          .limit(1)
          .maybeSingle()
          .timeout(_serverLoadTimeout);

      // Nothing can have been typed meanwhile: the form opens once this is
      // done. See [_restoring].
      final diary = row?['diary'] as Map<String, dynamic>?;
      if (diary == null || !mounted) return;

      setState(() {
        _diaryId = row!['id'] as String?;
        for (var day = 0; day < 3; day++) {
          final dayMap = diary['day${day + 1}'] as Map<String, dynamic>?;
          if (dayMap == null) continue;
          for (var slot = 0; slot < _timeSlotKeys.length; slot++) {
            final slotData =
                dayMap[_timeSlotKeys[slot]] as Map<String, dynamic>?;
            if (slotData == null) continue;
            _data[day][slot]
              ..fluidAmount = slotData['fluidAmount'] as String? ?? ''
              ..fluidType = slotData['fluidType'] as String? ?? ''
              ..urineOutput = slotData['urineOutput'] as String? ?? ''
              ..cantMeasure = slotData['cantMeasure'] as bool? ?? false
              ..bladderSensation = slotData['bladderSensation'] as int?
              ..pad = slotData['pad'] as bool? ?? false;
            final marker = slotData['marker'] as String?;
            if (marker != null) _markers[day][slot] = marker;
          }
        }
        _loadRevision++;
      });

      // Hold it locally too, so the next visit does not need the network.
      await DiaryDraftStore.save(_draftJson());
    } catch (e) {
      debugPrint('bladder diary restore failed: $e');
    }
  }

  Map<int, String> _getSensationLabels(AppLocalizations l10n) {
    return {
      0: l10n.sensation0,
      1: l10n.sensation1,
      2: l10n.sensation2,
      3: l10n.sensation3,
      4: l10n.sensation4,
    };
  }

  String _getLocalizedTimeSlot(int slot, AppLocalizations l10n) {
    switch (_timeSlotKeys[slot]) {
      case 'time6am':
        return l10n.time6am;
      case 'time7am':
        return l10n.time7am;
      case 'time8am':
        return l10n.time8am;
      case 'time9am':
        return l10n.time9am;
      case 'time10am':
        return l10n.time10am;
      case 'time11am':
        return l10n.time11am;
      case 'timeMidday':
        return l10n.timeMidday;
      case 'time1pm':
        return l10n.time1pm;
      case 'time2pm':
        return l10n.time2pm;
      case 'time3pm':
        return l10n.time3pm;
      case 'time4pm':
        return l10n.time4pm;
      case 'time5pm':
        return l10n.time5pm;
      case 'time6pm':
        return l10n.time6pm;
      case 'time7pm':
        return l10n.time7pm;
      case 'time8pm':
        return l10n.time8pm;
      case 'time9pm':
        return l10n.time9pm;
      case 'time10pm':
        return l10n.time10pm;
      case 'time11pm':
        return l10n.time11pm;
      case 'timeMidnight':
        return l10n.timeMidnight;
      case 'time1am':
        return l10n.time1am;
      case 'time2am':
        return l10n.time2am;
      case 'time3am':
        return l10n.time3am;
      case 'time4am':
        return l10n.time4am;
      case 'time5am':
        return l10n.time5am;
      default:
        return '';
    }
  }

  void _showSensationPicker(int day, int slot) {
    final l10n = AppLocalizations.of(context)!;
    final sensationLabels = _getSensationLabels(l10n);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.bladderSensation,
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${l10n.selectCodeFor} ${_getLocalizedTimeSlot(slot, l10n)}',
              style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            ...List.generate(5, (i) {
              final isSelected = _data[day][slot].bladderSensation == i;
              return GestureDetector(
                onTap: () {
                  _edit(() => _data[day][slot].bladderSensation = i);
                  Navigator.pop(context);
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF00897B).withValues(alpha: 0.12)
                        : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFF00897B)
                          : Colors.grey.shade200,
                    ),
                  ),
                  child: Text(
                    sensationLabels[i]!,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.normal,
                      color: isSelected
                          ? const Color(0xFF00897B)
                          : Colors.black87,
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  void _toggleMarker(int day, int slot, String marker) {
    _edit(() {
      if (_markers[day][slot] == marker) {
        _markers[day].remove(slot);
      } else {
        _markers[day][slot] = marker;
      }
    });
  }

  Widget _buildDayTab(int day) {
    final l10n = AppLocalizations.of(context)!;
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _timeSlotKeys.length,
      itemBuilder: (context, slot) {
        final entry = _data[day][slot];
        final marker = _markers[day][slot];
        final hasData =
            entry.fluidAmount.isNotEmpty ||
            entry.fluidType.isNotEmpty ||
            entry.urineOutput.isNotEmpty ||
            entry.cantMeasure ||
            entry.bladderSensation != null ||
            entry.pad ||
            marker != null;

        return Card(
          // Without this the list identifies rows by position, so scrolling
          // could carry one time slot's expanded state — and, with the field
          // keys above, its typed text — onto a different hour.
          key: ValueKey('diary-$day-$slot'),
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: hasData ? 2 : 1,
          color: hasData ? Colors.white : Colors.grey.shade50,
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            leading: Container(
              width: 52,
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: hasData
                    ? const Color(0xFF00897B).withValues(alpha: 0.1)
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(
                  _getLocalizedTimeSlot(slot, l10n),
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: hasData ? const Color(0xFF00897B) : Colors.grey,
                  ),
                ),
              ),
            ),
            title: _buildSlotSummary(entry, marker),
            children: [
              // BED / WOKE markers
              Row(
                children: [
                  _markerChip('BED', day, slot, marker),
                  const SizedBox(width: 8),
                  _markerChip('WOKE', day, slot, marker),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 10),

              // Fluids
              Text(
                l10n.drinks,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _miniField(
                      fieldKey: 'amountMlCups-$day-$slot',
                      label: l10n.amountMlCups,
                      value: entry.fluidAmount,
                      // Stored with ASCII digits, whichever the patient
                      // typed.
                      onChanged: (v) =>
                          _edit(() => entry.fluidAmount = toAsciiDigits(v)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _miniField(
                      fieldKey: 'fluidType-$day-$slot',
                      label: l10n.fluidType,
                      value: entry.fluidType,
                      onChanged: (v) => _edit(() => entry.fluidType = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Urine output
              Text(
                l10n.urineOutput,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _miniField(
                      // Keyed on the tick as well: ticking clears the volume
                      // in the entry, and the field reads its value only when
                      // it is created, so it kept showing the old number —
                      // and showed it again, unstored, once unticked.
                      fieldKey: 'mlOrLeak-$day-$slot-${entry.cantMeasure}',
                      label: l10n.mlOrLeak,
                      value: entry.urineOutput,
                      enabled: !entry.cantMeasure,
                      onChanged: (v) =>
                          _edit(() => entry.urineOutput = toAsciiDigits(v)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Can't measure tick
                  GestureDetector(
                    onTap: () => _edit(() {
                      entry.cantMeasure = !entry.cantMeasure;
                      if (entry.cantMeasure) {
                        entry.urineOutput = '';
                      }
                    }),
                    child: Row(
                      children: [
                        _checkbox(entry.cantMeasure),
                        const SizedBox(width: 4),
                        Text(
                          l10n.cantMeasure,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Bladder sensation + Pad
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.bladderSensation,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: () => _showSensationPicker(day, slot),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: entry.bladderSensation != null
                                    ? const Color(0xFF00897B)
                                    : Colors.grey.shade300,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              color: entry.bladderSensation != null
                                  ? const Color(
                                      0xFF00897B,
                                    ).withValues(alpha: 0.05)
                                  : Colors.white,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    entry.bladderSensation != null
                                        ? localDigits(
                                            context,
                                            '${l10n.code} ${entry.bladderSensation}',
                                          )
                                        : l10n.tapToSelect,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: entry.bladderSensation != null
                                          ? const Color(0xFF00897B)
                                          : Colors.grey,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.arrow_drop_down,
                                  color: Colors.grey,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Column(
                    children: [
                      Text(
                        l10n.pad,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _edit(() => entry.pad = !entry.pad),
                        child: _checkbox(entry.pad, size: 28),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSlotSummary(BladderDiaryEntry entry, String? marker) {
    final l10n = AppLocalizations.of(context)!;
    final parts = <String>[];
    // The stored marker is a code ('BED' / 'WOKE'); show its label.
    if (marker != null) parts.add(marker == 'BED' ? l10n.bed : l10n.woke);
    if (entry.fluidAmount.isNotEmpty || entry.fluidType.isNotEmpty) {
      // The volume in the locale's digits; the drink's name as typed.
      parts.add(
        '💧 ${localDigits(context, entry.fluidAmount)} ${entry.fluidType}'
            .trim(),
      );
    }
    if (entry.cantMeasure) {
      parts.add('🚽 ✓');
    } else if (entry.urineOutput.isNotEmpty) {
      parts.add('🚽 ${localDigits(context, entry.urineOutput)}');
    }
    if (entry.bladderSensation != null) {
      parts.add(
        localDigits(context, '${l10n.sensationAbbr}${entry.bladderSensation}'),
      );
    }
    if (entry.pad) parts.add('🟦 ${l10n.pad}');

    return Text(
      parts.isEmpty ? l10n.tapToAddEntry : parts.join('  ·  '),
      style: GoogleFonts.poppins(
        fontSize: 11,
        color: parts.isEmpty ? Colors.grey.shade400 : Colors.black87,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _markerChip(String label, int day, int slot, String? current) {
    final l10n = AppLocalizations.of(context)!;
    final active = current == label;
    final displayLabel = label == 'BED' ? l10n.bed : l10n.woke;
    return GestureDetector(
      onTap: () => _toggleMarker(day, slot, label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF00897B) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? const Color(0xFF00897B) : Colors.grey.shade300,
          ),
        ),
        child: Text(
          displayLabel,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : Colors.grey.shade700,
          ),
        ),
      ),
    );
  }

  Widget _miniField({
    required String fieldKey,
    required String label,
    required String value,
    required ValueChanged<String> onChanged,
    bool enabled = true,
  }) {
    return TextFormField(
      key: ValueKey('$fieldKey-$_loadRevision'),
      initialValue: value,
      enabled: enabled,
      style: GoogleFonts.poppins(fontSize: 12),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.poppins(fontSize: 11),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        filled: !enabled,
        fillColor: Colors.grey.shade100,
      ),
      onChanged: onChanged,
    );
  }

  Widget _checkbox(bool value, {double size = 20}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: value ? const Color(0xFF00897B) : Colors.transparent,
        border: Border.all(
          color: value ? const Color(0xFF00897B) : Colors.grey,
        ),
        borderRadius: BorderRadius.circular(4),
      ),
      child: value
          ? Icon(Icons.check, size: size * 0.7, color: Colors.white)
          : null,
    );
  }

  void _showSensationGuide() {
    final l10n = AppLocalizations.of(context)!;
    final sensationLabels = _getSensationLabels(l10n);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          l10n.sensationCodesTitle,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: sensationLabels.entries
              .map(
                (e) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    e.value,
                    style: GoogleFonts.poppins(fontSize: 12),
                  ),
                ),
              )
              .toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              l10n.close,
              style: GoogleFonts.poppins(color: const Color(0xFF00897B)),
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the payload sent to Supabase, skipping time slots the patient
  /// left untouched.
  Map<String, dynamic> _buildDiaryPayload() {
    final diary = <String, dynamic>{};
    for (var day = 0; day < 3; day++) {
      final dayMap = <String, dynamic>{};
      for (var slot = 0; slot < _timeSlotKeys.length; slot++) {
        final entry = _data[day][slot];
        final marker = _markers[day][slot];
        final isEmpty =
            entry.fluidAmount.isEmpty &&
            entry.fluidType.isEmpty &&
            entry.urineOutput.isEmpty &&
            !entry.cantMeasure &&
            entry.bladderSensation == null &&
            !entry.pad &&
            marker == null;
        if (isEmpty) continue;
        dayMap[_timeSlotKeys[slot]] = {
          'fluidAmount': entry.fluidAmount,
          'fluidType': entry.fluidType,
          'urineOutput': entry.urineOutput,
          'cantMeasure': entry.cantMeasure,
          'bladderSensation': entry.bladderSensation,
          'pad': entry.pad,
          // Bed and wake times: the reason a bladder diary records nocturia
          // at all. Collected and shown, but previously dropped on submit.
          'marker': marker,
        };
      }
      if (dayMap.isNotEmpty) {
        diary['day${day + 1}'] = dayMap;
      }
    }
    return diary;
  }

  /// Inserts the diary as a new row and remembers its id.
  Future<void> _insertDiary(String userId, Map<String, dynamic> payload) async {
    // submitted_at is left to the column's `now()` default. It was sent
    // as DateTime.now().toIso8601String(), which for a local DateTime
    // carries no offset, so Postgres read the wall-clock reading as UTC
    // and every diary was stamped a whole timezone into the future —
    // +05:30 here, and whatever the patient's phone is set to elsewhere.
    // The server's clock is the one that can be trusted anyway.
    final row = await Supabase.instance.client
        .from('bladder_diaries')
        .insert({'user_id': userId, 'diary': payload})
        .select('id')
        .single();
    _diaryId = row['id'] as String?;
    debugPrint('Bladder diary saved as $_diaryId');
  }

  Future<void> _submitDiary() async {
    // Retry lives on a snackbar, which can outlive this screen.
    if (!mounted || _isSubmitting) return;
    setState(() => _isSubmitting = true);

    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    // Null while the save succeeds; a message to show the patient otherwise.
    String? failure;

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      final payload = _buildDiaryPayload();
      if (userId == null) {
        failure = l10n.diarySaveSignedOut;
      } else if (payload.isEmpty) {
        // Nothing to record. Worth refusing rather than storing an empty
        // diary that reads as three days of no fluid and no voids.
        failure = l10n.diaryEmpty;
      } else if (_diaryId != null) {
        // Already submitted once: edit that diary rather than store a second
        // copy of the same three days.
        //
        // An update that matches no row is not an error to PostgREST, so
        // this used to report success for a diary that no longer existed —
        // deleted since, or not visible to this patient — and the entries
        // were stored nowhere. Asking for the updated ids shows whether
        // anything was written. If not, there is no diary left to duplicate,
        // so the entries are saved as a new one rather than lost.
        final updated = await Supabase.instance.client
            .from('bladder_diaries')
            .update({'diary': payload})
            .eq('id', _diaryId!)
            .select('id');
        if (updated.isEmpty) {
          debugPrint('Bladder diary $_diaryId is gone; saving it anew');
          _diaryId = null;
          await _insertDiary(userId, payload);
        } else {
          debugPrint('Bladder diary $_diaryId updated');
        }
      } else {
        await _insertDiary(userId, payload);
      }
      // The draft is deliberately kept. Clearing it on submit emptied the
      // form the next time the patient opened the diary, which read as three
      // days of readings being thrown away. It is cleared on sign-out, which
      // is the point at which it must not survive.
      await DiaryDraftStore.save(_draftJson());
    } catch (e) {
      debugPrint('Bladder diary save error: $e');
      failure = l10n.diarySaveFailed;
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (failure != null) {
      // Say so, and stay put. Three days of entries are still on screen and
      // are held only in memory, so navigating away would discard them.
      messenger.showSnackBar(
        SnackBar(
          content: Text(failure),
          duration: const Duration(seconds: 8),
          // The snackbar can still be up after the patient has left the
          // diary; _submitDiary then returns at once rather than reaching
          // for a context that is no longer in the tree.
          action: SnackBarAction(label: l10n.retry, onPressed: _submitDiary),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          l10n.diarySubmittedTitle,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, color: Color(0xFF00897B), size: 56),
            const SizedBox(height: 12),
            Text(
              l10n.diarySubmittedMessage,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 13),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              if (!context.mounted) return;
              context.go('/dashboard');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00897B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              l10n.continueText,
              style: GoogleFonts.poppins(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: const Color(0xFFF5F9F8),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => context.go('/dashboard'),
        ),
        title: Text(
          l10n.bladderDiaryTitle,
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: const Color(0xFF00897B),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline, color: Colors.white),
            tooltip: l10n.sensationCodes,
            onPressed: _showSensationGuide,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelStyle: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
          unselectedLabelStyle: GoogleFonts.poppins(
            fontWeight: FontWeight.normal,
            fontSize: 13,
          ),
          tabs: [
            Tab(text: l10n.day1),
            Tab(text: l10n.day2),
            Tab(text: l10n.day3),
          ],
        ),
      ),
      body: _restoring
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [_buildDayTab(0), _buildDayTab(1), _buildDayTab(2)],
            ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16),
        child: ElevatedButton(
          onPressed: _isSubmitting || _restoring ? null : _submitDiary,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF00897B),
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            l10n.submitDiary,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
