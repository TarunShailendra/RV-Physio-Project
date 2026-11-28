import '../../../core/utils/supabase_row.dart';

class IQOLModel {
  const IQOLModel({
    this.items = const [],
    this.durationYears = 0,
    this.durationMonths = 0,
    this.durationAnswered = false,
    this.severity = backgroundUnanswered,
    this.stressLeak = false,
    this.urgeLeak = false,
    this.freqCode = backgroundUnanswered,
  });

  final List<int> items;
  final int durationYears;
  final int durationMonths;

  /// The patient has set the duration, even if to 0 years and 0 months. A
  /// zero duration cannot otherwise be told apart from an untouched one.
  final bool durationAnswered;

  final int severity;
  final bool stressLeak;
  final bool urgeLeak;
  final int freqCode;

  /// Number of Likert items in the instrument.
  static const int itemCount = 22;

  /// Marks an item the patient has not answered. Valid responses are 1..5.
  static const int unanswered = 0;

  /// Marks a background severity or frequency the patient has not answered.
  /// Both scales run 0..5, so 0 is a real answer.
  ///
  /// They used to default to 1 and 0 and count as answered, so a patient who
  /// never touched them submitted those values as their own.
  static const int backgroundUnanswered = -1;

  /// Bounds of the background severity and frequency scales.
  static const int backgroundMin = 0;
  static const int backgroundMax = 5;

  /// All 22 items carry a valid response.
  bool get hasAllItems =>
      items.length == itemCount &&
      items.every((item) => item >= 1 && item <= 5);

  /// The background page asks how long the patient has had leakage.
  ///
  /// 0 years and 0 months is accepted once the patient has set it: it is the
  /// answer of someone whose leakage started less than a month ago, who
  /// previously could not finish the questionnaire at all.
  bool get hasDuration =>
      durationAnswered || durationYears > 0 || durationMonths > 0;

  /// The duration given is under a month.
  bool get isLessThanAMonth =>
      hasDuration && durationYears == 0 && durationMonths == 0;

  bool get hasSeverity =>
      severity >= backgroundMin && severity <= backgroundMax;

  bool get hasFreqCode =>
      freqCode >= backgroundMin && freqCode <= backgroundMax;

  /// Every question on the background page is answered. The two switches
  /// are not included: off is a real answer, and they have no other state.
  bool get hasBackground => hasDuration && hasSeverity && hasFreqCode;

  /// The whole questionnaire is answered. Nothing should be scored or saved
  /// before this holds: an unanswered item is stored as 0, which drags the
  /// raw score below its own floor.
  bool get isComplete => hasAllItems && hasBackground;

  /// Index of the first item still unanswered, or null when all are done.
  /// Used to send the patient back to the question they missed rather than
  /// refusing to submit without saying where the gap is.
  int? get firstUnansweredItemIndex {
    for (var index = 0; index < itemCount; index++) {
      final value = index < items.length ? items[index] : unanswered;
      if (value < 1 || value > 5) return index;
    }
    return null;
  }

  double get score {
    final normalizedItems = List<int>.generate(
      22,
      (index) => index < items.length ? items[index] : 1,
    );
    final sum = normalizedItems.fold<int>(0, (total, item) => total + item);
    return ((sum - 22) / 88) * 100;
  }

  IQOLModel copyWith({
    List<int>? items,
    int? durationYears,
    int? durationMonths,
    bool? durationAnswered,
    int? severity,
    bool? stressLeak,
    bool? urgeLeak,
    int? freqCode,
  }) {
    return IQOLModel(
      items: items ?? this.items,
      durationYears: durationYears ?? this.durationYears,
      durationMonths: durationMonths ?? this.durationMonths,
      durationAnswered: durationAnswered ?? this.durationAnswered,
      severity: severity ?? this.severity,
      stressLeak: stressLeak ?? this.stressLeak,
      urgeLeak: urgeLeak ?? this.urgeLeak,
      freqCode: freqCode ?? this.freqCode,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'items': items,
      'durationYears': durationYears,
      'durationMonths': durationMonths,
      'durationAnswered': durationAnswered,
      'severity': severity,
      'stressLeak': stressLeak,
      'urgeLeak': urgeLeak,
      'freqCode': freqCode,
      'score': score,
    };
  }

  /// The 22 item columns on `public.iqol_results`, in questionnaire order.
  static const List<String> itemColumns = [
    'q1',
    'q2',
    'q3',
    'q4',
    'q5',
    'q6',
    'q7',
    'q8',
    'q9',
    'q10',
    'q11',
    'q12',
    'q13',
    'q14',
    'q15',
    'q16',
    'q17',
    'q18',
    'q19',
    'q20',
    'q21',
    'q22',
  ];

  /// Rebuilds the questionnaire from a row of `public.iqol_results`.
  ///
  /// `iqol_score` is a generated column: Postgres derives it and rejects any
  /// insert that supplies one, so saveIqol omits it. It is not read back
  /// either — [score] is derived from the items restored here.
  factory IQOLModel.fromSupabaseRow(Map<String, dynamic> row) {
    return IQOLModel(
      items: [for (final column in itemColumns) asInt(row[column]) ?? 0],
      durationYears: asInt(row['duration_years']) ?? 0,
      durationMonths: asInt(row['duration_months']) ?? 0,
      // A stored row is a submitted questionnaire, so its duration — even
      // 0 and 0 — is the patient's answer.
      durationAnswered: true,
      severity: asInt(row['severity']) ?? backgroundUnanswered,
      stressLeak: asBool(row['stress_leak']),
      urgeLeak: asBool(row['urge_leak']),
      freqCode: asInt(row['freq_code']) ?? backgroundUnanswered,
    );
  }

  factory IQOLModel.fromJson(Map<String, dynamic> json) {
    return IQOLModel(
      items: List<int>.from(json['items'] as List? ?? const []),
      durationYears: json['durationYears'] as int? ?? 0,
      durationMonths: json['durationMonths'] as int? ?? 0,
      durationAnswered: json['durationAnswered'] as bool? ?? false,
      severity: json['severity'] as int? ?? backgroundUnanswered,
      stressLeak: json['stressLeak'] as bool? ?? false,
      urgeLeak: json['urgeLeak'] as bool? ?? false,
      freqCode: json['freqCode'] as int? ?? backgroundUnanswered,
    );
  }
}
