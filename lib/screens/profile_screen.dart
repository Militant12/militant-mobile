import 'package:flutter/material.dart';
import '../widgets/common/common.dart';
import '../theme/theme_context.dart';
import 'package:flutter/services.dart';
import '../services/account_switcher_service.dart';
import '../services/api_service.dart';
import '../services/incoming_call_service.dart';
import '../services/message_notification_service.dart';
import '../models/post.dart';
import '../widgets/post_card.dart';
import '../widgets/profile_stories.dart';
import '../widgets/militant_badge.dart';
import '../widgets/technician_badge.dart';
import '../widgets/status_picker.dart';
import '../widgets/fediverse_social_icon.dart';
import '../services/user_status_service.dart';
import 'home_screen.dart';
import 'login_screen.dart';
import 'edit_profile_screen.dart';
import 'bookmarks_screen.dart';
import 'settings_screen.dart';
import 'users_list_screen.dart';
import 'friends_screen.dart';
import '../services/language_service.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../widgets/linkable_text.dart';
import 'chat_screen.dart';
import '../utils/error_helper.dart';
import '../utils/date_formatter.dart';
import '../theme/app_tokens.dart';

class ProfileScreen extends StatefulWidget {
  final int? userId;
  const ProfileScreen({super.key, this.userId});

  @override
  State<ProfileScreen> createState() => ProfileScreenState();
}

class ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _profile;
  final List<Post> _posts = [];
  bool _isLoading = true;
  bool _isLoadingPosts = false;
  bool _isLoadingMorePosts = false;
  bool _hasMorePosts = true;
  bool _hasPostsError = false;
  int _postsPage = 1;
  final ScrollController _scrollController = ScrollController();
  late TabController _tabController;
  int _selectedTab = 0;
  bool _isFollowing = false;
  bool _isMe = false;
  bool _isFriend = false;
  int? _sentRequestId;
  int? _receivedRequestId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      _safeSetState(() => _selectedTab = _tabController.index);
    });
    _scrollController.addListener(_onScroll);
    _loadProfile();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;
    if (maxScroll - currentScroll <= 350) {
      final targetUserId = widget.userId ?? _profile?['id'] ?? _profile?['user_id'];
      if (targetUserId != null) {
        _loadMoreUserPosts(targetUserId);
      }
    }
  }

  String? _avatarUrl;
  Object? _loadError;

  void _safeSetState(VoidCallback fn) {
    if (mounted) {
      setState(fn);
    }
  }

  // Public method to refresh profile from outside
  void refreshProfile() {
    if (mounted) {
      _loadProfile();
    }
  }

  Future<void> _reloadProfileIfMounted() async {
    if (!mounted) return;
    await _loadProfile();
    _safeSetState(() {});
  }

  Future<void> _loadProfile() async {
    _safeSetState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final api = await ApiService.getInstance();
      final myProfile = await api.getProfile();

      final profile = await api.getProfile(userId: widget.userId);

      _safeSetState(() {
        _profile = profile;
        _isMe = widget.userId == null || widget.userId == myProfile['id'];
        _isFollowing =
            profile['is_following'] == 1 || profile['is_following'] == true;
        _isFriend = profile['is_friend'] == 1 || profile['is_friend'] == true;
        _sentRequestId = profile['sent_request_id'];
        _receivedRequestId = profile['received_request_id'];
        // Add timestamp to force image reload and bypass cache
        final avatarUrl = api.getImageUrl(profile['avatar']);
        _avatarUrl = avatarUrl != null
            ? '$avatarUrl?t=${DateTime.now().millisecondsSinceEpoch}'
            : null;
      });

      // Load posts if allowed
      final isPrivate =
          profile['is_private'] == 1 || profile['is_private'] == true;
      if (!isPrivate || _isMe || _isFollowing) {
        _loadUserPosts(profile['id'] ?? profile['user_id']);
      }
    } catch (e) {
      debugPrint('Error loading profile: $e');
      _loadError = e;
      // Ne pas afficher de SnackBar intempestif en arrière-plan
    } finally {
      _safeSetState(() => _isLoading = false);
    }
  }

  Future<void> _loadUserPosts(int userId) async {
    _safeSetState(() {
      _isLoadingPosts = true;
      _hasPostsError = false;
      _postsPage = 1;
      _hasMorePosts = true;
    });
    try {
      final api = await ApiService.getInstance();
      final postsData = await api.getUserPosts(userId, page: 1);

      if (!mounted) return;
      _safeSetState(() {
        _posts.clear();
        _posts.addAll(postsData.map((p) => Post.fromJson(p)).toList());
        if (postsData.length < 20) {
          _hasMorePosts = false;
        }
        _isLoadingPosts = false;
      });
    } catch (e) {
      debugPrint('Error loading user posts: $e');
      if (!mounted) return;
      _safeSetState(() {
        _isLoadingPosts = false;
        if (_posts.isEmpty) {
          _hasPostsError = true;
        }
      });
    }
  }

  Future<void> _loadMoreUserPosts(int userId) async {
    if (_isLoadingPosts || _isLoadingMorePosts || !_hasMorePosts) return;

    _safeSetState(() => _isLoadingMorePosts = true);

    try {
      final api = await ApiService.getInstance();
      final nextPage = _postsPage + 1;
      final postsData = await api.getUserPosts(userId, page: nextPage);

      if (!mounted) return;
      _safeSetState(() {
        final newPosts = postsData.map((p) => Post.fromJson(p)).toList();
        final existingIds = _posts.map((p) => p.id).toSet();
        final uniquePosts =
            newPosts.where((p) => !existingIds.contains(p.id)).toList();

        _posts.addAll(uniquePosts);
        _postsPage = nextPage;
        if (postsData.length < 20 || uniquePosts.isEmpty) {
          _hasMorePosts = false;
        }
        _isLoadingMorePosts = false;
      });
    } catch (e) {
      debugPrint('Error loading more user posts: $e');
      if (!mounted) return;
      _safeSetState(() => _isLoadingMorePosts = false);
    }
  }

  Future<void> _sendFriendRequest() async {
    final lang = LanguageService.instance;
    if (_profile == null || _isMe) return;
    try {
      final api = await ApiService.getInstance();
      final result = await api.sendFriendRequest(
        widget.userId ?? _profile!['id'],
      );
      _safeSetState(() => _sentRequestId = result['request_id']);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(lang.translate('friend_request_sent'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(getFriendlyErrorMessage(e, lang)),
          ),
        );
      }
    }
  }

  Future<void> _acceptFriendRequest() async {
    final lang = LanguageService.instance;
    try {
      final api = await ApiService.getInstance();
      if (_receivedRequestId != null) {
        await api.handleFriendRequest(_receivedRequestId!, 'accept');
        _safeSetState(() {
          _isFriend = true;
          _receivedRequestId = null;
        });
        _loadProfile();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(getFriendlyErrorMessage(e, lang)),
          ),
        );
      }
    }
  }

  Future<void> _unfriend() async {
    final lang = LanguageService.instance;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          lang.translate('remove_from_friends'),
          style: TextStyle(color: context.colors.onSurface),
        ),
        content: Text(
          lang.translate('remove_friend_confirm'),
          style: TextStyle(color: context.colors.onSurface.withValues(alpha: 0.7)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              lang.translate('cancel'),
              style: TextStyle(color: context.colors.onSurface.withValues(alpha: 0.7)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              lang.translate('remove'),
              style: TextStyle(color: context.colors.primary),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        final api = await ApiService.getInstance();
        await api.unfriend(widget.userId ?? _profile!['id']);
        _safeSetState(() => _isFriend = false);
        _loadProfile();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(getFriendlyErrorMessage(e, lang)),
            ),
          );
        }
      }
    }
  }

  Future<void> _rejectFriendRequest() async {
    final lang = LanguageService.instance;
    try {
      final api = await ApiService.getInstance();
      if (_receivedRequestId != null) {
        await api.handleFriendRequest(_receivedRequestId!, 'reject');
        _safeSetState(() {
          _receivedRequestId = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(getFriendlyErrorMessage(e, lang)),
          ),
        );
      }
    }
  }

  Future<void> _toggleFollow() async {
    final lang = LanguageService.instance;
    if (_profile == null || _isMe) return;

    try {
      final api = await ApiService.getInstance();
      if (_isFollowing) {
        await api.unfollowUser(widget.userId ?? _profile!['id']);
        _safeSetState(() {
          _isFollowing = false;
          _profile!['followers_count'] =
              (_profile!['followers_count'] ?? 1) - 1;
        });
      } else {
        await api.followUser(widget.userId ?? _profile!['id']);
        _safeSetState(() {
          _isFollowing = true;
          _profile!['followers_count'] =
              (_profile!['followers_count'] ?? 0) + 1;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(getFriendlyErrorMessage(e, lang)),
          ),
        );
      }
    }
  }

  int? _parseUserId(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString());
  }

  int? _profileUserId(Map<String, dynamic> profile) {
    return _parseUserId(profile['id'] ?? profile['user_id']);
  }

  String? _profileString(Map<String, dynamic> profile, List<String> keys) {
    for (final key in keys) {
      final value = profile[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return null;
  }

  Future<void> _openHomeAfterAccountSwitch(ApiService api, int? userId) async {
    try {
      await api.initializePushService(userId: userId);
    } catch (_) {}

    try {
      await IncomingCallService.instance.initialize();
      await MessageNotificationService.instance.initialize();
    } catch (_) {}

    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
    );
  }

  Future<SavedAccount?> _saveCurrentAccountForSwitching() async {
    try {
      final api = await ApiService.getInstance();
      final token = api.token;
      if (token == null || token.trim().isEmpty) {
        return AccountSwitcherService.activeSessionSnapshot();
      }

      final profile = _profile ?? await api.getProfile();
      final userId = _profileUserId(profile) ?? await api.getCurrentUserId();
      final username =
          _profileString(profile, ['username', 'name']) ??
          LanguageService.instance.translate('profile_title');
      final avatarUrl = ApiService.resolveImageUrl(
        _profileString(profile, ['avatar_url', 'avatar']),
        baseUrl: api.baseUrl,
      );

      final account = SavedAccount(
        id: SavedAccount.buildId(api.baseUrl, userId, username),
        username: username,
        baseUrl: ApiService.normalizeBaseUrl(api.baseUrl),
        token: token,
        userId: userId,
        avatarUrl: avatarUrl,
        updatedAt: DateTime.now(),
      );
      await AccountSwitcherService.upsertAccount(account);

      return account;
    } catch (_) {
      return AccountSwitcherService.activeSessionSnapshot();
    }
  }

  Future<void> _activateSavedAccount(SavedAccount account) async {
    Navigator.pop(context);

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AppLoader(),
    );

    final previousAccount =
        await AccountSwitcherService.activeSessionSnapshot();

    try {
      await AccountSwitcherService.activateAccount(account);
      final api = await ApiService.getInstance();
      final profile = await api.getProfile();
      final userId = _profileUserId(profile) ?? account.userId;

      await AccountSwitcherService.saveAccount(
        baseUrl: account.baseUrl,
        token: account.token,
        username:
            _profileString(profile, ['username', 'name']) ?? account.username,
        userId: userId,
        avatarUrl: _profileString(profile, ['avatar_url', 'avatar']),
      );

      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      await _openHomeAfterAccountSwitch(api, userId);
    } catch (e) {
      if (previousAccount != null) {
        await AccountSwitcherService.activateAccount(previousAccount);
      }
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            LanguageService.instance.translate('saved_session_expired'),
          ),
        ),
      );
    }
  }

  Future<void> _openAddAccount(
    SavedAccount? previousAccount,
    BuildContext dialogContext,
  ) async {
    Navigator.of(dialogContext).pop();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LoginScreen(
          fallbackAccount: previousAccount,
          replaceStackOnAuth: true,
        ),
      ),
    );
    if (!mounted) return;
    await _loadProfile();
  }

  Future<void> _showAccountSwitcher() async {
    final lang = LanguageService.instance;
    final previousAccount = await _saveCurrentAccountForSwitching();
    final accounts = await AccountSwitcherService.loadAccounts();
    final currentAccountId = await AccountSwitcherService.currentAccountId();

    if (!mounted) return;

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final isDark = theme.brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: theme.scaffoldBackgroundColor,
          title: Text(
            lang.translate('switch_account'),
            style: TextStyle(color: theme.colorScheme.onSurface),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (accounts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      lang.translate('no_other_accounts'),
                      style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  )
                else
                  ...accounts.map((account) {
                    final isCurrent = account.id == currentAccountId;
                    return ListTile(
                      enabled: !isCurrent,
                      leading: AppAvatar(
                        url: account.avatarUrl,
                        name: account.displayName,
                      ),
                      title: Text(
                        account.displayName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isCurrent
                              ? (isDark ? Colors.white70 : Colors.black54)
                              : (context.colors.onSurface),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        isCurrent
                            ? lang.translate('current_account')
                            : account.baseUrl,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.tokens.textMuted,
                        ),
                      ),
                      trailing: isCurrent
                          ? Icon(Icons.check, color: context.colors.onPrimaryContainer)
                          : null,
                      onTap: isCurrent
                          ? null
                          : () => _activateSavedAccount(account),
                    );
                  }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(lang.translate('cancel')),
            ),
            ElevatedButton.icon(
              onPressed: () => _openAddAccount(previousAccount, dialogContext),
              icon: const Icon(Icons.person_add),
              label: Text(lang.translate('add_account')),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _logout() async {
    final lang = LanguageService.instance;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          lang.translate('logout_question'),
          style: TextStyle(color: context.colors.onSurface),
        ),
        content: Text(
          lang.translate('logout_confirm'),
          style: TextStyle(color: context.colors.onSurface.withValues(alpha: 0.7)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              lang.translate('cancel'),
              style: TextStyle(color: context.colors.onSurface.withValues(alpha: 0.7)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              lang.translate('logout'),
              style: TextStyle(color: context.colors.primary),
            ),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final api = await ApiService.getInstance();
      await api.clearToken();

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: const AppLoader(),
      );
    }

    if (_profile == null) {
      final theme = Theme.of(context);
      final lang = LanguageService.instance;
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(lang.translate('profile_title')),
          // Grand titre sur l'onglet Profil, titre standard sur le profil
          // d'une autre personne.
          titleTextStyle: widget.userId == null
              ? context.text.headlineMedium
              : null,
          centerTitle: widget.userId == null ? false : null,
        ),
        body: ErrorState(
          title: lang.translate('profile_load_error'),
          error: _loadError,
          onRetry: _loadProfile,
        ),
      );
    }

    final theme = Theme.of(context);
    final lang = LanguageService.instance;
    final textColor = theme.textTheme.bodyLarge?.color;
    final subtitleColor = theme.textTheme.bodyMedium?.color;

    final username = _profile?['username'] ?? lang.translate('user');

    // ... (avatar logic unchanged) ...

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(lang.translate('profile_title')),
        // Grand titre sur l'onglet Profil, titre standard sur le profil
        // d'une autre personne.
        titleTextStyle: widget.userId == null
            ? context.text.headlineMedium
            : null,
        centerTitle: widget.userId == null ? false : null,
        actions: [
          if (_isMe) ...[
            IconButton(
              tooltip: lang.translate('switch_account'),
              icon: Icon(Icons.switch_account, color: theme.iconTheme.color),
              onPressed: _showAccountSwitcher,
            ),
            IconButton(
              tooltip: LanguageService.instance.translate('logout'),
              icon: Icon(Icons.logout, color: theme.iconTheme.color),
              onPressed: _logout,
            ),
          ],
        ],
      ),
      body: ListView(
        controller: _scrollController,
        children: [
          // En-tête (unchanged until stats)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: theme.cardColor,
              border: Border(bottom: BorderSide(color: theme.dividerColor)),
            ),
            child: Column(
              children: [
                AppAvatar(url: _avatarUrl, semanticLabel: username, radius: 50),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      username,
                      style: TextStyle(
                        color: textColor,
                        fontSize: AppTokens.fontHeadlineSmall,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (_profile?['militant_badge'] != null) ...[
                      const SizedBox(width: 8),
                      MilitantBadge(
                        badgeId: _profile!['militant_badge'],
                        size: 28,
                      ),
                    ],
                    // Badge technicien
                    if (_profile?['is_militant_technician'] == true ||
                        _profile?['is_militant_technician'] == 1 ||
                        _profile?['is_militant_technician'] == '1') ...[
                      const SizedBox(width: 6),
                      const TechnicianBadge(size: 26),
                    ],
                    // Badge modérateur élu
                    if (_profile?['is_moderator'] == true ||
                        _profile?['is_moderator'] == 1 ||
                        _profile?['is_moderator'] == '1') ...[
                      const SizedBox(width: 6),
                      Tooltip(
                        message: LanguageService.instance.translate('post_elected_moderator'),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: context.colors.primaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(
                            Icons.shield,
                            size: 20,
                            color: context.colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                    if (_profile?['is_private'] == 1 ||
                        _profile?['is_private'] == true) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.lock,
                        size: 20,
                        color: context.colors.onPrimaryContainer,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_profile?['is_online'] == 1 ||
                        _profile?['is_online'] == true) ...[
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: context.tokens.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        lang.translate('online'),
                        style: TextStyle(
                          color: context.tokens.success,
                          fontSize: AppTokens.fontBodyMedium,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ] else if (_profile?['last_active'] != null) ...[
                      Text(
                        LanguageService.instance.translate('profile_last_active').replaceFirst(
                          '{time}',
                          DateFormatter.formatRelative(
                            DateFormatter.parseApiDate(_profile!['last_active']),
                          ),
                        ),
                        style: TextStyle(color: subtitleColor, fontSize: AppTokens.fontBodyMedium),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                // === STATUT PERSONNALISÉ ===
                if (_isMe)
                  ValueListenableBuilder<UserStatus>(
                    valueListenable: UserStatusService.instance,
                    builder: (context, status, _) => StatusChip(
                      status: status,
                      onTap: () async {
                        final api = await ApiService.getInstance();
                        if (context.mounted) {
                          await StatusPickerDialog.show(context, api);
                        }
                      },
                    ),
                  )
                else
                  UserStatusBadge(
                    statusEmoji: _profile?['status_emoji'] as String?,
                    statusText: _profile?['status_text'] as String?,
                  ),
                const SizedBox(height: 12),
                _buildSocialRow(),
                () {
                  final rawHandle = _profile?['fediverse_handle']?.toString();
                  var fediverseHandle = (rawHandle != null && rawHandle.isNotEmpty)
                      ? rawHandle
                      : (_profile?['username'] != null
                          ? '@${_profile!['username']}@militant.revlibertaire.com'
                          : null);
                  if (fediverseHandle == null || fediverseHandle.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  fediverseHandle = fediverseHandle
                      .replaceAll('@api.militant.revlibertaire.com', '@militant.revlibertaire.com')
                      .replaceAll('@api@militant.revlibertaire.com', '@militant.revlibertaire.com')
                      .replaceAll('@api.', '@')
                      .replaceAll('@api@', '@');
                  if (!fediverseHandle.startsWith('@')) {
                    fediverseHandle = '@$fediverseHandle';
                  }
                  final cleanHandle = fediverseHandle;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: cleanHandle));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(lang.translate('fediverse_copied')),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: theme.brightness == Brightness.dark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: theme.dividerColor.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                cleanHandle,
                                style: TextStyle(
                                  color: subtitleColor,
                                  fontSize: AppTokens.fontBodyMedium,
                                  fontWeight: FontWeight.w500,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.copy,
                              size: 14,
                              color: subtitleColor?.withValues(alpha: 0.7),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }(),
                if (_profile?['bio'] != null &&
                    _profile!['bio'].isNotEmpty) ...[
                  const SizedBox(height: 16),
                  LinkableText(
                    text: _profile!['bio'],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textColor?.withOpacity(0.7),
                      fontSize: AppTokens.fontBodyMedium,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Statistiques
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: theme.cardColor,
              border: Border(bottom: BorderSide(color: theme.dividerColor)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildStat(
                  lang.translate('posts'),
                  _profile?['posts_count']?.toString() ?? '0',
                ),
                _buildStat(
                  lang.translate('followers'),
                  _profile?['followers_count']?.toString() ?? '0',
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => UsersListScreen(
                          userId: widget.userId ?? _profile!['id'],
                          title: lang.translate('followers'),
                          type: 'followers',
                        ),
                      ),
                    );
                  },
                ),
                _buildStat(
                  lang.translate('following'),
                  _profile?['following_count']?.toString() ?? '0',
                  () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => UsersListScreen(
                          userId: widget.userId ?? _profile!['id'],
                          title: lang.translate('following'),
                          type: 'following',
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          // Options (Only if Me)
          if (_isMe) ...[
            _buildOption(
              icon: Icons.edit,
              title: lang.translate('edit_profile_title'),
              onTap: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                );
                if (result == true && mounted) {
                  await _reloadProfileIfMounted();
                }
              },
            ),
            _buildOption(
              icon: Icons.settings,
              title: lang.translate('settings_title'),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
                // Refresh profile after returning from settings
                if (mounted) {
                  await _reloadProfileIfMounted();
                }
              },
            ),
            _buildOption(
              icon: Icons.people,
              title: lang.translate('friends_title'),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        FriendsScreen(userId: widget.userId ?? _profile!['id']),
                  ),
                );
              },
            ),
            _buildOption(
              icon: Icons.bookmark,
              title: lang.translate('saved_posts_title'),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BookmarksScreen()),
                );
              },
            ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  if (_isFriend)
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _unfriend,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.colors.surfaceContainerHigh,
                              minimumSize: const Size(double.infinity, 45),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.check,
                                  size: 20,
                                  color: theme.iconTheme.color,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  lang.translate('friends'),
                                  style: TextStyle(color: textColor),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                    userId: widget.userId ?? _profile!['id'],
                                    username: _profile!['username'],
                                    avatar: _profile!['avatar'],
                                  ),
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.colors.primary,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(double.infinity, 45),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.message,
                                  size: 20,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  lang.translate('message'),
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  else if (_sentRequestId != null)
                    ElevatedButton(
                      onPressed: null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.surfaceContainerHigh,
                        minimumSize: const Size(double.infinity, 45),
                      ),
                      child: Text(lang.translate('friend_request_sent')),
                    )
                  else if (_receivedRequestId != null)
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _acceptFriendRequest,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.colors.primary,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(double.infinity, 45),
                            ),
                            child: Text(lang.translate('accept')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _rejectFriendRequest,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: context.colors.surfaceContainerHigh,
                              minimumSize: const Size(double.infinity, 45),
                            ),
                            child: Text(
                              lang.translate('decline'),
                              style: TextStyle(color: textColor),
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    ElevatedButton(
                      onPressed: _sendFriendRequest,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 45),
                      ),
                      child: Text(lang.translate('add_friend')),
                    ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: _toggleFollow,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isFollowing
                          ? (context.colors.surfaceContainerHigh)
                          : Colors.transparent,
                      side: _isFollowing
                          ? null
                          : BorderSide(color: context.colors.primary),
                      minimumSize: const Size(double.infinity, 40),
                    ),
                    child: Text(
                      _isFollowing
                          ? lang.translate('following_status')
                          : lang.translate('follow'),
                      style: TextStyle(
                        color: _isFollowing
                            ? textColor
                            : context.colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Check for Private access
          if ((_profile?['is_private'] == 1 ||
                  _profile?['is_private'] == true) &&
              !_isMe &&
              !_isFollowing &&
              !_isFriend) ...[
            Padding(
              padding: const EdgeInsets.all(48),
              child: Column(
                children: [
                  Icon(Icons.lock_outline, size: 64, color: context.tokens.textMuted),
                  const SizedBox(height: 16),
                  Text(
                    lang.translate('private_account_title'),
                    style: TextStyle(
                      color: textColor,
                      fontSize: AppTokens.fontBodyLarge,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    lang.translate('private_account_subtitle'),
                    style: TextStyle(color: subtitleColor),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ] else ...[
            // Stories
            if (_profile != null)
              ProfileStories(
                userId: _profile!['id'] ?? _profile!['user_id'],
                isMe: _isMe,
              ),

            // Onglets
            Container(
              color: theme.cardColor,
              child: TabBar(
                controller: _tabController,
                indicatorColor: context.colors.primary,
                labelColor: context.colors.onPrimaryContainer,
                unselectedLabelColor: subtitleColor,
                tabs: [
                  Tab(text: '${lang.translate('posts')} (${_posts.length})'),
                  Tab(text: lang.translate('media')),
                ],
              ),
            ),

            // Render Selected Tab Content
            if (_selectedTab == 0) ...[
              // Posts
              if (_isLoadingPosts)
                const SkeletonPulse(
                  child: Column(
                    children: [PostCardSkeleton(), PostCardSkeleton()],
                  ),
                )
              else if (_hasPostsError && _posts.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.wifi_off_outlined,
                            color: subtitleColor, size: 36),
                        const SizedBox(height: 12),
                        Text(
                          LanguageService.instance.translate('profile_posts_error'),
                          style: TextStyle(color: subtitleColor),
                        ),
                        const SizedBox(height: 12),
                        TextButton.icon(
                          onPressed: () {
                            final uid = widget.userId ??
                                _profile?['id'] ??
                                _profile?['user_id'];
                            if (uid != null) {
                              _loadUserPosts(uid);
                            }
                          },
                          icon: Icon(Icons.refresh,
                              size: 18, color: context.colors.onPrimaryContainer),
                          label: Text(
                            LanguageService.instance.translate('retry'),
                            style: TextStyle(color: context.colors.onPrimaryContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (_posts.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      lang.translate('no_posts'),
                      style: TextStyle(color: subtitleColor),
                    ),
                  ),
                )
              else ...[
                ...List.generate(_posts.length, (index) {
                  return PostCard(
                    post: _posts[index],
                    onDeleted: () {
                      _safeSetState(() => _posts.removeAt(index));
                    },
                  );
                }),
                if (_isLoadingMorePosts)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: context.colors.primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ] else ...[
              // Médias content
              if (_isLoadingPosts)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: AppLoader(),
                )
              else
                _buildMediaGrid(),
            ],
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Widget _buildMediaGrid() {
    final theme = Theme.of(context);
    final lang = LanguageService.instance;
    final postsWithMedia = _posts.where((p) => p.mediaUrls.isNotEmpty).toList();

    if (postsWithMedia.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.photo_library, size: 64, color: theme.disabledColor),
              const SizedBox(height: 16),
              Text(
                lang.translate('no_media'),
                style: TextStyle(color: theme.disabledColor),
              ),
            ],
          ),
        ),
      );
    }

    return FutureBuilder<ApiService>(
      future: ApiService.getInstance(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const AppLoader();
        final api = snapshot.data!;

        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 2,
            mainAxisSpacing: 2,
          ),
          itemCount: postsWithMedia.length,
          itemBuilder: (context, index) {
            final post = postsWithMedia[index];
            final rawMedia = post.mediaUrls.isNotEmpty
                ? post.mediaUrls[0]
                : null;
            final imageUrl = rawMedia != null
                ? api.getImageUrl(rawMedia)
                : null;

            final isVideo =
                rawMedia != null &&
                (rawMedia.endsWith('.mp4') ||
                    rawMedia.endsWith('.webm') ||
                    rawMedia.endsWith('.mov') ||
                    rawMedia.endsWith('.avi'));

            return GestureDetector(
              onTap: () {
                // TODO: Navigate to post detail
              },
              child: Container(
                color: theme.cardColor,
                child: imageUrl != null
                    ? isVideo
                          ? Center(
                              child: Icon(
                                Icons.play_circle_outline,
                                color: context.colors.onPrimaryContainer,
                                size: 40,
                              ),
                            )
                          : Image(
                              image: CachedNetworkImageProvider(imageUrl),
                              fit: BoxFit.cover,
                              loadingBuilder:
                                  (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return Center(
                                      child: CircularProgressIndicator(
                                        color: context.colors.primary,
                                        strokeWidth: 2,
                                      ),
                                    );
                                  },
                              errorBuilder: (context, error, stackTrace) {
                                return Icon(
                                  Icons.broken_image,
                                  color: theme.disabledColor,
                                );
                              },
                            )
                    : Icon(Icons.image, color: theme.disabledColor),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSocialRow() {
    final lang = LanguageService.instance;
    if (_profile == null) return const SizedBox.shrink();

    final socials = [
      {'key': 'website', 'icon': Icons.link, 'url': '\$value'},
      {
        'key': 'mastodon',
        'icon': Icons.public,
        'url': 'https://\$value',
        'fediverse': true,
      },
      {
        'key': 'pixelfed',
        'icon': Icons.photo_camera_outlined,
        'url': 'https://\$value',
        'fediverse': true,
      },
      {
        'key': 'loops',
        'icon': Icons.loop,
        'url': 'https://\$value',
        'fediverse': true,
      },
      {
        'key': 'misskey',
        'icon': Icons.auto_awesome,
        'url': 'https://\$value',
        'fediverse': true,
      },
      {
        'key': 'lemmy',
        'icon': Icons.forum_outlined,
        'url': 'https://\$value',
        'fediverse': true,
      },
      {
        'key': 'friendica',
        'icon': Icons.groups_outlined,
        'url': 'https://\$value',
        'fediverse': true,
      },
      {
        'key': 'bluesky',
        'icon': Icons.cloud,
        'url': 'https://bsky.app/profile/\$value',
      },
      {
        'key': 'twitter',
        'icon': Icons.chat_bubble_outline,
        'url': 'https://twitter.com/\$value',
      },
      {
        'key': 'instagram',
        'icon': Icons.camera_alt_outlined,
        'url': 'https://instagram.com/\$value',
      },
      {
        'key': 'facebook',
        'icon': Icons.facebook,
        'url': 'https://facebook.com/\$value',
      },
      {
        'key': 'tiktok',
        'icon': Icons.music_note,
        'url': 'https://tiktok.com/@\$value',
      },
    ];

    List<Widget> icons = [];
    for (var social in socials) {
      final value = _profile![social['key'] as String];
      if (value != null && value.toString().trim().isNotEmpty) {
        final rawValue = value.toString().trim();
        final socialKey = social['key'] as String;
        icons.add(
          IconButton(
            tooltip: socialKey == 'website'
                ? LanguageService.instance.translate('website_label')
                : socialKey[0].toUpperCase() + socialKey.substring(1),
            icon: FediverseSocialIcons.networks.containsKey(socialKey)
                ? FediverseSocialIcons.buildIcon(socialKey, size: 22)
                : Icon(social['icon'] as IconData, size: 24),
            color: context.colors.onPrimaryContainer,
            onPressed: () async {
              try {
                final urlTemplate = social['url'] as String;
                final hostRegex = RegExp(
                  r'^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$',
                );
                String? urlString;
                if (rawValue.startsWith('https://') ||
                    (socialKey == 'website' && rawValue.startsWith('http://'))) {
                  urlString = rawValue;
                } else if (social['fediverse'] == true) {
                  final cleaned = rawValue.startsWith('@')
                      ? rawValue.substring(1)
                      : rawValue;
                  final parts = cleaned.split('@');
                  final meta = FediverseSocialIcons.networks[socialKey];
                  String? userRaw;
                  String? hostPart;
                  if (parts.length == 2 &&
                      parts[0].isNotEmpty &&
                      hostRegex.hasMatch(parts[1])) {
                    userRaw = parts[0];
                    hostPart = parts[1];
                  } else if (parts.length == 1 &&
                      parts[0].isNotEmpty &&
                      meta != null) {
                    userRaw = parts[0];
                    hostPart = meta.defaultHost;
                  }
                  if (userRaw != null && hostPart != null) {
                    final userPart = Uri.encodeComponent(userRaw);
                    final path = meta != null
                        ? meta.pathTemplate.replaceAll('{user}', userPart)
                        : '/@$userPart';
                    urlString = 'https://$hostPart$path';
                  }
                } else if (socialKey == 'website') {
                  urlString = 'https://$rawValue';
                } else {
                  final cleanHandle = rawValue.startsWith('@')
                      ? rawValue.substring(1)
                      : rawValue;
                  urlString = urlTemplate.replaceAll(
                    '\$value',
                    Uri.encodeComponent(cleanHandle),
                  );
                }
                final url = urlString != null ? Uri.tryParse(urlString) : null;
                if (url != null &&
                    url.hasAuthority &&
                    url.host.isNotEmpty &&
                    (url.scheme == 'https' ||
                        (socialKey == 'website' && url.scheme == 'http')) &&
                    await canLaunchUrl(url)) {
                  await launchUrl(url, mode: LaunchMode.externalApplication);
                } else {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${lang.translate('cannot_open_link')}: $urlString',
                        ),
                      ),
                    );
                  }
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(getFriendlyErrorMessage(e, lang)),
                    ),
                  );
                }
              }
            },
          ),
        );
      }
    }

    if (icons.isEmpty) return const SizedBox.shrink();

    return Wrap(alignment: WrapAlignment.center, spacing: 8, children: icons);
  }

  Widget _buildStat(String label, String value, [VoidCallback? onTap]) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: theme.textTheme.bodyLarge?.color,
              fontSize: AppTokens.fontTitleLarge,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: theme.textTheme.bodyMedium?.color,
              fontSize: AppTokens.fontBodyMedium,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOption({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: theme.dividerColor)),
        ),
        child: Row(
          children: [
            Icon(icon, color: context.colors.onPrimaryContainer),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: theme.textTheme.bodyLarge?.color,
                  fontSize: AppTokens.fontBodyLarge,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: theme.iconTheme.color?.withOpacity(0.5),
            ),
          ],
        ),
      ),
    );
  }
}
