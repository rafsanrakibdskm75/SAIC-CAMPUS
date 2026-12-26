import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/dto/notification_dtos.dart';
import '../data/notifications_repository.dart';

enum PushPermissionState { unknown, authorized, denied, notConfigured }

class PushNotificationService {
  PushNotificationService(this._repository);

  final NotificationsRepository _repository;

  bool _initialized = false;
  bool _firebaseAvailable = false;
  bool _permissionRequestedThisSession = false;
  String? _lastRegisteredToken;
  PushPermissionState _permissionState = PushPermissionState.unknown;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;

  PushPermissionState get permissionState => _permissionState;

  String _currentPlatform() {
    if (kIsWeb) return 'WEB';
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'IOS';
      case TargetPlatform.android:
        return 'ANDROID';
      default:
        return 'ANDROID';
    }
  }

  Future<void> initializeAndSync({
    required bool isTeacher,
    required VoidCallback onUnreadChanged,
    required void Function(String route) onNavigate,
  }) async {
    if (!_initialized) {
      _initialized = true;
      try {
        if (Firebase.apps.isEmpty) {
          await Firebase.initializeApp();
        }
        _firebaseAvailable = true;
      } catch (_) {
        _firebaseAvailable = false;
        _permissionState = PushPermissionState.notConfigured;
        return;
      }
    }

    if (!_firebaseAvailable) {
      _permissionState = PushPermissionState.notConfigured;
      return;
    }

    final messaging = FirebaseMessaging.instance;
    final currentSettings = await messaging.getNotificationSettings();
    if (currentSettings.authorizationStatus == AuthorizationStatus.denied) {
      _permissionState = PushPermissionState.denied;
      return;
    }

    if (currentSettings.authorizationStatus ==
            AuthorizationStatus.notDetermined &&
        !_permissionRequestedThisSession) {
      _permissionRequestedThisSession = true;
      final requested = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (requested.authorizationStatus == AuthorizationStatus.denied) {
        _permissionState = PushPermissionState.denied;
        return;
      }
    }

    _permissionState = PushPermissionState.authorized;

    _tokenRefreshSub ??= messaging.onRegistered.listen((newToken) {
      if (newToken.isNotEmpty) {
        unawaited(_registerToken(newToken));
      }
    });

    await messaging.register();

    await _onMessageSub?.cancel();
    _onMessageSub = FirebaseMessaging.onMessage.listen((_) {
      onUnreadChanged();
    });

    await _onMessageOpenedSub?.cancel();
    _onMessageOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
      _handleMessageTap(
        msg,
        isTeacher: isTeacher,
        onUnreadChanged: onUnreadChanged,
        onNavigate: onNavigate,
      );
    });

    final initialMessage = await messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleMessageTap(
        initialMessage,
        isTeacher: isTeacher,
        onUnreadChanged: onUnreadChanged,
        onNavigate: onNavigate,
      );
    }
  }

  Future<void> _registerToken(String token) async {
    if (_lastRegisteredToken == token) return;
    try {
      await _repository.registerDevice(
        platform: _currentPlatform(),
        token: token,
      );
      _lastRegisteredToken = token;
    } catch (_) {
      // Non-fatal: will retry on next session restore.
    }
  }

  void _handleMessageTap(
    RemoteMessage message, {
    required bool isTeacher,
    required VoidCallback onUnreadChanged,
    required void Function(String route) onNavigate,
  }) {
    onUnreadChanged();
    final route = message.data['deepLinkRoute'] as String?;
    if (isAllowedNotificationRoute(route, isTeacher: isTeacher)) {
      onNavigate(route!);
    }
  }

  Future<void> unregisterOnLogout() async {
    final token = _lastRegisteredToken;
    _lastRegisteredToken = null;
    if (token == null || token.isEmpty) return;
    try {
      await _repository.unregisterDeviceByToken(token);
    } catch (_) {
      // Best-effort cleanup on logout.
    }
  }

  void dispose() {
    _tokenRefreshSub?.cancel();
    _onMessageSub?.cancel();
    _onMessageOpenedSub?.cancel();
  }
}
