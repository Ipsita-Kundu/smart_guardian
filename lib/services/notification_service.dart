import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../main.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint("Handling a background message: ${message.messageId}");
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  FirebaseMessaging? _fcm;
  FlutterLocalNotificationsPlugin? _localNotifications;

  Future<void> initialize() async {
    // Robust platform check for mobile features
    final bool isMobile = !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

    if (!isMobile) {
      debugPrint("NotificationService: Platform $defaultTargetPlatform not supported for local notifications/FCM.");
      return;
    }
    
    try {
      _localNotifications = FlutterLocalNotificationsPlugin();

      // Initialize local notifications (Essential for both foreground and background)
      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/launcher_icon');
      
      const InitializationSettings initializationSettings = InitializationSettings(
        android: initializationSettingsAndroid,
      );

      await _localNotifications!.initialize(
        settings: initializationSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          debugPrint("Notification tapped: ${response.payload}");
          navigatorKey.currentState?.pushNamed('/alerts');
        },
      );

      await _createNotificationChannels();

      // FCM initialization - Wrapped in try-catch as it may fail in background isolates
      try {
        _fcm = FirebaseMessaging.instance;
        
        // Notification permissions (Should only be requested in the main app/foreground)
        if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
            await _fcm!.requestPermission(alert: true, badge: true, sound: true);
        }

        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          _showLocalNotification(message);
        });

        _fcm!.onTokenRefresh.listen((newToken) {
          updateToken(newToken);
        });

        String? token = await _fcm!.getToken();
        if (token != null) {
          await updateToken(token);
          await _fcm!.subscribeToTopic('security_alerts');
        }
      } catch (fcmError) {
        debugPrint("FCM initialization skipped or failed (expected in background): $fcmError");
      }
    } catch (e) {
      debugPrint("NotificationService initialization failed: $e");
    }
  }

  Future<void> updateToken([String? token]) async {
    try {
      token ??= await _fcm?.getToken();
      if (token == null) return;

      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'fcmToken': token,
          'lastTokenUpdate': FieldValue.serverTimestamp(),
          'platform': defaultTargetPlatform.toString(),
        }, SetOptions(merge: true));
        debugPrint("FCM Token updated in Firestore for user: ${user.uid}");
      }
    } catch (e) {
      debugPrint("Failed to update FCM token: $e");
    }
  }

  Future<void> deleteToken() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        // Remove from Firestore first
        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'fcmToken': FieldValue.delete(),
        });
      }
      await _fcm?.deleteToken();
      debugPrint("FCM Token deleted successfully.");
    } catch (e) {
      debugPrint("Error deleting FCM token: $e");
    }
  }

  Future<void> _createNotificationChannels() async {
    if (_localNotifications == null) return;
    
    final androidPlugin = _localNotifications!
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    
    if (androidPlugin != null) {
      const AndroidNotificationChannel highChannel = AndroidNotificationChannel(
        'high_importance_channel',
        'High Importance Notifications',
        description: 'This channel is used for important notifications.',
        importance: Importance.max,
      );

      const AndroidNotificationChannel securityChannel = AndroidNotificationChannel(
        'security_alerts',
        'Security Alerts',
        description: 'Notifications for motion and door events',
        importance: Importance.max,
      );

      await androidPlugin.createNotificationChannel(highChannel);
      await androidPlugin.createNotificationChannel(securityChannel);
    }
  }

  void _showLocalNotification(RemoteMessage message) {
    if (_localNotifications == null) return;
    RemoteNotification? notification = message.notification;
    AndroidNotification? android = message.notification?.android;

    if (notification != null && android != null) {
      _localNotifications!.show(
        id: notification.hashCode,
        title: notification.title,
        body: notification.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'high_importance_channel',
            'High Importance Notifications',
            icon: '@mipmap/launcher_icon',
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
      );
    }
  }

  Future<void> showCustomNotification({
    required String title,
    required String body,
    String channelId = 'security_alerts',
  }) async {
    if (_localNotifications == null) {
      debugPrint("Cannot show notification: Service not initialized or platform not supported.");
      return;
    }

    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      channelId,
      channelId == 'security_alerts' ? 'Security Alerts' : 'General',
      icon: '@mipmap/launcher_icon',
      importance: Importance.max,
      priority: Priority.high,
    );

    final NotificationDetails details = NotificationDetails(android: androidDetails);

    await _localNotifications!.show(
      id: DateTime.now().hashCode,
      title: title,
      body: body,
      notificationDetails: details,
    );
  }
}
