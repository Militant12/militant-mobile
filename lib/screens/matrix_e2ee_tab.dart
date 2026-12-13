import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart' as mx;

import '../services/language_service.dart';
import '../services/matrix_messaging_service.dart';
import '../theme/theme_context.dart';
import '../utils/error_helper.dart';
import '../widgets/audio_recorder_widget.dart';

class MatrixE2eeTab extends StatefulWidget {
  const MatrixE2eeTab({super.key});

  @override
  State<MatrixE2eeTab> createState() => _MatrixE2eeTabState();
}

class _MatrixE2eeTabState extends State<MatrixE2eeTab> {
  final _service = MatrixMessagingService.instance;

  @override
  void initState() {
    super.initState();
    if (kMatrixE2eeEnabled) {
      _service.addListener(_onServiceChanged);
      _service.ensureConnected();
    }
  }

  @override
  void dispose() {
    if (kMatrixE2eeEnabled) {
      _service.removeListener(_onServiceChanged);
    }
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _showCreateRoomDialog() async {
    final lang = LanguageService.instance;
    final nameCtrl = TextEditingController();
    final mxidCtrl = TextEditingController();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(lang.translate('matrix_e2ee_new_room')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: lang.translate('matrix_e2ee_room_name'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: mxidCtrl,
              decoration: InputDecoration(
                labelText: lang.translate('matrix_e2ee_invite_mxid'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(lang.translate('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(lang.translate('matrix_e2ee_create')),
          ),
        ],
      ),
    );

    if (created == true && nameCtrl.text.trim().isNotEmpty) {
      final invite = mxidCtrl.text.trim();
      try {
        await _service.createEncryptedRoom(
          name: nameCtrl.text.trim(),
          inviteMatrixUserIds: invite.isNotEmpty ? [invite] : const [],
        );
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(getFriendlyErrorMessage(e, lang))),
          );
        }
      }
    }
    nameCtrl.dispose();
    mxidCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = LanguageService.instance;
    final colors = context.colors;

    switch (_service.state) {
      case MatrixConnectionState.disconnected:
      case MatrixConnectionState.connecting:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              Text(lang.translate('matrix_e2ee_connecting')),
            ],
          ),
        );
      case MatrixConnectionState.unconfigured:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              lang.translate('matrix_e2ee_unconfigured'),
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ),
        );
      case MatrixConnectionState.revoked:
      case MatrixConnectionState.error:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _service.errorMessage ?? lang.translate('error'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _service.ensureConnected,
                  child: Text(lang.translate('retry')),
                ),
              ],
            ),
          ),
        );
      case MatrixConnectionState.connected:
        final client = _service.client;
        if (client == null) return const SizedBox.shrink();
        return StreamBuilder<mx.SyncUpdate>(
          stream: client.onSync.stream,
          builder: (context, _) {
            final rooms = client.rooms;
            return Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.science_outlined, size: 16, color: colors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          lang.translate('matrix_e2ee_beta'),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: colors.primary),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${client.userID ?? ''} (E2EE)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: colors.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        onPressed: _showCreateRoomDialog,
                        child: Text(lang.translate('matrix_e2ee_new_room')),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: rooms.isEmpty
                      ? Center(
                          child: Text(
                            lang.translate('matrix_e2ee_empty'),
                            style: TextStyle(color: colors.onSurfaceVariant),
                          ),
                        )
                      : ListView.separated(
                          itemCount: rooms.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final room = rooms[index];
                            return ListTile(
                              leading: CircleAvatar(
                                child: Text(
                                  (room.getLocalizedDisplayname().isNotEmpty
                                          ? room.getLocalizedDisplayname()[0]
                                          : 'M')
                                      .toUpperCase(),
                                ),
                              ),
                              title: Text(room.getLocalizedDisplayname()),
                              subtitle: Text(
                                room.encrypted ? 'E2EE' : room.id,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => MatrixRoomScreen(room: room),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
    }
  }
}

class MatrixRoomScreen extends StatefulWidget {
  final mx.Room room;
  const MatrixRoomScreen({super.key, required this.room});

  @override
  State<MatrixRoomScreen> createState() => _MatrixRoomScreenState();
}

class _MatrixRoomScreenState extends State<MatrixRoomScreen> {
  final _textCtrl = TextEditingController();
  mx.Timeline? _timeline;
  bool _isRecording = false;
  mx.Event? _replyingTo;
  mx.Event? _editingEvent;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    MatrixMessagingService.instance.addListener(_onServiceChanged);
    _loadTimeline();
  }

  void _onServiceChanged() {
    if (!mounted) return;
    if (MatrixMessagingService.instance.client != widget.room.client) {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _loadTimeline() async {
    try {
      final tl = await widget.room.getTimeline(onUpdate: () {
        if (mounted) setState(() {});
      });
      if (mounted) {
        setState(() => _timeline = tl);
      }
    } catch (e) {
      if (mounted) {
        final lang = LanguageService.instance;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(getFriendlyErrorMessage(e, lang))),
        );
      }
    }
  }

  @override
  void dispose() {
    MatrixMessagingService.instance.removeListener(_onServiceChanged);
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndSendFile() async {
    final lang = LanguageService.instance;
    try {
      final picked = await FilePicker.platform.pickFiles();
      if (picked == null || picked.files.isEmpty) return;
      final path = picked.files.single.path;
      if (path == null) return;
      await MatrixMessagingService.instance.sendFile(
        widget.room.id,
        File(path),
        picked.files.single.name,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(getFriendlyErrorMessage(e, lang))),
        );
      }
    }
  }

  Future<void> _sendCurrentText() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    final lang = LanguageService.instance;
    try {
      widget.room.setTyping(false).ignore();
      if (_editingEvent != null) {
        final targetId = _editingEvent!.eventId;
        setState(() => _editingEvent = null);
        await widget.room.sendTextEvent(text, editEventId: targetId);
      } else if (_replyingTo != null) {
        final replyEv = _replyingTo!;
        setState(() => _replyingTo = null);
        await widget.room.sendTextEvent(text, inReplyTo: replyEv);
      } else {
        await MatrixMessagingService.instance.sendText(widget.room.id, text);
      }
      if (mounted) {
        _textCtrl.clear();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(getFriendlyErrorMessage(e, lang))),
        );
      }
    }
  }

  Future<void> _showMessageActions(mx.Event ev, bool isSelf) async {
    final lang = LanguageService.instance;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.reply),
              title: Text(lang.translate('reply')),
              onTap: () {
                Navigator.pop(ctx);
                setState(() {
                  _editingEvent = null;
                  _replyingTo = ev;
                });
              },
            ),
            ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: const Text('✓'),
              onTap: () async {
                Navigator.pop(ctx);
                await widget.room.sendReaction(ev.eventId, '✓');
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(lang.translate('copy')),
              onTap: () async {
                Navigator.pop(ctx);
                await Clipboard.setData(ClipboardData(text: ev.body));
              },
            ),
            if (isSelf) ...[
              ListTile(
                leading: const Icon(Icons.edit),
                title: Text(lang.translate('edit')),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _replyingTo = null;
                    _editingEvent = ev;
                    _textCtrl.text = ev.body;
                  });
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: Text(
                  lang.translate('delete'),
                  style: const TextStyle(color: Colors.red),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ev.redactEvent();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showMembersDialog() async {
    final participants = widget.room.getParticipants();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${LanguageService.instance.translate('members')} (${participants.length})'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: participants.length,
            itemBuilder: (_, i) {
              final p = participants[i];
              return ListTile(
                dense: true,
                title: Text(p.calcDisplayname()),
                subtitle: Text(p.id, maxLines: 1, overflow: TextOverflow.ellipsis),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(LanguageService.instance.translate('close')),
          ),
        ],
      ),
    );
  }

  Future<void> _showRoomSettingsDialog() async {
    final lang = LanguageService.instance;
    final ctrl = TextEditingController(text: widget.room.getLocalizedDisplayname());
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(lang.translate('group_settings')),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(labelText: lang.translate('matrix_e2ee_room_name')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'leave'),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(lang.translate('leave')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: Text(lang.translate('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, 'rename'),
            child: Text(lang.translate('save')),
          ),
        ],
      ),
    );
    if (action == 'rename' && ctrl.text.trim().isNotEmpty) {
      await widget.room.setName(ctrl.text.trim());
    } else if (action == 'leave') {
      await widget.room.leave();
      if (mounted) Navigator.of(context).maybePop();
    }
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = LanguageService.instance;
    final colors = context.colors;
    final allEvents = _timeline?.events ?? const <mx.Event>[];
    final reactionsMap = <String, Map<String, int>>{};
    for (final e in allEvents) {
      if (e.type == mx.EventTypes.Reaction) {
        final rel = e.content['m.relates_to'];
        if (rel is Map && rel['event_id'] is String && rel['key'] is String) {
          final targetId = rel['event_id'] as String;
          final key = rel['key'] as String;
          final map = reactionsMap.putIfAbsent(targetId, () => <String, int>{});
          map[key] = (map[key] ?? 0) + 1;
        }
      }
    }

    final events = allEvents
        .where((e) => e.type == mx.EventTypes.Message && !e.redacted)
        .toList()
        .reversed
        .toList();

    final typingUsers = widget.room.typingUsers
        .where((u) => u.id != widget.room.client.userID)
        .map((u) => u.calcDisplayname())
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.room.getLocalizedDisplayname()),
            Text(
              lang.translate('matrix_e2ee_beta'),
              style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.group_outlined),
            onPressed: _showMembersDialog,
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: _showRoomSettingsDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: events.length,
              itemBuilder: (context, index) {
                final ev = events[index];
                final isSelf = ev.senderId == widget.room.client.userID;
                final senderName = ev.senderFromMemoryOrFallback.calcDisplayname();
                final rx = reactionsMap[ev.eventId];
                final timeStr =
                    '${ev.originServerTs.hour.toString().padLeft(2, '0')}:${ev.originServerTs.minute.toString().padLeft(2, '0')}';
                return Align(
                  alignment: isSelf ? Alignment.centerRight : Alignment.centerLeft,
                  child: GestureDetector(
                    onLongPress: () => _showMessageActions(ev, isSelf),
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelf
                            ? Theme.of(context).colorScheme.primary
                            : colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!isSelf)
                            Text(
                              senderName,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          const SizedBox(height: 2),
                          if (ev.messageType == mx.MessageTypes.Image ||
                              ev.messageType == mx.MessageTypes.Video ||
                              ev.messageType == mx.MessageTypes.Audio ||
                              ev.messageType == mx.MessageTypes.File)
                            _MatrixMediaPreview(event: ev, isSelf: isSelf)
                          else
                            Text(
                              ev.body,
                              style: TextStyle(
                                color: isSelf ? Colors.white : colors.onSurface,
                              ),
                            ),
                          const SizedBox(height: 2),
                          Text(
                            timeStr,
                            style: TextStyle(
                              fontSize: 9,
                              color: isSelf ? Colors.white70 : colors.onSurfaceVariant,
                            ),
                          ),
                          if (rx != null && rx.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 4,
                              children: rx.entries
                                  .map(
                                    (entry) => Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: colors.surface,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${entry.key} ${entry.value}',
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (typingUsers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${typingUsers.join(', ')}...',
                  style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: colors.onSurfaceVariant),
                ),
              ),
            ),
          if (_replyingTo != null)
            Container(
              color: colors.surfaceContainerHighest,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_replyingTo!.senderFromMemoryOrFallback.calcDisplayname()}: ${_replyingTo!.body}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () => setState(() => _replyingTo = null),
                  ),
                ],
              ),
            ),
          if (_editingEvent != null)
            Container(
              color: colors.surfaceContainerHighest,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      lang.translate('edit'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () {
                      setState(() => _editingEvent = null);
                      _textCtrl.clear();
                    },
                  ),
                ],
              ),
            ),
          SafeArea(
            child: _isRecording
                ? AudioRecorderWidget(
                    onRecordingComplete: (audioFile) async {
                      if (mounted) setState(() => _isRecording = false);
                      final lang = LanguageService.instance;
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        await MatrixMessagingService.instance.sendFile(
                          widget.room.id,
                          audioFile,
                          'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
                        );
                      } catch (e) {
                        if (mounted) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(getFriendlyErrorMessage(e, lang)),
                            ),
                          );
                        }
                      }
                    },
                    onCancel: () {
                      if (mounted) setState(() => _isRecording = false);
                    },
                  )
                : Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.attach_file),
                          onPressed: _pickAndSendFile,
                        ),
                        Expanded(
                          child: TextField(
                            controller: _textCtrl,
                            onChanged: (val) {
                              setState(() {});
                              final now = DateTime.now();
                              if (val.isNotEmpty &&
                                  now.difference(_lastTypingSent).inSeconds >= 3) {
                                _lastTypingSent = now;
                                widget.room.setTyping(true, timeout: 4000).ignore();
                              }
                            },
                            decoration: InputDecoration(
                              hintText: lang.translate('matrix_e2ee_placeholder'),
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (_textCtrl.text.trim().isEmpty)
                          IconButton(
                            tooltip: lang.translate('record_audio'),
                            icon: Icon(Icons.mic, color: colors.primary),
                            onPressed: () => setState(() => _isRecording = true),
                          )
                        else
                          IconButton(
                            icon: Icon(Icons.send, color: colors.primary),
                            onPressed: _sendCurrentText,
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _MatrixMediaPreview extends StatefulWidget {
  final mx.Event event;
  final bool isSelf;

  const _MatrixMediaPreview({required this.event, required this.isSelf});

  @override
  State<_MatrixMediaPreview> createState() => _MatrixMediaPreviewState();
}

class _MatrixMediaPreviewState extends State<_MatrixMediaPreview> {
  static final Map<String, Uint8List> _imageCache = {};
  Uint8List? _bytes;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.event.messageType == mx.MessageTypes.Image) {
      _loadImage();
    }
  }

  Future<void> _loadImage() async {
    final cached = _imageCache[widget.event.eventId];
    if (cached != null) {
      _bytes = cached;
      return;
    }
    setState(() => _loading = true);
    try {
      final file = await widget.event.downloadAndDecryptAttachment();
      _imageCache[widget.event.eventId] = file.bytes;
      if (mounted) {
        setState(() {
          _bytes = file.bytes;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.isSelf ? Colors.white : Theme.of(context).colorScheme.onSurface;
    if (widget.event.messageType == mx.MessageTypes.Image) {
      if (_bytes != null) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 240),
            child: Image.memory(_bytes!, fit: BoxFit.contain),
          ),
        );
      }
      if (_loading) {
        return const SizedBox(
          width: 32,
          height: 32,
          child: Padding(
            padding: EdgeInsets.all(6),
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
    }

    final icon = switch (widget.event.messageType) {
      mx.MessageTypes.Video => Icons.videocam_outlined,
      mx.MessageTypes.Audio => Icons.audiotrack_outlined,
      mx.MessageTypes.Image => Icons.image_outlined,
      _ => Icons.insert_drive_file_outlined,
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: fg),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            widget.event.body,
            style: TextStyle(color: fg, decoration: TextDecoration.underline),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
