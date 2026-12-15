import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../l10n/app_localizations.dart';

/// Machine translation for the admin editors (Italian → English / Bangla).
///
/// Uses Google Translate's public web endpoint, which needs no API key. It is
/// unofficial: if Google ever blocks it, swap [_translateChunk] for the paid
/// Cloud Translation API (ideally behind a Supabase Edge Function so the key
/// never ships in the app). Callers only see [translate].
class TranslationService {
  TranslationService._();
  static final TranslationService instance = TranslationService._();

  static const int _maxChunk = 4000;
  final Map<String, String> _cache = {};

  /// Translates [text] from [from] to [to]. Throws on failure.
  Future<String> translate(
    String text, {
    required String to,
    String from = 'it',
  }) async {
    final source = text.trim();
    if (source.isEmpty) return '';
    final key = '$from>$to>$source';
    final cached = _cache[key];
    if (cached != null) return cached;

    final parts = <String>[];
    for (final chunk in _chunks(source)) {
      parts.add(await _translateChunk(chunk, from: from, to: to));
    }
    final result = parts.join('\n\n').trim();
    _cache[key] = result;
    return result;
  }

  /// Splits long text on paragraph, then line, boundaries.
  List<String> _chunks(String text) {
    if (text.length <= _maxChunk) return [text];
    final chunks = <String>[];
    final buffer = StringBuffer();
    for (final para in text.split(RegExp(r'\n\s*\n'))) {
      if (buffer.length + para.length + 2 > _maxChunk && buffer.isNotEmpty) {
        chunks.add(buffer.toString());
        buffer.clear();
      }
      if (para.length > _maxChunk) {
        for (var i = 0; i < para.length; i += _maxChunk) {
          chunks.add(para.substring(i, (i + _maxChunk).clamp(0, para.length)));
        }
        continue;
      }
      if (buffer.isNotEmpty) buffer.write('\n\n');
      buffer.write(para);
    }
    if (buffer.isNotEmpty) chunks.add(buffer.toString());
    return chunks;
  }

  Future<String> _translateChunk(
    String text, {
    required String from,
    required String to,
  }) async {
    final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
      'client': 'gtx',
      'sl': from,
      'tl': to,
      'dt': 't',
    });
    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded;charset=utf-8',
          },
          body: {'q': text},
        )
        .timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception('Translation failed (${response.statusCode})');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    final segments = data is List && data.isNotEmpty ? data[0] : null;
    if (segments is! List) throw const FormatException('Bad translation reply');
    final out = StringBuffer();
    for (final seg in segments) {
      if (seg is List && seg.isNotEmpty && seg[0] is String) out.write(seg[0]);
    }
    return out.toString().replaceAll('\r\n', '\n').trim();
  }
}

/// Where a translated field stands.
enum AutoTranslateStatus {
  /// Empty, waiting for Italian text.
  waiting,
  translating,

  /// Filled by the machine; still follows the Italian text.
  auto,

  /// Changed by the admin; never overwritten unless they ask.
  edited,
  failed,
}

/// Keeps the English and Bangla fields in step with the Italian one.
///
/// Typing Italian translates (after a short pause) into every target the
/// admin has not edited. Once the admin types in a target it is theirs:
/// it stops following the Italian until they tap "Translate again".
/// Existing (non-empty) translations count as edited, so opening an old item
/// never overwrites careful manual work.
class AutoTranslateGroup extends ChangeNotifier {
  AutoTranslateGroup({
    required this.italian,
    required TextEditingController english,
    required TextEditingController bangla,
  }) : _targets = {'en': english, 'bn': bangla} {
    for (final entry in _targets.entries) {
      _status[entry.key] = entry.value.text.trim().isEmpty
          ? AutoTranslateStatus.waiting
          : AutoTranslateStatus.edited;
      final lang = entry.key;
      _lastTarget[lang] = entry.value.text;
      void listener() => _onTargetChanged(lang);
      _targetListeners[lang] = listener;
      entry.value.addListener(listener);
    }
    _lastItalian = italian.text;
    italian.addListener(_onItalianChanged);
  }

  final TextEditingController italian;
  final Map<String, TextEditingController> _targets;
  final Map<String, AutoTranslateStatus> _status = {};
  final Map<String, VoidCallback> _targetListeners = {};
  final Map<String, int> _requestIds = {'en': 0, 'bn': 0};
  final Map<String, Future<void>> _inFlight = {};
  final Set<String> _writing = {};
  final Map<String, String> _lastTarget = {};
  Timer? _debounce;
  String _lastItalian = '';
  bool _disposed = false;

  AutoTranslateStatus statusOf(String lang) => _status[lang]!;

  bool get hasItalian => italian.text.trim().isNotEmpty;

