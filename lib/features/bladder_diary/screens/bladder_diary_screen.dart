import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/locale/digits.dart';
import '../../../core/theme/patient_colors.dart';
import '../../../core/widgets/patient_feedback.dart';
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
  DiaryDraftStore? _draftStore;

  bool get _sessionIsCurrent {
    final draft = _draftStore;
    return draft != null &&
        draft.isCurrent &&
        Supabase.instance.client.auth.currentUser?.id == draft.userId;
  }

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
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId != null) _draftStore = DiaryDraftStore(userId);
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
    if (!mounted) return;
    setState(fn);
    if (_sessionIsCurrent) unawaited(_draftStore!.save(_draftJson()));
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
    if (!_sessionIsCurrent) return;
    final draft = await _draftStore!.load();
    if (!mounted || !_sessionIsCurrent) return;

    if (draft == null) {
      await _loadSubmittedDiary();
      return;
    }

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
    });
  }

  /// Loads the patient's most recent diary, and the id of the row holding it.
  Future<void> _loadSubmittedDiary() async {
    try {
      if (!_sessionIsCurrent) return;
      final userId = _draftStore!.userId;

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
      if (diary == null || !mounted || !_sessionIsCurrent) return;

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
      });

      // Hold it locally too, so the next visit does not need the network.
      if (_sessionIsCurrent) await _draftStore!.save(_draftJson());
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

  void _openSlot(int day, int slot) {
    final l10n = AppLocalizations.of(context)!;
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (context) => _DiarySlotEditor(
          day: [l10n.day1, l10n.day2, l10n.day3][day],
          time: _getLocalizedTimeSlot(slot, l10n),
          entry: _data[day][slot],
          marker: _markers[day][slot],
          sensationLabels: _getSensationLabels(l10n),
          onEdit: _edit,
          onMarkerChanged: (marker) => _edit(() {
            if (marker == null) {
              _markers[day].remove(slot);
            } else {
              _markers[day][slot] = marker;
            }
          }),
        ),
      ),
    );
  }

  Widget _buildDayTab(int day) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    return ListView.builder(
      key: PageStorageKey('diary-day-$day'),
      padding: const EdgeInsets.all(12),
      itemCount: _timeSlotKeys.length,
      itemBuilder: (context, slot) {
        final entry = _data[day][slot];
        final summary = _slotSummary(context, l10n, entry, _markers[day][slot]);
        return Card(
          key: ValueKey('diary-$day-$slot'),
          margin: const EdgeInsets.only(bottom: 8),
          color: palette.surface,
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            title: Text(
              _getLocalizedTimeSlot(slot, l10n),
              style: TextStyle(color: palette.ink, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              summary ?? l10n.tapToAddEntry,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: palette.muted),
            ),
            trailing: Icon(Icons.chevron_right, color: palette.accent),
            onTap: () => _openSlot(day, slot),
          ),
        );
      },
    );
  }

  String? _slotSummary(
    BuildContext context,
    AppLocalizations l10n,
    BladderDiaryEntry entry,
    String? marker,
  ) {
    final parts = <String>[];
    if (marker != null) parts.add(marker == 'BED' ? l10n.bed : l10n.woke);
    if (entry.fluidAmount.isNotEmpty || entry.fluidType.isNotEmpty) {
      final amount = localDigits(context, entry.fluidAmount);
      final drink = '$amount ${entry.fluidType}'.trim();
      parts.add('${l10n.drinks} · $drink');
    }
    if (entry.cantMeasure) {
      parts.add(l10n.cantMeasure);
    } else if (entry.urineOutput.isNotEmpty) {
      parts.add(
        '${l10n.urineOutput} · ${localDigits(context, entry.urineOutput)}',
      );
    }
    if (entry.bladderSensation != null) {
      parts.add(
        localDigits(context, '${l10n.sensationAbbr}${entry.bladderSensation}'),
      );
    }
    if (entry.pad) parts.add(l10n.pad);
    return parts.isEmpty ? null : parts.join('  •  ');
  }

  void _showSensationGuide() {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    final sensationLabels = _getSensationLabels(l10n);
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          l10n.sensationCodesTitle,
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: sensationLabels.entries
              .map(
                (e) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(e.value, style: TextStyle(fontSize: 12)),
                ),
              )
              .toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.close, style: TextStyle(color: palette.accent)),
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
      final userId = _sessionIsCurrent ? _draftStore!.userId : null;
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
            .eq('user_id', userId)
            .select('id');
        if (!_sessionIsCurrent) return;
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
      if (_sessionIsCurrent) await _draftStore!.save(_draftJson());
    } catch (e) {
      debugPrint('Bladder diary save error: $e');
      failure = l10n.diarySaveFailed;
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (_draftStore != null && !_sessionIsCurrent) return;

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

    PatientFeedback.success();
    showDialog(
      context: context,
      builder: (dialogContext) {
        final palette = PatientPalette.of(dialogContext);
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            l10n.diarySubmittedTitle,
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle, color: palette.accent, size: 56),
              const SizedBox(height: 12),
              Text(
                l10n.diarySubmittedMessage,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                if (!context.mounted) return;
                context.go('/dashboard');
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: palette.onAccent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                l10n.continueText,
                style: TextStyle(color: palette.onAccent),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = PatientPalette.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: palette.page,
      appBar: AppBar(
        title: Text(l10n.bladderDiaryTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: l10n.sensationCodes,
            onPressed: _showSensationGuide,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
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
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(16),
        child: ElevatedButton(
          onPressed: _isSubmitting || _restoring ? null : _submitDiary,
          child: _isSubmitting
              ? Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  children: [
                    const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    Text(l10n.submitDiary, textAlign: TextAlign.center),
                  ],
                )
              : Text(l10n.submitDiary, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

class _DiarySlotEditor extends StatefulWidget {
  const _DiarySlotEditor({
    required this.day,
    required this.time,
    required this.entry,
    required this.marker,
    required this.sensationLabels,
    required this.onEdit,
    required this.onMarkerChanged,
  });

  final String day;
  final String time;
  final BladderDiaryEntry entry;
  final String? marker;
  final Map<int, String> sensationLabels;
  final ValueChanged<VoidCallback> onEdit;
  final ValueChanged<String?> onMarkerChanged;

  @override
  State<_DiarySlotEditor> createState() => _DiarySlotEditorState();
}

class _DiarySlotEditorState extends State<_DiarySlotEditor> {
  late String? _marker = widget.marker;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final palette = PatientPalette.of(context);
    final headings = Theme.of(context).textTheme.titleMedium;
    final entry = widget.entry;
    final markers = {'BED': l10n.bed, 'WOKE': l10n.woke};

    return Scaffold(
      backgroundColor: palette.page,
      appBar: AppBar(title: Text('${widget.day} · ${widget.time}')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in markers.entries)
                        ChoiceChip(
                          label: Text(option.value),
                          selected: _marker == option.key,
                          onSelected: (selected) {
                            setState(
                              () => _marker = selected ? option.key : null,
                            );
                            widget.onMarkerChanged(_marker);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(l10n.drinks, style: headings),
                  const SizedBox(height: 8),
                  TextFormField(
                    initialValue: entry.fluidAmount,
                    decoration: _decoration(l10n.amountMlCups),
                    onChanged: (value) => widget.onEdit(
                      () => entry.fluidAmount = toAsciiDigits(value),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: entry.fluidType,
                    decoration: _decoration(l10n.fluidType),
                    onChanged: (value) =>
                        widget.onEdit(() => entry.fluidType = value),
                  ),
                  const SizedBox(height: 20),
                  Text(l10n.urineOutput, style: headings),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: ValueKey(entry.cantMeasure),
                    initialValue: entry.urineOutput,
                    enabled: !entry.cantMeasure,
                    decoration: _decoration(l10n.mlOrLeak),
                    onChanged: (value) => widget.onEdit(
                      () => entry.urineOutput = toAsciiDigits(value),
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.cantMeasure),
                    controlAffinity: ListTileControlAffinity.leading,
                    value: entry.cantMeasure,
                    onChanged: (value) {
                      widget.onEdit(() {
                        entry.cantMeasure = value ?? false;
                        if (entry.cantMeasure) entry.urineOutput = '';
                      });
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: entry.bladderSensation,
                    isExpanded: true,
                    itemHeight: null,
                    decoration: _decoration(l10n.bladderSensation),
                    hint: Text(l10n.tapToSelect),
                    items: [
                      for (final sensation in widget.sensationLabels.entries)
                        DropdownMenuItem(
                          value: sensation.key,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(sensation.value),
                          ),
                        ),
                    ],
                    selectedItemBuilder: (context) => [
                      for (final code in widget.sensationLabels.keys)
                        Text(localDigits(context, '${l10n.code} $code')),
                    ],
                    onChanged: (value) =>
                        widget.onEdit(() => entry.bladderSensation = value),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.pad),
                    controlAffinity: ListTileControlAffinity.leading,
                    value: entry.pad,
                    onChanged: (value) {
                      widget.onEdit(() => entry.pad = value ?? false);
                      setState(() {});
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () {
                  if (ModalRoute.of(context)?.isCurrent == true) {
                    Navigator.of(context).pop();
                  }
                },
                child: Text(l10n.diaryEntryDone),
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _decoration(String label) =>
      InputDecoration(labelText: label, border: const OutlineInputBorder());
}
