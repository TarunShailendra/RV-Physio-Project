class DashboardModel {
  const DashboardModel({
    required this.currentWeek,
    this.totalWeeks = 8,
    required this.exercisesCompletedThisWeek,
    required this.exercisesTargetThisWeek,
    required this.adherencePercentage,
    required this.iciqScorePre,
    required this.iciqScorePost,
    required this.weeklyAdherence,
    this.hasExerciseActivity = false,
    this.currentDay = 1,
    this.itemsDoneToday = 0,
    this.itemsToday = 0,
  });

  final int currentWeek;
  final int totalWeeks;
  final int exercisesCompletedThisWeek;
  final int exercisesTargetThisWeek;
  final double adherencePercentage;
  final int iciqScorePre;
  final int iciqScorePost;
  final List<double> weeklyAdherence;
  final bool hasExerciseActivity;

  /// The first unfinished day of [currentWeek], and how many of its items are
  /// done. A programme day, not a calendar day.
  final int currentDay;
  final int itemsDoneToday;
  final int itemsToday;

  /// Whether each week is complete, week 1 first. A week's adherence reaches
  /// 100 only when every day it prescribes is done.
  List<bool> get weeksDone => [
    for (final adherence in weeklyAdherence) adherence >= 100,
  ];

  DashboardModel copyWith({
    int? currentWeek,
    int? totalWeeks,
    int? exercisesCompletedThisWeek,
    int? exercisesTargetThisWeek,
    double? adherencePercentage,
    int? iciqScorePre,
    int? iciqScorePost,
    List<double>? weeklyAdherence,
    bool? hasExerciseActivity,
    int? currentDay,
    int? itemsDoneToday,
    int? itemsToday,
  }) {
    return DashboardModel(
      currentWeek: currentWeek ?? this.currentWeek,
      totalWeeks: totalWeeks ?? this.totalWeeks,
      exercisesCompletedThisWeek:
          exercisesCompletedThisWeek ?? this.exercisesCompletedThisWeek,
      exercisesTargetThisWeek:
          exercisesTargetThisWeek ?? this.exercisesTargetThisWeek,
      adherencePercentage: adherencePercentage ?? this.adherencePercentage,
      iciqScorePre: iciqScorePre ?? this.iciqScorePre,
      iciqScorePost: iciqScorePost ?? this.iciqScorePost,
      weeklyAdherence: weeklyAdherence ?? this.weeklyAdherence,
      hasExerciseActivity: hasExerciseActivity ?? this.hasExerciseActivity,
      currentDay: currentDay ?? this.currentDay,
      itemsDoneToday: itemsDoneToday ?? this.itemsDoneToday,
      itemsToday: itemsToday ?? this.itemsToday,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'currentWeek': currentWeek,
      'totalWeeks': totalWeeks,
      'exercisesCompletedThisWeek': exercisesCompletedThisWeek,
      'exercisesTargetThisWeek': exercisesTargetThisWeek,
      'adherencePercentage': adherencePercentage,
      'iciqScorePre': iciqScorePre,
      'iciqScorePost': iciqScorePost,
      'weeklyAdherence': weeklyAdherence,
      'hasExerciseActivity': hasExerciseActivity,
    };
  }

  factory DashboardModel.fromJson(Map<String, dynamic> json) {
    final weeklyAdherence = (json['weeklyAdherence'] as List)
        .map((value) => (value as num).toDouble())
        .toList();
    return DashboardModel(
      currentWeek: json['currentWeek'] as int,
      totalWeeks: json['totalWeeks'] as int? ?? 8,
      exercisesCompletedThisWeek: json['exercisesCompletedThisWeek'] as int,
      exercisesTargetThisWeek: json['exercisesTargetThisWeek'] as int,
      adherencePercentage: (json['adherencePercentage'] as num).toDouble(),
      iciqScorePre: json['iciqScorePre'] as int,
      iciqScorePost: json['iciqScorePost'] as int,
      weeklyAdherence: weeklyAdherence,
      hasExerciseActivity:
          json['hasExerciseActivity'] as bool? ??
          weeklyAdherence.any((value) => value > 0),
    );
  }
}
