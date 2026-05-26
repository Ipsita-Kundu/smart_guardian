import 'package:flutter/material.dart';

class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {

    List alerts = [
      "Intrusion detected - 10:45 PM",
      "Motion detected - 9:15 PM",
      "System armed - 8:00 PM",
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text("Alert History"),
      ),

      body: ListView.builder(
        itemCount: alerts.length,
        itemBuilder: (context, index) {

          return ListTile(
            leading: const Icon(
              Icons.warning,
              color: Colors.red,
            ),
            title: Text(alerts[index]),
          );
        },
      ),
    );
  }
}