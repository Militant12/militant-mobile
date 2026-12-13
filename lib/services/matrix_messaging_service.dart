import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart' as mx;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:flutter_vodozemac/flutter_vodozemac.dart' as vod;

import 'account_switcher_service.dart';
import 'api_service.dart';

/// Feature flag global pour la messagerie chiffree Matrix (E2EE) sur mobile.
/// Desactive par defaut (prevu apres janvier) ; activable en developpement via
/// `--dart-define=ENABLE_MATRIX_E2EE=true` ou en passant `defaultValue` a `true`.
const bool kMatrixE2eeEnabled = bool.fromEnvironment(
  'ENABLE_MATRIX_E2EE',
  defaultValue: false,
);

enum MatrixConnectionState {
  disconnected,
  connecting,
  connected,
  unconfigured,
  revoked,
  error,
}

class MatrixMessagingService extends ChangeNotifier {
  MatrixMessagingService._();
  static final MatrixMessagingService instance = MatrixMessagingService._();

  static const int maxAttachmentBytes = 50 * 1024 * 1024;

  mx.Client? _client;
  String? _activeAccountId;
  Future<void>? _connectingFuture;
  MatrixConnectionState _state = MatrixConnectionState.disconnected;
  String? _errorMessage;
  bool _vodozemacInitialized = false;

  mx.Client? get client => _client;
  MatrixConnectionState get state => _state;
  String? get errorMessage => _errorMessage;

  static String accountHash(String accountId) {
    final digest = sha256.convert(utf8.encode(accountId)).toString();
    return digest.substring(0, 16);
  }

  static String deviceStorageKey(String accountId) =>
      'militant_matrix_device_id_${accountHash(accountId)}';

  static String databaseFileName(String accountId) =>
      'militant_matrix_${accountHash(accountId)}.db';

  static String mediaDirectoryName(String accountId) =>
      'matrix_media_${accountHash(accountId)}';

  Future<void> ensureConnected() async {
    if (!kMatrixE2eeEnabled) {
      return;
    }
    if (_connectingFuture != null) {
      return _connectingFuture;
    }
    final future = _doEnsureConnected();
    _connectingFuture = future;
    try {
      await future;
    } finally {
      if (identical(_connectingFuture, future)) {
        _connectingFuture = null;
      }
    }
  }

