import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';

class DeviceListScreen extends StatefulWidget {
  const DeviceListScreen({super.key});

  @override
  State<DeviceListScreen> createState() => _DeviceListScreenState();
}

class _DeviceListScreenState extends State<DeviceListScreen> {
  DatabaseReference? _devicesRef;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initializeDatabase();
  }

  void _initializeDatabase() {
    final String dbUrl = "https://smart-guardian-35816-default-rtdb.asia-southeast1.firebasedatabase.app";
    _devicesRef = FirebaseDatabase.instanceFor(
      app: FirebaseAuth.instance.app,
      databaseURL: dbUrl,
    ).ref().child('devices');
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text("Connected Devices"),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : StreamBuilder<DatabaseEvent>(
              stream: _devicesRef?.onValue,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text("Error: ${snapshot.error}", style: const TextStyle(color: Colors.white)));
                }

                if (!snapshot.hasData || snapshot.data?.snapshot.value == null) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.devices_other, size: 64, color: Colors.white24),
                        SizedBox(height: 16),
                        Text("No devices found", style: TextStyle(color: Colors.white54)),
                      ],
                    ),
                  );
                }

                Map<dynamic, dynamic> devices = snapshot.data!.snapshot.value as Map<dynamic, dynamic>;
                List<String> keys = devices.keys.cast<String>().toList();

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: keys.length,
                  itemBuilder: (context, index) {
                    final key = keys[index];
                    final device = Map<String, dynamic>.from(devices[key] as Map);
                    final bool isOnline = device['online'] ?? false;
                    final String type = device['type'] ?? 'unknown';

                    return Card(
                      color: const Color(0xFF1E1E1E),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: (isOnline ? Colors.green : Colors.grey).withOpacity(0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _getDeviceIcon(type),
                            color: isOnline ? Colors.greenAccent : Colors.grey,
                          ),
                        ),
                        title: Text(
                          device['name'] ?? "Unknown Device",
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          "Type: ${type.toUpperCase()}",
                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: isOnline ? Colors.greenAccent : Colors.redAccent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isOnline ? "ONLINE" : "OFFLINE",
                              style: TextStyle(
                                color: isOnline ? Colors.greenAccent : Colors.redAccent,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }

  IconData _getDeviceIcon(String type) {
    switch (type.toLowerCase()) {
      case 'gateway':
        return Icons.router;
      case 'sensor':
        return Icons.sensors;
      case 'camera':
        return Icons.videocam;
      default:
        return Icons.device_unknown;
    }
  }
}
