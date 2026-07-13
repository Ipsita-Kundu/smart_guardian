import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'alerts_analytics_screen.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  final CollectionReference _alertsRef = FirebaseFirestore.instance.collection('alerts');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text("Alert History"),
        actions: [
          IconButton(
            icon: const Icon(Icons.bar_chart),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AlertsAnalyticsScreen()),
              );
            },
            tooltip: "View Trends",
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _alertsRef.orderBy('timestamp', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}", style: const TextStyle(color: Colors.white)));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text("No alerts found.", style: TextStyle(color: Colors.white60)),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(10),
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              final doc = snapshot.data!.docs[index];
              final alert = doc.data() as Map<String, dynamic>;
              
              final type = alert['type'] ?? 'UNKNOWN ALERT';
              final timestamp = alert['timestamp'];
              final location = alert['location'] ?? 'No location';
              final userEmail = alert['user'] ?? 'Unknown User';
              
              String formattedDate = "Unknown Date";
              try {
                if (timestamp != null) {
                  DateTime dt;
                  if (timestamp is Timestamp) {
                    dt = timestamp.toDate();
                  } else if (timestamp is String) {
                    dt = DateTime.parse(timestamp);
                  } else {
                    dt = DateTime.now();
                  }
                  formattedDate = DateFormat('MMM dd, yyyy - hh:mm a').format(dt);
                }
              } catch (e) {
                formattedDate = "Date error";
              }

              return Dismissible(
                key: Key(doc.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  color: Colors.red,
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                onDismissed: (direction) {
                  _alertsRef.doc(doc.id).delete();
                },
                child: Card(
                  color: const Color(0xFF1E1E1E),
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  child: Material(
                    color: Colors.transparent,
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Colors.redAccent,
                        child: Icon(Icons.warning, color: Colors.white),
                      ),
                      title: Text(
                        type.toString().replaceAll('_', ' '),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 5),
                          Text(formattedDate, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          Text("Triggered by: $userEmail", style: const TextStyle(color: Colors.blueAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                          Text("Location: $location", style: const TextStyle(color: Colors.white60, fontSize: 11)),
                        ],
                      ),
                      isThreeLine: true,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
