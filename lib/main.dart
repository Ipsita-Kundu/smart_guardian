import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:firebase_database/firebase_database.dart';
import 'screens/dashboard/dashboard_screen.dart';
import 'screens/login/login_screen.dart';
import 'screens/alerts/alerts_screen.dart';
import 'screens/devices/device_list_screen.dart';
import 'services/notification_service.dart';
import 'firebase_options.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';
import 'dart:ui';

import 'services/theme_service.dart';

final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  final themeService = ThemeService();
  final initialTheme = await themeService.getThemeMode();

  try {
    // 1. Initialize Firebase first
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }

    // 2. Initialize Crashlytics only after Firebase is ready and only on supported platforms (Mobile)
    // This prevents "FirebaseApp not initialized" errors and Windows crashes.
    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
      FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };
      
      // Initialize Background Service (Mobile only)
      await initializeBackgroundService();
    }
    
    // 3. Initialize Notifications (Internal check handles platform gating)
    await NotificationService().initialize();
    
    // 4. Log app open for analytics (Mobile only)
    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
      await FirebaseAnalytics.instance.logAppOpen();
    }

  } catch (e) {
    debugPrint("Initialization Error: $e");
  }
  
  runApp(SmartGuardianApp(initialTheme: initialTheme));
}

Future<void> initializeBackgroundService() async {
  final service = FlutterBackgroundService();

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      isForegroundMode: true,
      notificationChannelId: 'my_foreground',
      initialNotificationTitle: 'Smart Guardian Active',
      initialNotificationContent: 'Monitoring for emergencies...',
      foregroundServiceNotificationId: 888,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  return true;
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }

  final String dbUrl = "https://smart-guardian-35816-default-rtdb.asia-southeast1.firebasedatabase.app";
  final db = FirebaseDatabase.instance.refFromURL(dbUrl);
  final notificationService = NotificationService();
  await notificationService.initialize();
  
  bool lastPir = false;
  bool lastDoor = false;
  double fallSensitivity = 600.0;

  // Listen for Settings changes (Sensitivity)
  db.child("settings/fall_sensitivity").onValue.listen((event) {
    if (event.snapshot.value != null) {
      fallSensitivity = (event.snapshot.value as num).toDouble();
    }
  });

  // Listen to Security Sensors for Notifications in Background
  db.child("security").onValue.listen((event) {
    if (event.snapshot.value == null) return;
    
    try {
      final Object? value = event.snapshot.value;
      if (value is Map) {
        final data = Map<String, dynamic>.from(value);
        final sensors = data["sensors"] != null 
            ? Map<String, dynamic>.from(data["sensors"] as Map)
            : data;

        // Handle flexible truthy values (bool, int 1, or string "1"/"true")
        final bool pir = sensors["pir"] == true || sensors["pir"] == 1 || sensors["pir"].toString() == "1" || sensors["pir"].toString() == "true";
        final bool door = sensors["door"] == true || sensors["door"] == 1 || sensors["door"].toString() == "1" || sensors["door"].toString() == "true";

        // Only notify on CHANGE to true to avoid spamming
        if (pir && !lastPir) {
          notificationService.showCustomNotification(
            title: "🚨 Motion Detected",
            body: "Motion detected in monitored area\n${DateTime.now().toString().substring(0, 16)}",
          );
          // Persist last motion time to database for the UI to pick up
          db.child("security/last_motion").set(DateTime.now().toIso8601String());
        }
        
        if (door && !lastDoor) {
          notificationService.showCustomNotification(
            title: "🚪 Door Opened",
            body: "Security breach: Entry point opened!",
          );
        }

        lastPir = pir;
        lastDoor = door;
      }
    } catch (e) {
      debugPrint("Background Security Listener Error: $e");
    }
  }, onError: (error) {
    debugPrint("Background Security Stream Error: $error");
  });

  // Device Offline Listener
  db.child(".info/connected").onValue.listen((event) {
    try {
      final val = event.snapshot.value;
      final bool connected = val is bool ? val : false;
      if (!connected) {
        notificationService.showCustomNotification(
          title: "⚠️ Device Offline",
          body: "Smart Guardian hub has lost connection to the server.",
          channelId: "high_importance_channel",
        );
      }
    } catch (e) {
      debugPrint("Connection Listener Error: $e");
    }
  });
  
  // Fall Detection Logic in Background
  // Safe listener for Emulator (which may not support accelerometer)
  try {
    userAccelerometerEventStream().listen((UserAccelerometerEvent event) async {
      double acceleration = (event.x * event.x) + (event.y * event.y) + (event.z * event.z);
      if (acceleration > fallSensitivity) {
        final String timestamp = DateTime.now().toIso8601String();
        
        // 1. Update Status
        await db.child("security/status").set("FALL_DETECTED").catchError((e) => debugPrint("RTDB Set Error: $e"));

        // 2. Write Alert
        await db.child("alerts").push().set({
          "type": "FALL_DETECTED",
          "timestamp": timestamp,
          "location": "Mobile Sensor",
          "status": "ACTIVE",
          "user": "Smart Guardian User",
        }).catchError((e) => debugPrint("RTDB Push Error: $e"));
        
        service.invoke("fall_detected");
      }
    }, onError: (e) => debugPrint("Accelerometer Stream Error: $e"));
  } catch (e) {
    debugPrint("Accelerometer not supported on this device/emulator: $e");
  }

  service.on('stopService').listen((event) {
    service.stopSelf();
  });

  // --- OPTION 2: EMERGENCY NOTIFICATION WORKAROUND ---
  // Listen for New Emergency Alerts in the background
  db.child("alerts").limitToLast(1).onChildAdded.listen((event) {
    if (event.snapshot.value == null) return;

    try {
      final Object? value = event.snapshot.value;
      if (value is Map) {
        final data = Map<String, dynamic>.from(value);
        
        final String alertType = data["type"] ?? "EMERGENCY";
        final String alertUser = data["user"] ?? "Unknown";
        final String timestamp = data["timestamp"] ?? "";

        // Only notify if the alert is brand new (triggered in the last 60 seconds)
        // to avoid showing old alerts when the service restarts.
        final alertTime = DateTime.tryParse(timestamp);
        final now = DateTime.now();

        if (alertTime != null && now.difference(alertTime).inSeconds < 60) {
          // We show a notification to this user about the alert
          notificationService.showCustomNotification(
            title: "🚨 SOS ALERT: $alertType",
            body: "Triggered by $alertUser. Open app immediately!",
            channelId: "high_importance_channel",
          );
        }
      }
    } catch (e) {
      debugPrint("Background Alerts Listener Error: $e");
    }
  }, onError: (error) {
    debugPrint("Background Alerts Stream Error: $error");
  });
}

