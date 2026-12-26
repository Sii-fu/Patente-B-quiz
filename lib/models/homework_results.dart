import 'homework_score.dart';

typedef HomeworkProgressCount = ({int done, int total});

/// Everything the admin results page shows for one homework.
class HomeworkResults {
  const HomeworkResults({
    required this.done,
    required this.notDone,
    required this.missedQuestions,
  });

  factory HomeworkResults.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> rows(String key) =>
        List<Map<String, dynamic>>.from(json[key] as List? ?? const []);
    return HomeworkResults(
      done: rows('done').map(HomeworkScore.fromJson).toList(),
      notDone: rows('not_done').map(HomeworkAbsentee.fromJson).toList(),
      missedQuestions: rows('questions').map(MissedQuestion.fromJson).toList(),
    );
  }

  /// Best score first.
  final List<HomeworkScore> done;
  final List<HomeworkAbsentee> notDone;

  /// Most mistakes first.
  final List<MissedQuestion> missedQuestions;
}

/// A student who hasn't done the homework.
class HomeworkAbsentee {
  const HomeworkAbsentee({required this.userId, this.name, this.phone});

  factory HomeworkAbsentee.fromJson(Map<String, dynamic> json) =>
      HomeworkAbsentee(
        userId: json['user_id'].toString(),
        name: json['name'] as String?,
        phone: json['phone'] as String?,
      );

  final String userId;
  final String? name;
  final String? phone;
}

class MissedQuestion {
  const MissedQuestion({
    required this.id,
    required this.textIt,
    this.textEn,
    this.textBn,
    required this.isTrue,
    required this.missed,
    required this.answered,
  });

  factory MissedQuestion.fromJson(Map<String, dynamic> json) => MissedQuestion(
        id: (json['id'] as num).toInt(),
        textIt: (json['text_it'] as String?) ?? '',
        textEn: json['text_en'] as String?,
        textBn: json['text_bn'] as String?,
        isTrue: json['is_true'] == true,
        missed: (json['missed'] as num).toInt(),
        answered: (json['answered'] as num).toInt(),
      );

  final int id;
  final String textIt;
  final String? textEn;
  final String? textBn;
  final bool isTrue;
  final int missed;
  final int answered;

  String getText(String languageCode) {
    final translated = switch (languageCode) {
      'en' => textEn,
      'bn' => textBn,
      _ => null,
    };
    return (translated ?? '').trim().isEmpty ? textIt : translated!;
  }
}
