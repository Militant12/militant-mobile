import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
    _service.addListener(_onServiceChanged);
    _service.ensureConnected();
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceChanged);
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
      await MatrixMessagingService.instance.sendText(widget.room.id, text);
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

  @override
  Widget build(BuildContext context) {
    final lang = LanguageService.instance;
    final colors = context.colors;
    final events = (_timeline?.events ?? const <mx.Event>[])
        .where((e) => e.type == mx.EventTypes.Message)
        .toList()
        .reversed
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.room.getLocalizedDisplayname()),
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
                return Align(
                  alignment: isSelf ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelf
                          ? Theme.of(context).colorScheme.primary
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ev.senderId,
                          style: TextStyle(
                            fontSize: 10,
                            color: isSelf ? Colors.white70 : colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ev.body,
                          style: TextStyle(
                            color: isSelf ? Colors.white : colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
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
                            onChanged: (_) => setState(() {}),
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