class SmartGuardianApp extends StatefulWidget {
  final ThemeMode initialTheme;
  const SmartGuardianApp({super.key, required this.initialTheme});

  static SmartGuardianAppState of(BuildContext context) =>
      context.findAncestorStateOfType<SmartGuardianAppState>()!;

  @override
  State<SmartGuardianApp> createState() => SmartGuardianAppState();
}

class SmartGuardianAppState extends State<SmartGuardianApp> {
  late ThemeMode _themeMode;
  final ThemeService _themeService = ThemeService();

  ThemeMode get themeMode => _themeMode;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialTheme;
  }

  void setThemeMode(ThemeMode mode) {
    setState(() {
      _themeMode = mode;
    });
    _themeService.saveThemeMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      title: 'Smart Guardian',
      theme: ThemeData(
        brightness: Brightness.light,
        primaryColor: Colors.blue,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: Colors.blue,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF121212),
      ),
      themeMode: _themeMode,
      routes: {
        '/alerts': (context) => const AlertsScreen(),
        '/dashboard': (context) => const DashboardScreen(),
        '/login': (context) => const LoginScreen(),
        '/devices': (context) => const DeviceListScreen(),
      },
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasData) {
            return const DashboardScreen();
          }
          return const LoginScreen();
        },
      ),
    );
  }
}
