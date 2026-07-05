import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import '../../services/firebase_service.dart';
import '../login/login_screen.dart';
import '../camera/camera_screen.dart';
import '../alerts/alerts_screen.dart';
import '../settings/settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final DatabaseReference db = FirebaseDatabase.instance.ref();
  final securityRef = FirebaseDatabase.instance.ref('security');
  final FirebaseService _firebaseService = FirebaseService();

  String status = "SAFE";
  bool pir = false;
  bool mmwave = false;
  double batteryLevel = 0.85;
  bool isWifiConnected = true;
  
  bool _fallDetectionEnabled = false;
  bool _voiceEmergencyEnabled = false;
  final SpeechToText _speech = SpeechToText();
  bool _isListening = false;

  Timer? _countdownTimer;
  int _secondsLeft = 10;
  bool _isCountdownActive = false;
  String? _pendingAlertType;

  StreamSubscription<UserAccelerometerEvent>? _accelerometerSubscription;
  DateTime? _lastFallTrigger;

  @override
  void initState() {
    super.initState();
    _setupListeners();
    _setupFallDetection();
    _listenToBackgroundService();
  }

  void _listenToBackgroundService() {
    FlutterBackgroundService().on('fall_detected').listen((event) {
      if (mounted) {
        _handleFallDetected();
      }
    });
  }

  @override
  void dispose() {
    _speech.stop();
    _countdownTimer?.cancel();
    _accelerometerSubscription?.cancel();
    super.dispose();
  }

  void _setupListeners() {
    // Listen to Security Sensors
    securityRef.onValue.listen((event) {
      if (event.snapshot.value != null) {
        try {
          final data = Map<String, dynamic>.from(event.snapshot.value as Map);
          setState(() {
            status = data["status"] ?? "SAFE";
            if (data["sensors"] != null) {
              final sensors = Map<String, dynamic>.from(data["sensors"] as Map);
              pir = sensors["pir"] ?? false;
              mmwave = sensors["mmwave"] ?? false;
            } else {
              pir = data["pir"] ?? false;
              mmwave = data["mmwave"] ?? false;
            }
          });
        } catch (e) {
          debugPrint("Error parsing security data: $e");
        }
      }
    });

    // Listen to Settings for Fall Detection and Voice Emergency Toggle
    db.child('settings').onValue.listen((event) {
      if (event.snapshot.value != null) {
        final data = Map<String, dynamic>.from(event.snapshot.value as Map);
        final bool newFall = data['fall_detection'] ?? false;
        final bool newVoice = data['voice_emergency'] ?? false;

        setState(() {
          _fallDetectionEnabled = newFall;
          _voiceEmergencyEnabled = newVoice;
        });

        if (_voiceEmergencyEnabled) {
          _startVoiceListening();
        } else {
          _stopVoiceListening();
        }
      }
    });
  }

  void _startVoiceListening() async {
    if (!_voiceEmergencyEnabled || _isListening) return;

    try {
      bool available = await _speech.initialize(
        onStatus: (val) {
          if (!mounted) return;
          debugPrint('Speech Status: $val');
          if (val == 'done' || val == 'notListening') {
            if (mounted) setState(() => _isListening = false);
            // Re-start listening after a short delay if feature is still enabled
            Future.delayed(const Duration(seconds: 1), () {
              if (mounted && _voiceEmergencyEnabled && !_isListening) {
                _startVoiceListening();
              }
            });
          }
        },
        onError: (val) {
          debugPrint('Speech Error: $val');
          if (mounted) setState(() => _isListening = false);
        },
      );

      if (available && mounted) {
        setState(() => _isListening = true);
        await _speech.listen(
          onResult: (val) {
            String words = val.recognizedWords.toLowerCase();
            if (words.contains("help") || words.contains("emergency") || words.contains("sos")) {
              _handleVoiceEmergency();
            }
          },
        );
      }
    } catch (e) {
      debugPrint("Speech initialization failed: $e");
      if (mounted) setState(() => _isListening = false);
    }
  }

  void _stopVoiceListening() {
    _speech.stop();
    setState(() => _isListening = false);
  }

  void _handleVoiceEmergency() {
    if (_isCountdownActive) return;
    _startEmergencyCountdown("VOICE_EMERGENCY");
  }

  void _setupFallDetection() {
    _accelerometerSubscription = userAccelerometerEventStream().listen((UserAccelerometerEvent event) {
      if (!_fallDetectionEnabled) return;

      // Calculate the magnitude of acceleration
      // A typical fall creates a spike > 25-30 m/s^2
      double acceleration = (event.x * event.x) + (event.y * event.y) + (event.z * event.z);
      
      if (acceleration > 600) { // Approx 25 m/s^2 squared
        _handleFallDetected();
      }
    });
  }

  void _handleFallDetected() {
    // Prevent multiple triggers in a short window
    final now = DateTime.now();
    if (_lastFallTrigger != null && now.difference(_lastFallTrigger!).inSeconds < 15) return;
    
    _lastFallTrigger = now;
    
    if (_isCountdownActive) return;
    _startEmergencyCountdown("FALL_DETECTED");
  }

  void _startEmergencyCountdown(String alertType) {
    setState(() {
      _isCountdownActive = true;
      _secondsLeft = 10;
      _pendingAlertType = alertType;
    });

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsLeft > 1) {
        setState(() {
          _secondsLeft--;
        });
      } else {
        _cancelCountdown();
        triggerEmergencySOS(isFall: alertType == "FALL_DETECTED");
      }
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
    try {
      // 1. Get GPS Location
      Position? position;
      try {
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
              position = await Geolocator.getCurrentPosition(
                locationSettings: AndroidSettings(
                  accuracy: LocationAccuracy.high,
                  timeLimit: const Duration(seconds: 5),
                ),
              );
        }
      } catch (e) {
        debugPrint("Location error: $e");
      }

      String location = position != null 
          ? "Lat: ${position.latitude}, Lon: ${position.longitude}" 
          : "Location Unavailable";

      final timestamp = DateTime.now().toIso8601String();
      final userEmail = FirebaseAuth.instance.currentUser?.email ?? "Unknown";
      final alertType = isFall ? "FALL_DETECTED" : "SOS_EMERGENCY";

      // 2. Save Alert to Firebase
      await _firebaseService.addFirestoreAlert(alertType, location: location);
      await db.child("alerts").push().set({
        "type": alertType,
        "timestamp": timestamp,
        "location": location,
        "status": "ACTIVE",
        "user": userEmail,
      });

      // 3. Fetch Emergency Contact
      final settingsSnapshot = await db.child("settings").get();
      String emergencyPhone = "+880123456789"; 
      
      if (settingsSnapshot.exists) {
        final settingsData = Map<String, dynamic>.from(settingsSnapshot.value as Map);
        emergencyPhone = settingsData["emergency_contact"] ?? emergencyPhone;
      }

      final googleMapsUrl = position != null 
          ? "https://www.google.com/maps/search/?api=1&query=${position.latitude},${position.longitude}" 
          : "Location Unavailable";

      final message = "${isFall ? "FALL DETECTED!" : "EMERGENCY!"} Smart Guardian Alert\nUser: $userEmail\nLocation: $googleMapsUrl";
      
      final whatsappUrl = Uri.parse("whatsapp://send?phone=$emergencyPhone&text=${Uri.encodeComponent(message)}");
      
      if (await canLaunchUrl(whatsappUrl)) {
        await launchUrl(whatsappUrl);
      } else {
        final smsUrl = Uri.parse("sms:$emergencyPhone?body=${Uri.encodeComponent(message)}");
        if (await canLaunchUrl(smsUrl)) {
          await launchUrl(smsUrl);
        }
      }

      _showSnackBar("${isFall ? "FALL ALERT" : "SOS ALERT"} SENT!", isError: false);
    } catch (e) {
      _showSnackBar("Failed to send Alert: $e", isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _toggleTestAlert() async {
    try {
      final bool isCurrentlySafe = status == "SAFE";
      final String newStatus = isCurrentlySafe ? "ALERT" : "SAFE";

      // 1. Update Realtime Database (Both status and sensors)
      await securityRef.update({
        "status": newStatus,
        "sensors/pir": isCurrentlySafe,
        "sensors/mmwave": isCurrentlySafe,
      });

      // 2. Log to Firestore if it's an alert activation
      if (isCurrentlySafe) {
        await _firebaseService.addFirestoreAlert("TEST_ALERT", location: "Dashboard Manual Test");
      }

      _showSnackBar("Test Alert: ${isCurrentlySafe ? "ACTIVATED" : "DEACTIVATED"}", isError: !isCurrentlySafe);
    } catch (e) {
      _showSnackBar("Failed to toggle test alert: $e", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isAlert = status == "ALERT" || status == "INTRUSION" || status == "FALL_DETECTED" || status == "VOICE_EMERGENCY";

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text("Smart Guardian Dashboard"),
        actions: [
          IconButton(
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              if (!context.mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const LoginScreen()),
              );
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
            
            if (_isCountdownActive)
              _buildCountdownOverlay(),
            
            // System Status Card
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
                    isAlert ? "🚨 INTRUSION DETECTED" : "✅ SYSTEM SAFE",
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 15),
                  Text("PIR Sensor: ${pir ? "ACTIVE" : "IDLE"}", style: const TextStyle(color: Colors.white70)),
                  Text("mmWave Sensor: ${mmwave ? "ACTIVE" : "IDLE"}", style: const TextStyle(color: Colors.white70)),
                  Text("WiFi: ${isWifiConnected ? "CONNECTED" : "DISCONNECTED"}", style: const TextStyle(color: Colors.white70)),
                  Text("Battery: ${(batteryLevel * 100).toInt()}%", style: const TextStyle(color: Colors.white70)),
                  const Divider(color: Colors.white24, height: 20),
                  Text("Fall Detection: ${_fallDetectionEnabled ? "ON" : "OFF"}", style: TextStyle(color: _fallDetectionEnabled ? Colors.orangeAccent : Colors.white38, fontSize: 12)),
                  Text("Voice SOS: ${_voiceEmergencyEnabled ? "ON" : "OFF"}", style: TextStyle(color: _voiceEmergencyEnabled ? Colors.blueAccent : Colors.white38, fontSize: 12)),
                ],
              ),
            ),

            const SizedBox(height: 30),

            // Sensor Detail Tiles
            _buildSensorTile(
              title: "PIR Sensor",
              subtitle: pir ? "Motion Detected" : "No Motion",
              icon: pir ? Icons.warning_amber_rounded : Icons.check_circle_outline,
              active: pir,
            ),
            const SizedBox(height: 10),
            _buildSensorTile(
              title: "mmWave Sensor",
              subtitle: mmwave ? "Human Presence" : "No Presence",
              icon: mmwave ? Icons.warning_amber_rounded : Icons.check_circle_outline,
              active: mmwave,
            ),

            const SizedBox(height: 30),

            // Navigation Action Buttons
            _buildActionButton("VIEW CAMERA", Icons.videocam, () async {
              final snapshot = await db.child('settings/camera_url').get();
              final url = snapshot.value?.toString() ?? "http://192.168.1.100";
              if (!context.mounted) return;
              Navigator.push(context, MaterialPageRoute(builder: (_) => CameraScreen(url: url)));
            }),
            const SizedBox(height: 15),
            _buildActionButton("TEST ALERT", Icons.notification_important, _toggleTestAlert),
            const SizedBox(height: 15),
            _buildActionButton("ALERT HISTORY", Icons.history, () {
              if (!context.mounted) return;
              Navigator.push(context, MaterialPageRoute(builder: (_) => const AlertsScreen()));
            }),
            const SizedBox(height: 15),
            _buildActionButton("SETTINGS", Icons.settings, () {
              if (!context.mounted) return;
              Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
            }),

            const SizedBox(height: 40),

            // SOS EMERGENCY BUTTON
            SizedBox(
              width: double.infinity,
              height: 65,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  elevation: 8,
                ),
                onPressed: triggerEmergencySOS,
                child: const Text(
                  "EMERGENCY ALERT (SOS)",
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildSensorTile({required String title, required String subtitle, required IconData icon, required bool active}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(15),
      ),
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
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF2A2A2A),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(letterSpacing: 1.2, fontSize: 13)),
      ),
    );
  }
}