  void _onItalianChanged() {
    // Selection/composing changes fire the listener too; only text matters.
    if (italian.text == _lastItalian) return;
    _lastItalian = italian.text;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 900), _translateFollowing);
  }

  void _onTargetChanged(String lang) {
    final text = _targets[lang]!.text;
    // Taps and cursor moves fire the listener too; only text edits count.
    if (_writing.contains(lang) || text == _lastTarget[lang]) return;
    _lastTarget[lang] = text;
    final empty = text.trim().isEmpty;
    // A cleared field goes back to following the Italian text.
    final next = empty ? AutoTranslateStatus.waiting : AutoTranslateStatus.edited;
    if (_status[lang] != next) {
      _requestIds[lang] = _requestIds[lang]! + 1; // drop pending result
      _status[lang] = next;
      notifyListeners();
    }
  }

  void _translateFollowing() {
    for (final lang in _targets.keys) {
      if (_status[lang] != AutoTranslateStatus.edited) _translate(lang);
    }
  }

  /// Translate [lang] now, even if the admin edited it.
  void retranslate(String lang) => _translate(lang);

  void _translate(String lang) {
    final source = italian.text;
    final id = _requestIds[lang] = _requestIds[lang]! + 1;

    if (source.trim().isEmpty) {
      if (_status[lang] == AutoTranslateStatus.auto) _write(lang, '');
      _status[lang] = AutoTranslateStatus.waiting;
      notifyListeners();
      return;
    }

    _status[lang] = AutoTranslateStatus.translating;
    notifyListeners();

    _inFlight[lang] = TranslationService.instance
        .translate(source, to: lang)
        .then((result) {
          if (_disposed || id != _requestIds[lang]) return;
          _write(lang, result);
          _status[lang] = AutoTranslateStatus.auto;
          notifyListeners();
        })
        .catchError((Object e) {
          debugPrint('Auto-translate $lang failed: $e');
          if (_disposed || id != _requestIds[lang]) return;
          _status[lang] = AutoTranslateStatus.failed;
          notifyListeners();
        });
  }

  void _write(String lang, String text) {
    _writing.add(lang);
    _lastTarget[lang] = text;
    _targets[lang]!.text = text;
    _writing.remove(lang);
  }

  /// Finishes any pending translation. Call before saving so a quick Save
  /// right after typing still stores the English and Bangla text.
  Future<void> settle() async {
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      _translateFollowing();
    }
    await Future.wait(_inFlight.values.map((f) => f.catchError((_) {})));
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    italian.removeListener(_onItalianChanged);
    for (final entry in _targetListeners.entries) {
      _targets[entry.key]!.removeListener(entry.value);
    }
    super.dispose();
  }
}

/// Line under the Italian field telling the admin the others fill in.
class AutoTranslateSourceHint extends StatelessWidget {
  const AutoTranslateSourceHint({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 4),
      child: Row(
        children: [
          Icon(Icons.translate_rounded, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.autoTranslateItalianHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Status line under an English/Bangla field, with "Translate again".
class AutoTranslateHint extends StatelessWidget {
  const AutoTranslateHint({super.key, required this.group, required this.lang});

  final AutoTranslateGroup group;

  /// 'en' or 'bn'.
  final String lang;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: group,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context)!;
        final theme = Theme.of(context);
        final muted = theme.colorScheme.onSurfaceVariant;
        final status = group.statusOf(lang);

        Widget leading;
        String text;
        Color color = muted;
        String? actionLabel;

        switch (status) {
          case AutoTranslateStatus.waiting:
            leading = Icon(Icons.translate_rounded, size: 16, color: muted);
            text = l10n.autoTranslateEmpty;
            if (group.hasItalian) actionLabel = l10n.autoTranslateNow;
          case AutoTranslateStatus.translating:
            leading = SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: muted),
            );
            text = l10n.autoTranslateTranslating;
          case AutoTranslateStatus.auto:
            color = theme.colorScheme.primary;
            leading = Icon(Icons.auto_awesome_rounded, size: 16, color: color);
            text = l10n.autoTranslateDone;
          case AutoTranslateStatus.edited:
            leading = Icon(Icons.edit_rounded, size: 16, color: muted);
            text = l10n.autoTranslateEdited;
            if (group.hasItalian) actionLabel = l10n.autoTranslateAgain;
          case AutoTranslateStatus.failed:
            color = theme.colorScheme.error;
            leading = Icon(Icons.error_outline_rounded, size: 16, color: color);
            text = l10n.autoTranslateFailed;
            actionLabel = l10n.autoTranslateRetry;
        }

        return Padding(
          padding: const EdgeInsets.only(top: 2, left: 4),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  text,
                  style: theme.textTheme.bodySmall?.copyWith(color: color),
                ),
              ),
              if (actionLabel != null)
                TextButton(
                  onPressed: () => group.retranslate(lang),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(actionLabel),
                )
              else
                const SizedBox(height: 40),
            ],
          ),
        );
      },
    );
  }
}
