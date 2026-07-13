import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_database/firebase_database.dart';
import '../../main.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final DatabaseReference _dbRef;
  bool _isSystemArmed = true;
  bool _fallDetectionEnabled = false;
  bool _voiceEmergencyEnabled = false;
  double _fallSensitivity = 600.0;
  double _pirSensitivity = 5.0;
  final TextEditingController _cameraController = TextEditingController();
  final TextEditingController _emergencyContactController = TextEditingController();
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initializeDatabase();
    _loadSettings();
  }

  void _initializeDatabase() {
    const String dbUrl = "https://smart-guardian-35816-default-rtdb.asia-southeast1.firebasedatabase.app";
    _dbRef = FirebaseDatabase.instanceFor(
      app: FirebaseDatabase.instance.app,
      databaseURL: dbUrl,
    ).ref();
  }

  Future<void> _loadSettings() async {
    try {
      final snapshot = await _dbRef.child('settings').get();
      if (snapshot.exists) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        setState(() {
          _isSystemArmed = data['armed'] ?? true;
          _fallDetectionEnabled = data['fall_detection'] ?? false;
          _voiceEmergencyEnabled = data['voice_emergency'] ?? false;
          _fallSensitivity = (data['fall_sensitivity'] ?? 600.0).toDouble();
          _pirSensitivity = (data['pir_sensitivity'] ?? 5.0).toDouble();
          _cameraController.text = data['camera_url'] ?? "http://192.168.1.100";
          _emergencyContactController.text = data['emergency_contact'] ?? "+917031622335";
          _isLoading = false;
        });
      } else {
        setState(() {
          _cameraController.text = "http://192.168.1.100";
          _emergencyContactController.text = "+917031622335";
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading settings: $e");
      setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSettings() async {
    try {
      await _dbRef.child('settings').update({
        "armed": _isSystemArmed,
        "fall_detection": _fallDetectionEnabled,
        "voice_emergency": _voiceEmergencyEnabled,
        "fall_sensitivity": _fallSensitivity,
        "pir_sensitivity": _pirSensitivity,
        "camera_url": _cameraController.text,
        "emergency_contact": _emergencyContactController.text,
      });
      
      // Also update the security status if disarmed
      if (!_isSystemArmed) {
        await _dbRef.child('security').update({"status": "SAFE"});
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Settings Saved Successfully"), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error saving settings: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  static const platform = MethodChannel('com.example.smart_guardian/feedback');

  Future<void> _sendFeedback() async {
    try {
      await platform.invokeMethod('showFeedback');
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Feedback tool only available in release builds: ${e.message}"), backgroundColor: Colors.orange),
        );
      }
    }
  }

  void _showLegalDialog(BuildContext context, String title, String content) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(content)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("CLOSE")),
        ],
      ),
    );
  }

  Widget _buildCalibrationSlider({
    required String title,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required String unit,
    required ValueChanged<double> onChanged,
    required String helpText,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              Text("${value.toInt()} $unit", style: const TextStyle(color: Colors.blueAccent)),
            ],
          ),
          Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
          Text(
            helpText,
            style: const TextStyle(fontSize: 10, color: Colors.white38),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text("Settings")),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text("Settings"),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Appearance", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  RadioListTile<ThemeMode>(
                    title: const Text("Light Mode"),
                    value: ThemeMode.light,
                    groupValue: SmartGuardianApp.of(context).themeMode,
                    onChanged: (ThemeMode? value) {
                      if (value != null) SmartGuardianApp.of(context).setThemeMode(value);
                    },
                  ),
                  RadioListTile<ThemeMode>(
                    title: const Text("Dark Mode"),
                    value: ThemeMode.dark,
                    groupValue: SmartGuardianApp.of(context).themeMode,
                    onChanged: (ThemeMode? value) {
                      if (value != null) SmartGuardianApp.of(context).setThemeMode(value);
                    },
                  ),
                  RadioListTile<ThemeMode>(
                    title: const Text("System Default"),
                    value: ThemeMode.system,
                    groupValue: SmartGuardianApp.of(context).themeMode,
                    onChanged: (ThemeMode? value) {
                      if (value != null) SmartGuardianApp.of(context).setThemeMode(value);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            const Text("Legal & Information", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.description, color: Colors.blueAccent),
                    title: const Text("Terms of Service"),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => _showLegalDialog(context, "Terms of Service", "By using Smart Guardian, you agree to... [Insert your TOS here]"),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.privacy_tip, color: Colors.greenAccent),
                    title: const Text("Privacy Policy"),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => _showLegalDialog(context, "Privacy Policy", "Smart Guardian collects location data only for SOS functionality... [Insert your Privacy Policy here]"),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),
            const Text("Support & Feedback", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                leading: const Icon(Icons.feedback, color: Colors.blueAccent),
                title: const Text("Send Feedback to Developers"),
                subtitle: const Text("Includes system logs and a screenshot"),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: _sendFeedback,
              ),
            ),

            const SizedBox(height: 25),
            const Text("System Configuration", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text("ARM SYSTEM"),
                    subtitle: const Text("Enable sensors and alerts"),
                    value: _isSystemArmed,
                    onChanged: (value) {
                      setState(() => _isSystemArmed = value);
                    },
                  ),
                  const Divider(),
                  SwitchListTile(
                    title: const Text("FALL DETECTION"),
                    subtitle: const Text("Automatic SOS on sudden fall"),
                    value: _fallDetectionEnabled,
                    onChanged: (value) {
                      setState(() => _fallDetectionEnabled = value);
                    },
                  ),
                  const Divider(),
                  SwitchListTile(
                    title: const Text("VOICE EMERGENCY"),
                    subtitle: const Text("Trigger SOS by saying 'Help'"),
                    value: _voiceEmergencyEnabled,
                    onChanged: (value) {
                      setState(() => _voiceEmergencyEnabled = value);
                    },
                  ),
                  if (_fallDetectionEnabled) ...[
                    const Divider(),
                    _buildCalibrationSlider(
                      title: "FALL SENSITIVITY",
                      value: _fallSensitivity,
                      min: 300,
                      max: 1500,
                      divisions: 12,
                      unit: "G",
                      onChanged: (val) => setState(() => _fallSensitivity = val),
                      helpText: "Lower = More Sensitive. Higher = Less false alarms.",
                    ),
                  ],
                  const Divider(),
                  _buildCalibrationSlider(
                    title: "PIR SENSITIVITY",
                    value: _pirSensitivity,
                    min: 1,
                    max: 10,
                    divisions: 9,
                    unit: "lvl",
                    onChanged: (val) => setState(() => _pirSensitivity = val),
                    helpText: "Adjust range of motion detection.",
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 25),
            const Text("Camera Stream URL"),
            const SizedBox(height: 8),
            TextField(
              controller: _cameraController,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: "http://192.168.1.100/stream",
              ),
            ),

            const SizedBox(height: 20),
            const Text("Emergency Contact (SMS/WhatsApp)"),
            const SizedBox(height: 8),
            TextField(
              controller: _emergencyContactController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: "+917031622335",
              ),
            ),

            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _saveSettings,
                child: const Text("SAVE SETTINGS", style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 30),
            const Center(
              child: Column(
                children: [
                  Text("Smart Guardian v1.0.0 (Release Candidate)", style: TextStyle(color: Colors.white30, fontSize: 12)),
                  SizedBox(height: 4),
                  Text("Connected to: smart-guardian-35816", style: TextStyle(color: Colors.white24, fontSize: 10)),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

