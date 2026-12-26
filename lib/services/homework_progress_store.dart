import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Answers of a homework attempt that is still open, kept on the phone so
/// nothing is lost if the app closes or the final submit fails.
class HomeworkProgress {
  HomeworkProgress({
    required this.attemptId,
    required this.homeworkId,
    required this.deadline,
    required this.questionIds,
    Map<int, bool>? answers,
  }) : answers = answers ?? <int, bool>{};

  final String attemptId;
  final String homeworkId;
  final DateTime deadline;

  /// In the order shown to the student.
  final List<int> questionIds;

  /// Question id -> chosen answer.
  final Map<int, bool> answers;

  bool get isExpired => !DateTime.now().isBefore(deadline);

  factory HomeworkProgress.fromJson(Map<String, dynamic> json) {
    return HomeworkProgress(
      attemptId: json['attempt_id'] as String,
      homeworkId: json['homework_id'] as String,
      deadline: DateTime.parse(json['deadline'] as String),
      questionIds: List<int>.from(json['question_ids'] as List),
      answers: (json['answers'] as Map<String, dynamic>)
          .map((key, value) => MapEntry(int.parse(key), value as bool)),
    );
  }

  Map<String, dynamic> toJson() => {
        'attempt_id': attemptId,
        'homework_id': homeworkId,
        'deadline': deadline.toUtc().toIso8601String(),
        'question_ids': questionIds,
        'answers': answers.map((key, value) => MapEntry('$key', value)),
      };
}

class HomeworkProgressStore {
  static String _prefix(String userId) => 'homework_progress_${userId}_';

  Future<void> save(String userId, HomeworkProgress progress) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '${_prefix(userId)}${progress.homeworkId}',
      jsonEncode(progress.toJson()),
    );
  }

  Future<HomeworkProgress?> load(String userId, String homeworkId) async {
    final prefs = await SharedPreferences.getInstance();
    return _read(prefs, '${_prefix(userId)}$homeworkId');
  }

  Future<List<HomeworkProgress>> loadAll(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs
        .getKeys()
        .where((key) => key.startsWith(_prefix(userId)))
        .map((key) => _read(prefs, key))
        .whereType<HomeworkProgress>()
        .toList();
  }

  Future<void> remove(String userId, String homeworkId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('${_prefix(userId)}$homeworkId');
  }

  HomeworkProgress? _read(SharedPreferences prefs, String key) {
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      return HomeworkProgress.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
