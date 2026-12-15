import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../l10n/app_localizations.dart';
import '../services/admin_repository.dart';
import '../../../services/translation_service.dart';
import '../widgets/admin_ui.dart';
import 'admin_question_search_screen.dart';
import 'admin_topics_screen.dart';
import '../../../screens/theory/quiz_cards_screen.dart';

/// Admin Categories Screen
/// Shows all quiz categories with edit/add functionality
class AdminCategoriesScreen extends StatefulWidget {
  const AdminCategoriesScreen({super.key});

  @override
  State<AdminCategoriesScreen> createState() => _AdminCategoriesScreenState();
}

class _AdminCategoriesScreenState extends State<AdminCategoriesScreen> {
  final AdminRepository _adminRepository = AdminRepository();
  List<Map<String, dynamic>> _categories = [];
  bool _isLoading = true;
  String? _error;
  final Map<int, int> _theoryCardCounts = {};
  final Map<int, int> _quizCounts = {};
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final categories = await _adminRepository.getTheoryChapters();
      final sortedCategories = List<Map<String, dynamic>>.from(categories)
        ..sort((a, b) {
          final aId = a['id'] as int? ?? 0;
          final bId = b['id'] as int? ?? 0;
          return aId.compareTo(bId);
        });

      _theoryCardCounts.clear();
      _quizCounts.clear();

      // Load counts in parallel
      await Future.wait(
        sortedCategories.map((category) async {
          final id = category['id'] as int;
          final cardCount = await _adminRepository.getTheoryCardCountByChapter(
            id,
          );
          final quizCount = await _adminRepository.getQuestionCountByChapter(
            id,
          );
          _theoryCardCounts[id] = cardCount;
          _quizCounts[id] = quizCount;
        }),
      );

