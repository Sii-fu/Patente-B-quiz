import 'package:flutter/foundation.dart';

import '../../../../models/homework_set.dart';
import '../../../../models/question.dart';
import '../../../../repositories/homework_repository.dart';

/// The questions chosen for the homework being created or edited. Shared by
/// the form and the question picker screens.
class HomeworkBuilderProvider extends ChangeNotifier {
  HomeworkBuilderProvider({
    required HomeworkRepository repository,
    this.editingHomework,
    this.copyOf,
  }) : _repository = repository;

  final HomeworkRepository _repository;

  /// The homework being changed; null when creating.
  final HomeworkSet? editingHomework;

  /// The homework a new one starts from.
  final HomeworkSet? copyOf;

  bool _isLoading = false;
  bool _loadFailed = false;
  bool _isFilling = false;
  Set<int> _fillChapterIds = {};
  int _targetCount = 30;
  List<Question> _selected = [];
  Set<int> _selectedIds = {};
  final Set<int> _autoFilledIds = {};
  List<int> _savedIds = [];

  bool get isLoading => _isLoading;
  bool get loadFailed => _loadFailed;
  bool get isFilling => _isFilling;

  /// The chapters last used for random questions.
  Set<int> get fillChapterIds => _fillChapterIds;
  bool get isAlreadyPublished => editingHomework?.isDraft == false;

  int get targetCount => _targetCount;
  int get selectedCount => _selected.length;
  bool get reachedTarget => _selected.length >= _targetCount;
  List<Question> get selectedQuestions => List.unmodifiable(_selected);
  List<int> get selectedQuestionIds => _selected.map((q) => q.id).toList();
  bool isSelected(int questionId) => _selectedIds.contains(questionId);
  bool isAutoFilled(int questionId) => _autoFilledIds.contains(questionId);

  /// How many chosen questions belong to this subtopic.
  int selectedInSubtopic(int? subtopicId) => subtopicId == null
      ? 0
      : _selected.where((q) => q.subtopicId == subtopicId).length;

  /// Whether questions were added or removed since loading. Order alone
  /// doesn't count.
  bool get questionsChanged => !setEquals(_selectedIds, _savedIds.toSet());

  /// Whether anything about the questions differs from when it was loaded.
  bool get hasUnsavedQuestions => !listEquals(selectedQuestionIds, _savedIds);

  Future<void> load() async {
    final source = editingHomework ?? copyOf;
    if (source == null) return;
    _isLoading = true;
    _loadFailed = false;
    notifyListeners();
    try {
      _selected = await _repository.getHomeworkQuestions(source.id);
      _selectedIds = _selected.map((q) => q.id).toSet();
      _savedIds = selectedQuestionIds;
      if (_selected.isNotEmpty) _targetCount = _selected.length;
    } catch (e) {
      // Never continue with an empty list: saving would drop the questions.
      debugPrint('Error loading homework questions: $e');
      _loadFailed = true;
    }
    _isLoading = false;
    notifyListeners();
  }

  void setTargetCount(int value) {
    if (value <= 0) return;
    _targetCount = value;
    notifyListeners();
  }

  /// Adds the question, or removes it if it is already chosen. Returns false
  /// when the homework is full.
  bool toggle(Question question) {
    if (isSelected(question.id)) {
      remove(question.id);
      return true;
    }
    return add([question]) == 1;
  }

  /// Adds as many of [questions] as still fit and returns how many were added.
  int add(Iterable<Question> questions) {
    var added = 0;
    for (final question in questions) {
      if (reachedTarget) break;
      if (!_selectedIds.add(question.id)) continue;
      _selected.add(question);
      added++;
    }
    if (added > 0) notifyListeners();
    return added;
  }

  void remove(int questionId) => removeAll([questionId]);

  void removeAll(Iterable<int> questionIds) {
    final ids = questionIds.toSet();
    _selected.removeWhere((q) => ids.contains(q.id));
    _selectedIds.removeAll(ids);
    _autoFilledIds.removeAll(ids);
    notifyListeners();
  }

  void reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    _selected.insert(newIndex, _selected.removeAt(oldIndex));
    notifyListeners();
  }

  /// Fills the free places with random questions from [chapterIds], or from
  /// the whole question bank when [all]. Returns how many were added.
  Future<int> autoFill(Set<int> chapterIds, {required bool all}) async {
    if (_isFilling || reachedTarget) return 0;
    _isFilling = true;
    _fillChapterIds = chapterIds;
    notifyListeners();
    try {
      final random = all
          ? await _repository.getRandomQuestionsToFill(
              selectedQuestionIds: selectedQuestionIds,
              targetCount: _targetCount,
            )
          : await _repository.getRandomQuestionsFromChapters(
              chapterIds: chapterIds,
              selectedQuestionIds: _selectedIds,
              count: _targetCount - selectedCount,
            );
      final before = Set<int>.from(_selectedIds);
      final added = add(random);
      _autoFilledIds.addAll(_selectedIds.difference(before));
      return added;
    } finally {
      _isFilling = false;
      notifyListeners();
    }
  }
}