  Future<void> _doEnsureConnected() async {
    final accountId = await AccountSwitcherService.currentAccountId();
    if (accountId == null || accountId.isEmpty) {
      await reset();
      _state = MatrixConnectionState.error;
      _errorMessage = 'No active session';
      notifyListeners();
      return;
    }

    if (_client != null &&
        _activeAccountId == accountId &&
        _state == MatrixConnectionState.connected) {
      return;
    }

    if (_activeAccountId != null && _activeAccountId != accountId) {
      await reset();
    }

    _activeAccountId = accountId;
    _state = MatrixConnectionState.connecting;
    _errorMessage = null;
    notifyListeners();

    try {
      if (!_vodozemacInitialized) {
        await vod.init();
        _vodozemacInitialized = true;
      }

      final api = await ApiService.getInstance();
      final prefs = await SharedPreferences.getInstance();
      final devKey = deviceStorageKey(accountId);
      final savedDeviceId = prefs.getString(devKey);

      final body = <String, dynamic>{
        'device_label': Platform.isIOS ? 'Militant iOS' : 'Militant Android',
      };
      if (savedDeviceId != null && savedDeviceId.isNotEmpty) {
        body['device_id'] = savedDeviceId;
      }

      Map<String, dynamic> sess;
      try {
        sess = await api.post('/v2/messaging/matrix_session', body);
      } catch (e) {
        final msg = e.toString();
        if (msg.contains('503') || msg.contains('not configured')) {
          _state = MatrixConnectionState.unconfigured;
          notifyListeners();
          return;
        }
        if (msg.contains('403') || msg.contains('revoked')) {
          _state = MatrixConnectionState.revoked;
          notifyListeners();
          return;
        }
        rethrow;
      }

      final homeserverUrl = (sess['homeserver_url'] ?? '').toString();
      final matrixUserId = (sess['matrix_user_id'] ?? '').toString();
      final deviceId = (sess['device_id'] ?? '').toString();
      final accessToken = (sess['access_token'] ?? '').toString();

      if (homeserverUrl.isEmpty ||
          matrixUserId.isEmpty ||
          deviceId.isEmpty ||
          accessToken.isEmpty) {
        throw Exception('Incomplete Matrix session response');
      }

      await prefs.setString(devKey, deviceId);

      final appDir = await getApplicationSupportDirectory();
      final mediaDir = Directory('${appDir.path}/${mediaDirectoryName(accountId)}');
      if (!await mediaDir.exists()) {
        await mediaDir.create(recursive: true);
      }

      final dbPath = '${appDir.path}/${databaseFileName(accountId)}';
      final sqfliteDb = await sqflite.openDatabase(dbPath);
      final sdkDb = await mx.MatrixSdkDatabase.init(
        'militant_matrix_${accountHash(accountId)}',
        database: sqfliteDb,
        fileStorageLocation: Uri.directory(mediaDir.path),
      );

      final client = mx.Client(
        'MilitantMobile',
        database: sdkDb,
      );

      await client.init(
        newToken: accessToken,
        newHomeserver: Uri.parse(homeserverUrl),
        newUserID: matrixUserId,
        newDeviceName: Platform.isIOS ? 'Militant iOS' : 'Militant Android',
        newDeviceID: deviceId,
        waitForFirstSync: false,
      );

      _client = client;
      _state = MatrixConnectionState.connected;
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[MatrixMessagingService] connect error: $e');
      }
      _state = MatrixConnectionState.error;
      _errorMessage = e.toString();
      notifyListeners();
    }
  }

  Future<String> createEncryptedRoom({
    required String name,
    List<String> inviteMatrixUserIds = const [],
  }) async {
    final client = _client;
    if (client == null) {
      throw Exception('Matrix client not connected');
    }
    final roomId = await client.createRoom(
      name: name,
      visibility: mx.Visibility.private,
      preset: mx.CreateRoomPreset.privateChat,
      invite: inviteMatrixUserIds,
      initialState: [
        mx.StateEvent(
          type: mx.EventTypes.Encryption,
          stateKey: '',
          content: {'algorithm': 'm.megolm.v1.aes-sha2'},
        ),
      ],
    );
    notifyListeners();
    return roomId;
  }

  Future<void> sendText(String roomId, String text) async {
    final room = _client?.getRoomById(roomId);
    if (room == null) {
      throw Exception('Matrix room unavailable');
    }
    await room.sendTextEvent(text);
  }

  Future<void> sendFile(String roomId, File file, String filename) async {
    final room = _client?.getRoomById(roomId);
    if (room == null) {
      throw Exception('Matrix room unavailable');
    }
    final length = await file.length();
    if (length > maxAttachmentBytes) {
      throw Exception('File exceeds 50 MB limit');
    }
    final bytes = await file.readAsBytes();
    await room.sendFileEvent(mx.MatrixFile(bytes: bytes, name: filename));
  }

  Future<void> reset() async {
    try {
      await _client?.dispose();
    } catch (_) {}
    _client = null;
    _activeAccountId = null;
    _state = MatrixConnectionState.disconnected;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> purgeAccountData(String accountId) async {
    if (_activeAccountId == accountId) {
      await reset();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(deviceStorageKey(accountId));
    try {
      final appDir = await getApplicationSupportDirectory();
      final dbFile = File('${appDir.path}/${databaseFileName(accountId)}');
      if (await dbFile.exists()) {
        await dbFile.delete();
      }
      final mediaDir = Directory('${appDir.path}/${mediaDirectoryName(accountId)}');
      if (await mediaDir.exists()) {
        await mediaDir.delete(recursive: true);
      }
    } catch (_) {}
  }
}