      if (mounted) {
        setState(() {
          _categories = sortedCategories;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  String _getLocalizedName(Map<String, dynamic> item, String langCode) {
    switch (langCode) {
      case 'en':
        return item['name_en'] ?? item['name_it'] ?? '';
      case 'bn':
        return item['name_bn'] ?? item['name_it'] ?? '';
      default:
        return item['name_it'] ?? '';
    }
  }

  Color _parseColor(String? colorHex) {
    final theme = Theme.of(context);
    if (colorHex == null || colorHex.isEmpty) {
      return theme.colorScheme.primary;
    }
    try {
      final hexString = colorHex.replaceAll('0x', '').replaceAll('#', '');
      return Color(int.parse(hexString, radix: 16));
    } catch (e) {
      return theme.colorScheme.primary;
    }
  }

  void _navigateToquizzes(Map<String, dynamic> category) {
    HapticFeedback.mediumImpact();
    final chapterId = category['id'] as int;
    final langCode = Localizations.localeOf(context).languageCode;

    // Navigate to theory cards screen for this chapter
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => QuizCardsScreen(
          chapterId: chapterId,
          chapterName: _getLocalizedName(category, langCode),
        ),
      ),
    ).then((_) => _loadCategories());
  }

  void _navigateToTopics(Map<String, dynamic> category) {
    HapticFeedback.mediumImpact();
    final langCode = Localizations.localeOf(context).languageCode;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AdminTopicsScreen(
          categoryId: category['id'] as int,
          categoryName: _getLocalizedName(category, langCode),
          categoryColor: _parseColor(category['color_hex'] as String?),
        ),
      ),
    ).then((_) => _loadCategories());
  }

  Future<void> _showEditDialog([Map<String, dynamic>? category]) async {
    HapticFeedback.mediumImpact();
    final l10n = AppLocalizations.of(context)!;
    final isEditing = category != null;

    final nameItController = TextEditingController(
      text: category?['name_it'] ?? '',
    );
    final nameEnController = TextEditingController(
      text: category?['name_en'] ?? '',
    );
    final nameBnController = TextEditingController(
      text: category?['name_bn'] ?? '',
    );
    final colorController = TextEditingController(
      text: category?['color_hex'] ?? '',
    );
    final orderController = TextEditingController(
      text: (category?['display_order'] ?? 0).toString(),
    );

    final translator = AutoTranslateGroup(
      italian: nameItController,
      english: nameEnController,
      bangla: nameBnController,
    );

    final result = await showDialog<dynamic>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEditing ? l10n.adminEditCategory : l10n.adminAddCategory),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameItController,
                decoration: InputDecoration(
                  labelText: '${l10n.adminNameIt} *',
                  border: const OutlineInputBorder(),
                ),
              ),
              const AutoTranslateSourceHint(),
              const SizedBox(height: 12),
              TextField(
                controller: nameEnController,
                decoration: InputDecoration(
                  labelText: l10n.adminNameEn,
                  border: const OutlineInputBorder(),
                ),
              ),
              AutoTranslateHint(group: translator, lang: 'en'),
              const SizedBox(height: 12),
              TextField(
                controller: nameBnController,
                decoration: InputDecoration(
                  labelText: l10n.adminNameBn,
                  border: const OutlineInputBorder(),
                ),
              ),
              AutoTranslateHint(group: translator, lang: 'bn'),
              const SizedBox(height: 12),
              TextField(
                controller: colorController,
                decoration: InputDecoration(
                  labelText: l10n.adminColorHex,
                  hintText: 'e.g., 0xFF3498DB',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: orderController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: l10n.adminDisplayOrder,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (isEditing)
                TextButton(
                  onPressed: () => Navigator.pop(context, 'delete'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.redAccent,
                  ),
                  child: Text(l10n.adminDelete),
                )
              else
                const SizedBox.shrink(),
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(l10n.settingsCancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      await translator.settle();
                      if (!context.mounted) return;
                      if (nameItController.text.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.adminFieldRequired)),
                        );
                        return;
                      }

                      final success = await _adminRepository.upsertCategory(
                        id: category?['id'] as int?,
                        nameIt: nameItController.text,
                        nameEn: nameEnController.text.isEmpty
                            ? null
                            : nameEnController.text,
                        nameBn: nameBnController.text.isEmpty
                            ? null
                            : nameBnController.text,
                        colorHex: colorController.text.isEmpty
                            ? null
                            : colorController.text,
                        displayOrder: int.tryParse(orderController.text) ?? 0,
                      );

                      if (context.mounted) {
                        Navigator.pop(context, success ? 'save' : false);
                      }
                    },
                    child: Text(l10n.settingsConfirm),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
    translator.dispose();

    if (result == 'save') {
      _loadCategories();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.adminSavedSuccessfully),
            backgroundColor: Colors.green,
          ),
        );
      }
    } else if (result == 'delete') {
      _deleteCategory(category!);
    }
  }

  Future<void> _deleteCategory(Map<String, dynamic> category) async {
    final l10n = AppLocalizations.of(context)!;
    final langCode = Localizations.localeOf(context).languageCode;
    final confirmed = await confirmAdminDelete(
      context,
      title: l10n.adminDeleteCategory,
      itemName: _getLocalizedName(category, langCode),
    );

    if (confirmed == true) {
      final success = await _adminRepository.deleteCategory(
        category['id'] as int,
      );
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.adminDeletedSuccessfully),
            backgroundColor: Colors.green,
          ),
        );
        _loadCategories();
      }
    }
  }

  List<Map<String, dynamic>> _visibleCategories(String langCode) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return _categories;
    return _categories.where((c) {
      final haystack = [
        c['id'].toString(),
        c['name_it'],
        c['name_en'],
        c['name_bn'],
      ].whereType<String>().join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final langCode = Localizations.localeOf(context).languageCode;
    final visible = _visibleCategories(langCode);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.adminQuizTheoryTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.manage_search),
            tooltip: l10n.adminFindQuestion,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const AdminQuestionSearchScreen(),
              ),
            ).then((_) => _loadCategories()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showEditDialog(),
        icon: const Icon(Icons.add),
        label: Text(l10n.adminAddCategory),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? AdminMessage.loadFailed(context, _loadCategories)
          : _categories.isEmpty
          ? AdminMessage(
              icon: Icons.folder_open_outlined,
              title: l10n.adminNoCategories,
            )
          : RefreshIndicator(
              onRefresh: _loadCategories,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                itemCount: visible.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        children: [
                          AdminSearchField(
                            controller: _searchController,
                            hint: l10n.adminSearchChapters,
                            onChanged: (_) => setState(() {}),
                          ),
                          if (visible.isEmpty)
                            AdminMessage(
                              icon: Icons.search_off,
                              title: l10n.adminNoMatches,
                            ),
                        ],
                      ),
                    );
                  }
                  final category = visible[index - 1];
                  final id = category['id'] as int;
                  final color = _parseColor(category['color_hex'] as String?);

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _navigateToquizzes(category),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '$id',
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 22,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _getLocalizedName(category, langCode),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    l10n.adminCardsAndQuestions(
                                      _theoryCardCounts[id] ?? 0,
                                      _quizCounts[id] ?? 0,
                                    ),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              tooltip: l10n.adminEdit,
                              onPressed: () => _showEditDialog(category),
                            ),
                            Icon(
                              Icons.chevron_right,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
