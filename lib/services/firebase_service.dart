import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart';

class FirebaseService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final DatabaseReference _realtimeDb = FirebaseDatabase.instance.ref();

  // Firestore: Add alert history
  Future<void> addFirestoreAlert(String type, {String location = "Unknown"}) async {
    await _firestore.collection("alerts").add({
      "type": type,
      "location": location,
      "timestamp": FieldValue.serverTimestamp(),
    });
  }

  // Realtime Database Example: Update sensor status
  Future<void> updateSensorStatus(bool isMotionDetected) async {
    await _realtimeDb.child("security/sensors").update({
      "pir": isMotionDetected,
      "lastUpdate": ServerValue.timestamp,
    });
  }
}
