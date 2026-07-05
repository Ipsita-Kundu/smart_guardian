import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref();
  bool _isSystemArmed = true;
  bool _fallDetectionEnabled = false;
  bool _voiceEmergencyEnabled = false;
  final TextEditingController _cameraController = TextEditingController(text: "http://192.168.1.100");
  final TextEditingController _emergencyContactController = TextEditingController(text: "+880123456789");

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final snapshot = await _dbRef.child('settings').get();
    if (snapshot.exists) {
      final data = Map<String, dynamic>.from(snapshot.value as Map);
      setState(() {
        _isSystemArmed = data['armed'] ?? true;
        _fallDetectionEnabled = data['fall_detection'] ?? false;
        _voiceEmergencyEnabled = data['voice_emergency'] ?? false;
        _cameraController.text = data['camera_url'] ?? "http://192.168.1.100";
        _emergencyContactController.text = data['emergency_contact'] ?? "+880123456789";
      });
    }
  }

  Future<void> _saveSettings() async {
    try {
      await _dbRef.child('settings').update({
        "armed": _isSystemArmed,
        "fall_detection": _fallDetectionEnabled,
        "voice_emergency": _voiceEmergencyEnabled,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text("Settings"),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("System Configuration", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E1E),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text("ARM SYSTEM", style: TextStyle(color: Colors.white)),
                    subtitle: const Text("Enable sensors and alerts", style: TextStyle(color: Colors.white60)),
                    value: _isSystemArmed,
                    activeThumbColor: Colors.greenAccent,
                    onChanged: (value) {
                      setState(() => _isSystemArmed = value);
                    },
                  ),
                  const Divider(color: Colors.white10),
                  SwitchListTile(
                    title: const Text("FALL DETECTION", style: TextStyle(color: Colors.white)),
                    subtitle: const Text("Automatic SOS on sudden fall", style: TextStyle(color: Colors.white60)),
                    value: _fallDetectionEnabled,
                    activeThumbColor: Colors.orangeAccent,
                    onChanged: (value) {
                      setState(() => _fallDetectionEnabled = value);
                    },
                  ),
                  const Divider(color: Colors.white10),
                  SwitchListTile(
                    title: const Text("VOICE EMERGENCY", style: TextStyle(color: Colors.white)),
                    subtitle: const Text("Trigger SOS by saying 'Help'", style: TextStyle(color: Colors.white60)),
                    value: _voiceEmergencyEnabled,
                    activeThumbColor: Colors.blueAccent,
                    onChanged: (value) {
                      setState(() => _voiceEmergencyEnabled = value);
                    },
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 25),
            const Text("Camera Stream URL", style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            TextField(
              controller: _cameraController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF1E1E1E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                hintText: "http://192.168.1.100/stream",
                hintStyle: const TextStyle(color: Colors.white24),
              ),
            ),

            const SizedBox(height: 20),
            const Text("Emergency Contact (SMS/WhatsApp)", style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            TextField(
              controller: _emergencyContactController,
              style: const TextStyle(color: Colors.white),
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF1E1E1E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                hintText: "+880123456789",
                hintStyle: const TextStyle(color: Colors.white24),
              ),
            ),

            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _saveSettings,
                child: const Text("SAVE SETTINGS", style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
