import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:firebase_database/firebase_database.dart';
import 'screens/login/login_screen.dart';
import 'firebase_options.dart';
import 'dart:async';
import 'dart:ui';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    await initializeBackgroundService();
  } catch (e) {
    debugPrint("Initialization Error: $e");
  }
  
  runApp(const SmartGuardianApp());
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

  final db = FirebaseDatabase.instance.ref();
  
  // Fall Detection Logic in Background
  userAccelerometerEventStream().listen((UserAccelerometerEvent event) {
    double acceleration = (event.x * event.x) + (event.y * event.y) + (event.z * event.z);
    if (acceleration > 600) {
      // Logic to notify app or trigger alert via Firebase
      db.child("security/status").set("FALL_DETECTED");
      service.invoke("fall_detected");
    }
  });

  service.on('stopService').listen((event) {
    service.stopSelf();
  });
}

class SmartGuardianApp extends StatelessWidget {
  const SmartGuardianApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Smart Guardian',
      theme: ThemeData.dark(),
      home: const LoginScreen(),
    );
  }
}
