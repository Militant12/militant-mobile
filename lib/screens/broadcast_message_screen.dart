import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/language_service.dart';
import '../utils/error_helper.dart';
import '../widgets/common/common.dart';

/// Nombre maximal de destinataires d'un même envoi.
const int kBroadcastMaxRecipients = 10;

/// Envoie un même texte à plusieurs amies et amis : chaque personne le reçoit dans sa
/// conversation privée, comme un message ordinaire.
class BroadcastMessageScreen extends StatefulWidget {
  const BroadcastMessageScreen({super.key, this.loadPeople, this.sendTo});

  /// Page de personnes (1, 2, ...) : sans recherche, amies, amis et personnes
  /// suivies ; avec une recherche, les résultats. Par défaut, l'API.
  final Future<List<Map<String, dynamic>>> Function(String query, int page)?
  loadPeople;

  /// Envoi d'un texte à une personne ; par défaut, l'API.
  final Future<void> Function(int userId, String text)? sendTo;

  @override
  State<BroadcastMessageScreen> createState() => _BroadcastMessageScreenState();
}

class _BroadcastMessageScreenState extends State<BroadcastMessageScreen> {
  final _controller = TextEditingController();
  final _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';
  final _scrollController = ScrollController();
  final List<Map<String, dynamic>> _friends = [];
  final Set<int> _selected = {};
  ApiService? _api;
  int _page = 1;
  bool _hasMore = true;
  bool _isLoading = true;
  bool _isSending = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
    _scrollController.addListener(_onScroll);
    _loadFriends();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200 &&
        !_isLoading &&
        _error == null &&
        _hasMore) {
      _loadFriends();
    }
  }

  Future<void> _loadFriends() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final query = _query;
      final page = await (widget.loadPeople ?? _loadPeopleFromApi)(
        query,
        _page,
      );
      if (!mounted || query != _query) return;
      setState(() {
        final known = _friends.map((u) => u['id']).toSet();
        _friends.addAll(page.where((u) => known.add(u['id'])));
        _page++;
        if (page.isEmpty) _hasMore = false;
      });
    } catch (e) {
      debugPrint('Erreur de chargement des amis : $e');
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
    _fillViewport();
  }

  /// Tant que la liste ne remplit pas l'écran, aucun défilement ne déclenche la
  /// page suivante : on la charge d'office.
  void _fillViewport() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isLoading || _error != null || !_hasMore) return;
      if (!_scrollController.hasClients ||
          _scrollController.position.maxScrollExtent <= 0) {
        _loadFriends();
      }
    });
  }

  Future<List<Map<String, dynamic>>> _loadPeopleFromApi(
    String query,
    int page,
  ) async {
    _api ??= await ApiService.getInstance();
    final List<dynamic> raw;
    if (query.isEmpty) {
      final friends = await _api!.getFriends(type: 'friends', page: page);
      final following = await _api!.getFollows(type: 'following', page: page);
      raw = [...(friends['friends'] ?? friends['data'] ?? []), ...following];
    } else {
      final found = await _api!.search(query, type: 'users', page: page);
      raw = found['items'] is List ? found['items'] as List : [];
    }
    final me = await _api!.getCurrentUserId();
    return raw
        .whereType<Map>()
        .map((user) => Map<String, dynamic>.from(user))
        .where((user) => user['id'] is int && user['id'] != me)
        .toList();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final query = value.trim();
      if (query == _query) return;
      setState(() {
        _query = query;
        _friends.clear();
        _page = 1;
        _hasMore = true;
        _error = null;
      });
      _loadFriends();
    });
  }

  Future<void> _sendToApi(int userId, String text) async {
    _api ??= await ApiService.getInstance();
    await _api!.sendMessage(userId, text);
  }

  bool get _canSend =>
      !_isSending && _selected.isNotEmpty && _controller.text.trim().isNotEmpty;

  void _toggle(int id, bool? checked) {
    final lang = LanguageService.instance;
    if (checked == true && _selected.length >= kBroadcastMaxRecipients) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lang
                .translate('broadcast_limit')
                .replaceAll('{max}', '$kBroadcastMaxRecipients'),
          ),
        ),
      );
      return;
    }
    setState(() => checked == true ? _selected.add(id) : _selected.remove(id));
  }

  Future<void> _send() async {
    final lang = LanguageService.instance;
    final text = _controller.text.trim();
    final recipients = _selected.toList();
    setState(() => _isSending = true);

    final failed = <int>[];
    Object? lastError;
    for (var i = 0; i < recipients.length; i++) {
      final id = recipients[i];
      try {
        await (widget.sendTo ?? _sendToApi)(id, text);
      } catch (e) {
        debugPrint('Envoi à $id impossible : $e');
        failed.add(id);
        lastError = e;
        if (isRateLimitError(e)) {
          // Trop de requêtes : on s'arrête, les personnes restantes restent cochées.
          failed.addAll(recipients.skip(i + 1));
          break;
        }
      }
      if (i < recipients.length - 1) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    if (!mounted) return;
    setState(() {
      _isSending = false;
      _selected
        ..clear()
        ..addAll(failed);
    });

    if (failed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lang
                .translate('broadcast_sent')
                .replaceAll('{count}', '${recipients.length}'),
          ),
        ),
      );
      Navigator.pop(context, true);
      return;
    }
    final reason = lastError == null
        ? ''
        : ' ${getFriendlyErrorMessage(lastError, lang)}';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          lang
                  .translate('broadcast_partial')
                  .replaceAll('{sent}', '${recipients.length - failed.length}')
                  .replaceAll('{failed}', '${failed.length}') +
              reason,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = LanguageService.instance;
    final theme = Theme.of(context);

    return PopScope(
      canPop: !_isSending,
      child: Scaffold(
        appBar: AppBar(title: Text(lang.translate('broadcast_title'))),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _controller,
                enabled: !_isSending,
                minLines: 2,
                maxLines: 5,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: lang.translate('broadcast_message_label'),
                  helperText: lang.translate('broadcast_info'),
                  helperMaxLines: 3,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: TextField(
                controller: _searchController,
                enabled: !_isSending,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: lang.translate('broadcast_search_hint'),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      lang.translate('broadcast_recipients'),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      '${_selected.length} / $kBroadcastMaxRecipients',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildFriends(lang)),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _canSend ? _send : null,
                    child: _isSending
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              semanticsLabel: '...',
                            ),
                          )
                        : Text(
                            lang
                                .translate('broadcast_send')
                                .replaceAll('{count}', '${_selected.length}'),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFriends(LanguageService lang) {
    if (_friends.isEmpty && _isLoading) {
      return const Center(child: AppLoader(size: 28));
    }
    if (_friends.isEmpty && _error != null) {
      return Center(
        child: TextButton.icon(
          onPressed: _loadFriends,
          icon: const Icon(Icons.refresh),
          label: Text(lang.translate('retry')),
        ),
      );
    }
    if (_friends.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            lang.translate('broadcast_no_friends'),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scrollController,
      itemCount: _friends.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _friends.length) {
          if (_error != null) {
            return TextButton.icon(
              onPressed: _loadFriends,
              icon: const Icon(Icons.refresh),
              label: Text(LanguageService.instance.translate('retry')),
            );
          }
          return const Padding(
            padding: EdgeInsets.all(16),
            child: AppLoader(size: 28),
          );
        }
        final user = _friends[index];
        final id = user['id'] as int;
        return CheckboxListTile(
          value: _selected.contains(id),
          onChanged: _isSending ? null : (checked) => _toggle(id, checked),
          controlAffinity: ListTileControlAffinity.trailing,
          secondary: AppAvatar(
            url: _api?.getImageUrl(user['avatar']),
            semanticLabel: user['username']?.toString(),
          ),
          title: Text(
            user['username']?.toString() ?? lang.translate('user'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
      },
    );
  }
}
