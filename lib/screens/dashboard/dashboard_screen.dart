import 'package:flutter/material.dart';
import '../camera/camera_screen.dart';
import '../alerts/alerts_screen.dart';
import '../settings/settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {

  bool intrusion = false;

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      appBar: AppBar(
        title: const Text("Smart Guardian Dashboard"),
      ),

      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: intrusion ? Colors.red : Colors.green,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [

                  Text(
                    intrusion
                        ? "🚨 INTRUSION DETECTED"
                        : "✅ SYSTEM SAFE",
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 20),

                  const Text("PIR Sensor: ACTIVE"),
                  const Text("mmWave Sensor: ACTIVE"),
                  const Text("WiFi: CONNECTED"),
                  const Text("Battery: 85%"),
                ],
              ),
            ),

            const SizedBox(height: 30),

            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CameraScreen(),
                  ),
                );
              },
              child: const Text("VIEW CAMERA"),
            ),

            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: () {
                setState(() {
                  intrusion = !intrusion;
                });
              },
              child: const Text("TEST ALERT"),
            ),

            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const AlertsScreen(),
                  ),
                );
              },
              child: const Text("ALERT HISTORY"),
            ),

            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              },
              child: const Text("SETTINGS"),
            ),
          ],
        ),
      ),
    );
  }
}