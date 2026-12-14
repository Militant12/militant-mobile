import 'dart:async';

import 'package:flutter/material.dart';

import '../services/language_service.dart';
import '../utils/date_formatter.dart';
import '../utils/message_search.dart';

/// Charge une page de l'historique, du plus récent au plus ancien.
typedef MessagePageLoader = Future<List<dynamic>> Function(int page);

const int conversationSearchPageSize = 100;
const int _pagesPerBatch = 5;
const int _contextRadius = 5;
const int _minimumQueryLength = 2;

class ConversationSearchScreen extends StatefulWidget {
  final MessagePageLoader loadPage;

  /// Durée de vie des messages de la conversation, 0 s'ils sont conservés.
  final int autoDeleteMinutes;

  /// Horloge, remplaçable dans les tests.
  final DateTime Function() now;

  const ConversationSearchScreen({
    super.key,
    required this.loadPage,
    this.autoDeleteMinutes = 0,
    this.now = DateTime.now,
  });

  @override
  State<ConversationSearchScreen> createState() =>
      _ConversationSearchScreenState();
}

class _ConversationSearchScreenState extends State<ConversationSearchScreen> {
  final List<dynamic> _messages = [];
  final Set<String> _knownIds = {};
  Timer? _debounce;
  Timer? _expiryTimer;
  final _clockTick = ValueNotifier<int>(0);
  String _query = '';
  int _nextPage = 1;
  bool _isLoading = false;
  bool _exhausted = false;
  bool _failed = false;

  String _t(String key) => LanguageService.instance.translate(key);

  @override
  void initState() {
    super.initState();
    if (widget.autoDeleteMinutes <= 0) return;
    _expiryTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _clockTick.value++;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    _clockTick.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final query = value.trim();
      setState(() => _query = query.length < _minimumQueryLength ? '' : query);
      if (_query.isNotEmpty && _messages.isEmpty) _loadBatch();
    });
  }

  Future<void> _loadBatch() async {
    if (_isLoading || _exhausted) return;
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    try {
      for (var i = 0; i < _pagesPerBatch && !_exhausted; i++) {
        final page = await widget.loadPage(_nextPage);
        if (!mounted) return;
        setState(() => _appendPage(page));
      }
    } catch (error) {
      // Le texte de l'erreur peut citer des messages : seul son type est noté.
      debugPrint(
        'Recherche dans la conversation, page $_nextPage : ${error.runtimeType}',
      );
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _appendPage(List<dynamic> page) {
    var added = 0;
    for (final message in page) {
      // Un message reçu pendant la lecture décale les pages : pas de doublon.
      if (message is Map && _knownIds.add('${message['id']}')) {
        _messages.add(message);
        added++;
      }
    }
    _messages.sort(compareNewestFirst);
    _nextPage++;
    if (page.length < conversationSearchPageSize || added == 0) {
      _exhausted = true;
    }
  }

  /// Les messages éphémères échus disparaissent aussi de la recherche.
  bool _isAlive(dynamic message) {
    if (widget.autoDeleteMinutes <= 0) return true;
    final limit = widget.now().subtract(
      Duration(minutes: widget.autoDeleteMinutes),
    );
    return DateFormatter.parseApiDate(message['created_at']).isAfter(limit);
  }

  List<dynamic> get _alive => _messages.where(_isAlive).toList();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: _t('search_in_conversation'),
            border: InputBorder.none,
          ),
          onChanged: _onQueryChanged,
        ),
      ),
      body: _query.isEmpty
          ? Center(child: Text(_t('search_type_to_search')))
          : _buildResults(),
    );
  }

  Widget _buildResults() {
    final results = searchMessages(_alive, _query);
    return Column(
      children: [
        if (_isLoading) const LinearProgressIndicator(),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            _t(
              'search_scanned_count',
            ).replaceAll('{count}', '${_messages.length}'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: results.length + 1,
            itemBuilder: (context, index) => index < results.length
                ? _buildResult(results[index])
                : _buildFooter(results.isEmpty),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter(bool nothingFound) {
    if (_isLoading) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          if (_failed) Text(_t('search_failed')),
          if (nothingFound && !_failed) Text(_t('no_results')),
          if (!_exhausted)
            TextButton(
              onPressed: _loadBatch,
              child: Text(_t(_failed ? 'retry' : 'search_older')),
            ),
        ],
      ),
    );
  }

  Widget _buildResult(dynamic message) {
    final excerpt = searchExcerpt(messageText(message), _query);
    return ListTile(
      title: Text(_heading(message)),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: excerpt.text.substring(0, excerpt.start)),
            TextSpan(
              text: excerpt.text.substring(excerpt.start, excerpt.end),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            TextSpan(text: excerpt.text.substring(excerpt.end)),
          ],
        ),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _openContext(message),
    );
  }

  String _heading(dynamic message) {
    final author = '${message['sender_username'] ?? message['username'] ?? ''}';
    final date = DateFormatter.parseApiDate(message['created_at']);
    String two(int value) => value.toString().padLeft(2, '0');
    return '$author  ${two(date.day)}/${two(date.month)}/${date.year} '
        '${two(date.hour)}:${two(date.minute)}';
  }

  void _openContext(dynamic target) {
    final messages = _alive.where(isVisibleMessage).toList();
    final index = messages.indexOf(target);
    if (index < 0) {
      setState(() {});
      return;
    }
    final newest = (index - _contextRadius).clamp(0, messages.length);
    final oldest = (index + _contextRadius + 1).clamp(0, messages.length);
    final around = messages.sublist(newest, oldest).reversed.toList();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(_t('search_message_context'))),
          body: ValueListenableBuilder<int>(
            valueListenable: _clockTick,
            builder: (context, _, _) => ListView(
              children: [
                for (final message in around.where(_isAlive))
                  ListTile(
                    selected: identical(message, target),
                    selectedTileColor: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.12),
                    title: Text(_heading(message)),
                    subtitle: messageText(message).trim().isEmpty
                        ? Text('[${_t('search_attachment')}]')
                        : SelectableText(messageText(message)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
