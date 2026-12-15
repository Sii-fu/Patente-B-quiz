import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/theme.dart';
import '../../providers/language_provider.dart';
import 'package:provider/provider.dart';
import 'quiz_questions_screen.dart';
import '../../features/admin/services/admin_repository.dart';
import '../../models/profile.dart';
import 'edit_theory_card_screen.dart';
import '../../features/admin/widgets/admin_ui.dart';
import '../../features/admin/theory/new_theory_card_screen.dart';
import '../../services/admin_selection_state.dart';

class QuizCardsScreen extends StatefulWidget {
  final int chapterId;
  final String chapterName;

  const QuizCardsScreen({
    super.key,
    required this.chapterId,
    required this.chapterName,
  });

  @override
  State<QuizCardsScreen> createState() => _QuizCardsScreenState();
}

class _QuizCardsScreenState extends State<QuizCardsScreen> {
  final _supabase = Supabase.instance.client;
  final AdminRepository _adminRepo = AdminRepository();
  List<Map<String, dynamic>> _cards = [];
  bool _isLoading = true;
  String? _error;
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _checkAdminStatus();
    _loadCards();
  }

  Future<void> _checkAdminStatus() async {
    final profile = await _adminRepo.getCurrentUserProfile();
    if (mounted) {
      setState(() {
        _isAdmin = profile?.isAdmin ?? false;
      });
    }
  }

  final TextEditingController _searchController = TextEditingController();

  /// Questions per subtopic, shown to admins on each card.
  Map<int, int> _questionCounts = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadQuestionCounts() async {
    final subtopicIds = _cards
        .map((c) => c['subtopic_id'])
        .whereType<int>()
        .toList();
    if (subtopicIds.isEmpty) return;
    try {
      final rows = await _supabase
          .from('questions')
          .select('subtopic_id')
          .inFilter('subtopic_id', subtopicIds);
      final counts = <int, int>{};
      for (final row in rows) {
        final id = row['subtopic_id'] as int?;
        if (id != null) counts[id] = (counts[id] ?? 0) + 1;
      }
      if (mounted) setState(() => _questionCounts = counts);
    } catch (e) {
      debugPrint('Error loading question counts: $e');
    }
  }

  List<Map<String, dynamic>> get _visibleCards {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return _cards;
    return _cards.where((card) {
      final haystack = [
        '${card['id'] % 100}',
        card['title_it'],
        card['title_en'],
        card['title_bn'],
        card['text_it'],
        card['text_en'],
        card['text_bn'],
      ].whereType<String>().join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  Future<void> _loadCards() async {
    try {
      setState(() {
        _isLoading = true;
        _error = null;
      });

      final response = await _supabase
          .from('theory_cards')
          .select(
            'id, title_it, title_en, title_bn, text_it, text_en, text_bn, image_url, subtopic_id, display_order',
          )
          .eq('chapter_id', widget.chapterId)
          .order('id', ascending: true);

      setState(() {
        _cards = List<Map<String, dynamic>>.from(response);
        _isLoading = false;
      });
      _loadQuestionCounts();
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  String _getLocalizedTitle(Map<String, dynamic> card, String languageCode) {
    switch (languageCode) {
      case 'en':
        return card['title_en'] ?? card['title_it'] ?? 'Card ${card['id']}';
      case 'bn':
        return card['title_bn'] ?? card['title_it'] ?? 'Card ${card['id']}';
      default:
        return card['title_it'] ?? 'Card ${card['id']}';
    }
  }

  String _getLocalizedText(Map<String, dynamic> card, String languageCode) {
    switch (languageCode) {
      case 'en':
        return card['text_en'] ?? card['text_it'] ?? '';
      case 'bn':
        return card['text_bn'] ?? card['text_it'] ?? '';
      default:
        return card['text_it'] ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final languageProvider = Provider.of<LanguageProvider>(context);
    final currentLanguage = languageProvider.locale.languageCode;

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.chapterName,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
            Text(
              l10n.adminTheoryCards,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: theme.colorScheme.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      floatingActionButton: _isAdmin
          ? FloatingActionButton.extended(
              onPressed: _addCard,
              icon: const Icon(Icons.add),
              label: Text(l10n.adminAddTheoryCard),
            )
          : null,
      body: _buildBody(theme, l10n, currentLanguage),
    );
  }

  Future<void> _addCard() async {
    HapticFeedback.selectionClick();
    final created = await Navigator.push<CreatedTheoryCard>(
      context,
      MaterialPageRoute(
        builder: (_) => NewTheoryCardScreen(
          chapterId: widget.chapterId,
          chapterName: widget.chapterName,
        ),
      ),
    );
    if (created == null || !mounted) return;
    await _loadCards();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final number = created.cardId % 100;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.adminCardCreated(number)),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: l10n.adminAddQuestionsNow,
          onPressed: () {
            AdminSelectionState.rememberSubtopic(
              widget.chapterId,
              created.subtopicId,
            );
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => QuizQuestionsScreen(
                  subtopicId: created.subtopicId,
                  cardTitle: '$number. ${created.title}',
                  chapterId: widget.chapterId,
                ),
              ),
            ).then((_) => _loadQuestionCounts());
          },
        ),
      ),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    AppLocalizations l10n,
    String currentLanguage,
  ) {
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(color: theme.colorScheme.primary),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: theme.colorScheme.error),
            const SizedBox(height: 16),
            Text(
              l10n.theoryCardQuizErrorLoading,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadCards,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.retry),
            ),
          ],
        ),
      );
    }

    if (_cards.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.description_outlined,
              size: 64,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.adminNoTheoryCards,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    final cards = _visibleCards;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      itemCount: cards.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              children: [
                AdminSearchField(
                  controller: _searchController,
                  hint: l10n.adminSearchTheory,
                  onChanged: (_) => setState(() {}),
                ),
                if (cards.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 32),
                    child: Text(
                      l10n.adminNoMatches,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          );
        }
        return _buildCardItem(cards[index - 1], theme, currentLanguage);
      },
    );
  }

  Widget _buildCardItem(
    Map<String, dynamic> card,
    ThemeData theme,
    String currentLanguage,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final cardTitle =
        '${card['id'] % 100}. ${_getLocalizedTitle(card, currentLanguage)}';
    final cardText = _getLocalizedText(card, currentLanguage);
    final subtopicId = card['subtopic_id'] as int?;
    final imageUrl = card['image_url'] as String?;

    // Show preview of text (first 100 characters)
    // final previewText = cardText.length > 100
    //     ? '${cardText.substring(0, 100)}...'
    //     : cardText;

    final previewText = cardText;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () {
          if (subtopicId == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l10n.theoryCardQuizEmpty),
                backgroundColor: theme.colorScheme.error,
              ),
            );
            return;
          }

          HapticFeedback.lightImpact();
          AdminSelectionState.rememberSubtopic(widget.chapterId, subtopicId);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => QuizQuestionsScreen(
                subtopicId: subtopicId,
                cardTitle: cardTitle,
                chapterId: widget.chapterId,
              ),
            ),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (imageUrl != null && imageUrl.isNotEmpty)
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: theme.colorScheme.surfaceContainerHighest,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Icon(
                            Icons.description,
                            size: 28,
                            color: theme.colorScheme.primary,
                          );
                        },
                      ),
                    )
                  else
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: theme.colorScheme.primaryContainer,
                      ),
                      child: Icon(
                        Icons.description,
                        size: 28,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      cardTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  if (_isAdmin)
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      color: theme.colorScheme.primary,
                      tooltip: l10n.adminEditTheoryCard,
                      onPressed: () => _showEditCardDialog(card, theme),
                    ),
                  if (subtopicId != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.quiz,
                            size: 14,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _isAdmin && _questionCounts.isNotEmpty
                                ? '${_questionCounts[subtopicId] ?? 0}'
                                : 'Quiz',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (previewText.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  previewText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showEditCardDialog(Map<String, dynamic> card, ThemeData theme) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            EditTheoryCardScreen(card: card, chapterId: widget.chapterId),
      ),
    );

    // Reload cards if changes were made
    if (result == true) {
      _loadCards();
    }
  }
}
