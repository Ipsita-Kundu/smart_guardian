import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import '../../services/firebase_service.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../login/login_screen.dart';
import '../camera/camera_screen.dart';
import '../alerts/alerts_screen.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DatabaseReference? db;
  DatabaseReference? securityRef;
  final FirebaseService _firebaseService = FirebaseService();

  String status = "SAFE";
  bool pir = false;
  bool mmwave = false;
  bool door = false;
  double batteryLevel = 0.85;
  bool isWifiConnected = true;
  bool isDatabaseConnected = false;
  int totalAlertsToday = 0;
  int activeDevices = 0;
  String lastMotionDetected = "Never";
  String userRole = "Guest";
  bool isLoadingRole = true;
  
  bool _fallDetectionEnabled = false;
  bool _voiceEmergencyEnabled = false;
  final SpeechToText _speech = SpeechToText();

  Timer? _countdownTimer;
  int _secondsLeft = 10;
  bool _isCountdownActive = false;
  String? _pendingAlertType;

  StreamSubscription<UserAccelerometerEvent>? _accelerometerSubscription;
  final List<StreamSubscription> _subscriptions = [];
  DateTime? _lastFallTrigger;

  @override
  void initState() {
    super.initState();
    
    // Completely skip RTDB initialization on Windows to prevent crashes
    if (defaultTargetPlatform != TargetPlatform.windows) {
      final String dbUrl = "https://smart-guardian-35816-default-rtdb.asia-southeast1.firebasedatabase.app";
      db = FirebaseDatabase.instanceFor(
        app: FirebaseAuth.instance.app,
        databaseURL: dbUrl,
      ).ref();
      securityRef = db?.child('security');

      _setupListeners();
      _setupAnalyticsListeners();
    } else {
      // Mock data for Windows UI development
      isDatabaseConnected = true;
    }

    _loadUserRole();
    _checkPermissions();
    _firebaseService.setupPresence();
    
    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
      _setupFallDetection();
      _listenToBackgroundService();
    }
  }

  final AuthService _authService = AuthService();

  Future<void> _loadUserRole() async {
    try {
      final role = await _authService.getUserRole();
      if (mounted) {
        setState(() {
          userRole = role;
          isLoadingRole = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading user role: $e");
      if (mounted) {
        setState(() => isLoadingRole = false);
      }
    }
  }

  void _setupAnalyticsListeners() {
    if (defaultTargetPlatform == TargetPlatform.windows) return;

    final now = DateTime.now();
    final todayStr = "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

    // Use a query to only fetch today's alerts (more efficient)
    _subscriptions.add(
      db!.child('alerts')
        .orderByChild('timestamp')
        .startAt(todayStr)
        .onValue.listen((event) {
          if (!mounted) return;
          int count = 0;
          final value = event.snapshot.value;
          if (value is Map) {
            count = value.length;
          } else if (value is List) {
            count = value.where((e) => e != null).length;
          }
          setState(() => totalAlertsToday = count);
        })
    );

    // Unified motion listener for "Last Motion" analytics
    _subscriptions.add(
      securityRef!.onValue.listen((event) {
        if (!mounted || event.snapshot.value == null) return;
        try {
          final data = Map<String, dynamic>.from(event.snapshot.value as Map);
          final sensors = data["sensors"] != null 
              ? Map<String, dynamic>.from(data["sensors"] as Map)
              : data;
          
          final val = sensors["pir"];
          if (val == true || val == 1 || val.toString() == "true" || val.toString() == "1") {
            final time = DateTime.now();
            setState(() {
              lastMotionDetected = "${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}";
            });
          }
        } catch (e) {
          debugPrint("Analytics PIR Error: $e");
        }
      })
    );

    // Load Fall Detection and Voice settings
    _subscriptions.add(
      db!.child('settings').onValue.listen((event) {
        if (!mounted || event.snapshot.value == null) return;
        try {
          final data = Map<String, dynamic>.from(event.snapshot.value as Map);
          setState(() {
            _fallDetectionEnabled = data['fall_detection'] ?? false;
            _voiceEmergencyEnabled = data['voice_emergency'] ?? false;
          });
          
          if (_voiceEmergencyEnabled) {
            _initSpeech();
          } else {
            _speech.stop();
          }
        } catch (e) {
          debugPrint("Settings Sync Error: $e");
        }
      })
    );

    // Listen to Active Devices
    _subscriptions.add(
      db!.child('devices').onValue.listen((event) {
        if (!mounted) return;
        int count = 0;
        final value = event.snapshot.value;
        if (value is Map) {
          // Count devices where 'online' is true
          value.forEach((key, val) {
            if (val is Map && val['online'] == true) {
              count++;
            }
          });
        }
        setState(() => activeDevices = count);
      })
    );
  }

  Future<void> _initSpeech() async {
    bool available = await _speech.initialize(
      onError: (val) => debugPrint('Speech Error: $val'),
      onStatus: (val) => debugPrint('Speech Status: $val'),
    );
    if (available && _voiceEmergencyEnabled) {
      _startListening();
    }
  }

  void _startListening() {
    _speech.listen(
      onResult: (val) {
        if (val.recognizedWords.toLowerCase().contains("help")) {
          triggerEmergencySOS();
        }
      },
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 5),
      partialResults: true,
    );
  }

  void _listenToBackgroundService() {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) return;
    try {
      FlutterBackgroundService().on('fall_detected').listen((event) {
        if (mounted) {
          _handleFallDetected();
        }
      });
    } catch (e) {
      debugPrint("Background service not available: $e");
    }
  }

  @override
  void dispose() {
    _speech.stop();
    _countdownTimer?.cancel();
    _accelerometerSubscription?.cancel();
    for (var sub in _subscriptions) {
      sub.cancel();
    }
    super.dispose();
  }

  void _setupListeners() {
    // Gate all RTDB listeners for Windows to prevent threading crashes
    if (defaultTargetPlatform == TargetPlatform.windows) {
      setState(() => isDatabaseConnected = true);
      return;
    }

    _subscriptions.add(
      FirebaseDatabase.instanceFor(
        app: FirebaseAuth.instance.app,
        databaseURL: "https://smart-guardian-35816-default-rtdb.asia-southeast1.firebasedatabase.app",
      ).ref(".info/connected").onValue.listen((event) {
        if (mounted) {
          setState(() => isDatabaseConnected = event.snapshot.value == true);
        }
      })
    );

    _subscriptions.add(
      securityRef!.onValue.listen((event) {
        if (!mounted || event.snapshot.value == null) return;
        try {
          final Object? value = event.snapshot.value;
          if (value is Map) {
            final data = Map<String, dynamic>.from(value);
            final sensors = data["sensors"] != null 
                ? Map<String, dynamic>.from(data["sensors"] as Map)
                : data;
            
            setState(() {
              status = data["status"] ?? "SAFE";
              // Handle flexible truthy values (bool, int 1, or string "1"/"true")
              pir = sensors["pir"] == true || sensors["pir"] == 1 || sensors["pir"].toString() == "1" || sensors["pir"].toString() == "true";
              mmwave = sensors["mmwave"] == true || sensors["mmwave"] == 1 || sensors["mmwave"].toString() == "1" || sensors["mmwave"].toString() == "true";
              door = sensors["door"] == true || sensors["door"] == 1 || sensors["door"].toString() == "1" || sensors["door"].toString() == "true";
            });
          }
        } catch (e) {
          debugPrint("Security Stream Error: $e");
        }
      })
    );
  }

  void _setupFallDetection() {
    _accelerometerSubscription = userAccelerometerEventStream().listen((UserAccelerometerEvent event) {
      if (!_fallDetectionEnabled) return;
      double acceleration = (event.x * event.x) + (event.y * event.y) + (event.z * event.z);
      if (acceleration > 600) {
        if (_lastFallTrigger == null || DateTime.now().difference(_lastFallTrigger!).inSeconds > 30) {
          _lastFallTrigger = DateTime.now();
          _handleFallDetected();
        }
      }
    });
  }

  void _handleFallDetected() {
    if (_isCountdownActive) return;
    setState(() {
      _isCountdownActive = true;
      _secondsLeft = 10;
      _pendingAlertType = "FALL_DETECTION";
    });
    _startCountdown();
  }

  void _startCountdown() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        if (_secondsLeft > 0) {
          _secondsLeft--;
        } else {
          timer.cancel();
          _isCountdownActive = false;
          triggerEmergencySOS(isFall: _pendingAlertType == "FALL_DETECTION");
          _pendingAlertType = null;
        }
      });
    });
  }

  void _cancelCountdown() {
    _countdownTimer?.cancel();
    setState(() {
      _isCountdownActive = false;
      _pendingAlertType = null;
    });
  }

  Widget _buildCountdownOverlay() {
    return Container(
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.warning, color: Colors.white, size: 30),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "${_pendingAlertType?.replaceAll('_', ' ')} DETECTED!",
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const Text(
                      "SOS will be triggered automatically.",
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                "$_secondsLeft",
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 32),
              ),
            ],
          ),
          const SizedBox(height: 15),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.red),
              onPressed: _cancelCountdown,
              child: const Text("CANCEL SOS", style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> triggerEmergencySOS({bool isFall = false}) async {
    final user = FirebaseAuth.instance.currentUser;
    final String userEmail = user?.email ?? "test-admin@guardian.com";
    
    if (userRole == "Guest") {
      _showSnackBar("SOS Blocked: Unauthorized role.", isError: true);
      return;
    }
    final String alertType = isFall ? "FALL_DETECTED" : "SOS_EMERGENCY";
    final String timestamp = DateTime.now().toIso8601String();

    _showSnackBar("INITIALIZING SOS BROADCAST...", isError: false);
    setState(() {
      status = alertType;
      pir = true;
      mmwave = true;
    });

    try {
      if (securityRef != null) {
        await securityRef!.update({
          "status": alertType,
          "sensors/pir": true,
          "sensors/mmwave": true,
        });
      }
      
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: Duration(seconds: 3),
          ),
        ).catchError((_) => Future<Position>.value(Position(
              longitude: 0,
              latitude: 0,
              timestamp: DateTime.now(),
              accuracy: 0,
              altitude: 0,
              heading: 0,
              speed: 0,
              speedAccuracy: 0,
              altitudeAccuracy: 0,
              headingAccuracy: 0,
            )));
      } catch (_) {}

      String location = position != null 
          ? "Lat: ${position.latitude}, Lon: ${position.longitude}" 
          : "Location Unknown";

      if (db != null) {
        await db!.child("alerts").push().set({
          "type": alertType,
          "timestamp": timestamp,
          "location": location,
          "status": "ACTIVE",
          "user": userEmail,
        });
      }

      _showSnackBar("SOS BROADCASTED TO ALL DEVICES", isError: false);
      
      _firebaseService.addFirestoreAlert(alertType, location: location, userEmail: userEmail).catchError((e) => debugPrint("Firestore Log Fail: $e"));

      String emergencyPhone = "+917031622335";
      if (db != null) {
        final settingsSnapshot = await db!.child("settings").get();
        if (settingsSnapshot.exists) {
          final settingsData = Map<String, dynamic>.from(settingsSnapshot.value as Map);
          emergencyPhone = settingsData["emergency_contact"] ?? emergencyPhone;
        }
      }

      final googleMapsUrl = position != null 
          ? "https://www.google.com/maps/search/?api=1&query=${position.latitude},${position.longitude}" 
          : "Location Unavailable";

      final message = "${isFall ? "FALL DETECTED!" : "EMERGENCY!"} Smart Guardian Alert\nUser: $userEmail\nLocation: $googleMapsUrl";
      
      final whatsappUrl = Uri.parse("whatsapp://send?phone=$emergencyPhone&text=${Uri.encodeComponent(message)}");
      final smsUrl = Uri.parse("sms:$emergencyPhone?body=${Uri.encodeComponent(message)}");
      
      // Trigger WhatsApp Alert
      if (await canLaunchUrl(whatsappUrl)) {
        await launchUrl(whatsappUrl, mode: LaunchMode.externalApplication);
      }
      
      // Trigger SMS Alert
      if (await canLaunchUrl(smsUrl)) {
        await launchUrl(smsUrl);
      }

      _showSnackBar("${isFall ? "FALL ALERT" : "SOS ALERT"} SENT!", isError: false);
    } catch (e) {
      _showSnackBar("Failed to send Alert: $e", isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(bottom: 20, left: 10, right: 10),
      ),
    );
  }

  Future<void> _toggleTestAlert() async {
    if (userRole == "Guest" || securityRef == null || db == null) return;
    try {
      final bool isCurrentlySafe = status == "SAFE";
      final String newStatus = isCurrentlySafe ? "ALERT" : "SAFE";

      await securityRef!.update({
        "status": newStatus,
        "sensors/pir": isCurrentlySafe,
        "sensors/mmwave": isCurrentlySafe,
      });

      if (isCurrentlySafe) {
        // 1. Log to Firestore for history
        await _firebaseService.addFirestoreAlert("TEST_ALERT", location: "Dashboard Manual Test", userEmail: FirebaseAuth.instance.currentUser?.email);
        
        // 2. Write to Realtime Database (This triggers the background notification in main.dart)
        await db!.child("alerts").push().set({
          "type": "TEST_ALERT",
          "timestamp": DateTime.now().toIso8601String(),
          "location": "Dashboard Manual Test",
          "status": "ACTIVE",
          "user": FirebaseAuth.instance.currentUser?.email ?? "Tester",
        });
      }

      _showSnackBar("Test Alert: ${isCurrentlySafe ? "ACTIVATED" : "DEACTIVATED"}", isError: !isCurrentlySafe);
    } catch (e) {
      _showSnackBar("Failed to toggle test alert: $e", isError: true);
    }
  }

  Future<void> _checkPermissions() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) _showSnackBar("Location services are disabled.", isError: true);
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) _showSnackBar("Location permissions are denied", isError: true);
        return;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      if (mounted) _showSnackBar("Location permissions are permanently denied.", isError: true);
      return;
    }
  }

  Future<void> _resolveAlert() async {
    if (userRole != "Owner" || securityRef == null) return;
    try {
      await securityRef!.update({
        "status": "SAFE",
        "sensors/pir": false,
        "sensors/mmwave": false,
        "sensors/door": false,
      });
      _showSnackBar("System Reset to SAFE", isError: false);
    } catch (e) {
      _showSnackBar("Failed to resolve: $e", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoadingRole) {
      return const Scaffold(
        backgroundColor: Color(0xFF121212),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final bool isAlert = status == "ALERT" || status == "INTRUSION" || status == "FALL_DETECTED" || status == "VOICE_EMERGENCY" || status == "SOS_EMERGENCY";

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: GestureDetector(
          onTap: () {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen()))
                .then((_) => setState(() {})); // Refresh profile info on return
          },
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: CircleAvatar(
              backgroundColor: Colors.blueAccent.withOpacity(0.2),
              backgroundImage: FirebaseAuth.instance.currentUser?.photoURL != null 
                  ? NetworkImage(FirebaseAuth.instance.currentUser!.photoURL!) 
                  : null,
              child: FirebaseAuth.instance.currentUser?.photoURL == null 
                  ? const Icon(Icons.person, size: 20, color: Colors.blueAccent) 
                  : null,
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              FirebaseAuth.instance.currentUser?.displayName ?? "Smart Guardian",
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Row(
              children: [
                const Text("System Status", style: TextStyle(fontSize: 10, color: Colors.white54)),
                const SizedBox(width: 4),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isDatabaseConnected ? Colors.greenAccent : Colors.redAccent,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const ProfileScreen()),
              );
            },
            icon: const Icon(Icons.person_outline),
          ),
          IconButton(
            onPressed: () async {
              try {
                // 1. Stop background service
                if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
                  FlutterBackgroundService().invoke("stopService");
                }
                
                // 2. Delete FCM token to stop notifications for this user
                await NotificationService().deleteToken();
                
                // 3. Sign out
                await FirebaseAuth.instance.signOut();
              } catch (e) {
                debugPrint("Error during logout: $e");
              }
              
              if (!context.mounted) return;
              Navigator.pushReplacementNamed(context, '/login');
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Row(
              children: [
                _buildAnalyticsCard(
                  "Active Devices",
                  "$activeDevices",
                  Icons.devices,
                  Colors.blue,
                  onTap: () => Navigator.pushNamed(context, '/devices'),
                ),
                const SizedBox(width: 10),
                _buildAnalyticsCard("Alerts Today", "$totalAlertsToday", Icons.notifications_active, Colors.orange),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _buildAnalyticsCard("Last Motion", lastMotionDetected, Icons.motion_photos_on, Colors.purple),
                const SizedBox(width: 10),
                _buildAnalyticsCard("System Status", isAlert ? "Alert 🚨" : "Secure ✅", Icons.shield, isAlert ? Colors.red : Colors.green),
              ],
            ),
            const SizedBox(height: 20),
            if (_isCountdownActive)
              _buildCountdownOverlay(),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
              decoration: BoxDecoration(
                color: (isAlert ? Colors.red : Colors.green).withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Column(
                children: [
                  Text(
                    isAlert ? "🚨 SOS ACTIVE" : "✅ SYSTEM SAFE",
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  const SizedBox(height: 15),
                  Text("PIR Sensor: ${pir ? "Motion" : "No Motion"}", style: const TextStyle(color: Colors.white70)),
                  Text("mmWave Sensor: ${mmwave ? "Motion" : "No Motion"}", style: const TextStyle(color: Colors.white70)),
                  Text("Door Sensor: ${door ? "OPENED" : "CLOSED"}", style: const TextStyle(color: Colors.white70)),
                  Text("WiFi: ${isWifiConnected ? "CONNECTED" : "DISCONNECTED"}", style: const TextStyle(color: Colors.white70)),
                  Text("Battery: ${(batteryLevel * 100).toInt()}%", style: const TextStyle(color: Colors.white70)),
                  if (isAlert && userRole == "Owner") ...[
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.red,
                        padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                      ),
                      onPressed: _resolveAlert,
                      icon: const Icon(Icons.check_circle),
                      label: const Text("MARK AS RESOLVED", style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 30),
            _buildSensorTile(title: "PIR Sensor", subtitle: pir ? "Motion" : "No Motion", icon: pir ? Icons.warning_amber_rounded : Icons.check_circle_outline, active: pir),
            const SizedBox(height: 10),
            _buildSensorTile(title: "mmWave Sensor", subtitle: mmwave ? "Motion" : "No Motion", icon: mmwave ? Icons.warning_amber_rounded : Icons.check_circle_outline, active: mmwave),
            const SizedBox(height: 10),
            _buildSensorTile(title: "Door Sensor", subtitle: door ? "Door Opened" : "Door Closed", icon: door ? Icons.sensor_door : Icons.door_front_door, active: door),
            const SizedBox(height: 30),
            _buildActionButton("VIEW CAMERA", Icons.videocam, () async {
              String url = "http://192.168.1.100";
              if (db != null) {
                final snapshot = await db!.child('settings/camera_url').get();
                url = snapshot.value?.toString() ?? url;
              }
              if (!context.mounted) return;
              Navigator.push(context, MaterialPageRoute(builder: (_) => CameraScreen(url: url)));
            }),
            const SizedBox(height: 15),
            if (userRole == "Owner" || userRole == "Family Member")
              _buildActionButton("TEST ALERT", Icons.notification_important, _toggleTestAlert),
            const SizedBox(height: 15),
            if (userRole == "Owner" || userRole == "Family Member")
              _buildActionButton("ALERT HISTORY", Icons.history, () {
                if (!context.mounted) return;
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AlertsScreen()));
              }),
            const SizedBox(height: 15),
            if (userRole == "Owner")
              _buildActionButton("SETTINGS", Icons.settings, () {
                if (!context.mounted) return;
                Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
              }),
            const SizedBox(height: 40),
            if (userRole == "Owner" || userRole == "Family Member")
              SizedBox(
                width: double.infinity,
                height: 65,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)), elevation: 8),
                  onPressed: triggerEmergencySOS,
                  child: const Text("EMERGENCY ALERT (SOS)", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
              ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildAnalyticsCard(String title, String value, IconData icon, Color color, {VoidCallback? onTap}) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(15), border: Border.all(color: color.withValues(alpha: 0.3), width: 1)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 10),
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              Text(title, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSensorTile({required String title, required String subtitle, required IconData icon, required bool active}) {
    return Container(
      decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(15)),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          leading: Icon(icon, color: active ? Colors.redAccent : Colors.greenAccent),
          title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          subtitle: Text(subtitle, style: const TextStyle(color: Colors.white60)),
        ),
      ),
    );
  }

  Widget _buildActionButton(String label, IconData icon, VoidCallback onTap) {
    return SizedBox(
      width: 220,
      height: 45,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2A2A2A), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))),
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(letterSpacing: 1.2, fontSize: 13)),
      ),
    );
  }
}
