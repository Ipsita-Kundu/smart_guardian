import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

class FirebaseService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  
  // Lazy-initialize RTDB only on mobile platforms
  DatabaseReference? get _realtimeDb {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) {
      return null;
    }
    return FirebaseDatabase.instance.ref();
  }

  // Device Management
  Stream<DatabaseEvent>? getDevicesStream() {
    return _realtimeDb?.child("devices").onValue;
  }

  // User Profile
  Future<void> updateDisplayName(String name) async {
    await _auth.currentUser?.updateDisplayName(name);
    // Use set with merge: true to ensure the document exists
    await _firestore.collection("users").doc(_auth.currentUser?.uid).set({
      "displayName": name,
    }, SetOptions(merge: true));
  }

  Future<String?> uploadProfilePicture(File imageFile) async {
    final user = _auth.currentUser;
    if (user == null) return null;

    try {
      final ref = _storage.ref().child("profile_pictures/${user.uid}.jpg");
      
      // Explicitly set metadata to ensure Firebase processes the image correctly
      final metadata = SettableMetadata(contentType: 'image/jpeg');
      
      await ref.putFile(imageFile, metadata);
      final url = await ref.getDownloadURL();
      
      // Update Firebase Auth Profile
      await user.updatePhotoURL(url);
      await user.reload(); // Force local user object to refresh
      
      // Update Firestore User Document using set(merge: true) to prevent "Not Found" errors
      await _firestore.collection("users").doc(user.uid).set({
        "photoURL": url,
        "updatedAt": FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      
      return url;
    } catch (e) {
      debugPrint("Firebase Storage Error: $e");
      rethrow;
    }
  }

  // Presence API: Set user status to online/offline
  void setupPresence() {
    final db = _realtimeDb;
    if (db == null) return;

    final user = _auth.currentUser;
    if (user == null) return;

    final statusRef = db.child("status/${user.uid}");

    db.child(".info/connected").onValue.listen((event) {
      if (event.snapshot.value == false) {
        return;
      }

      statusRef.onDisconnect().set({
        "state": "offline",
        "lastChanged": ServerValue.timestamp,
      }).then((_) {
        statusRef.set({
          "state": "online",
          "lastChanged": ServerValue.timestamp,
        });
      });
    });
  }

  // Firestore: Add alert history
  Future<void> addFirestoreAlert(String type, {String location = "Unknown", String? userEmail}) async {
    await _firestore.collection("alerts").add({
      "type": type,
      "location": location,
      "user": userEmail ?? _auth.currentUser?.email ?? "Unknown",
      "timestamp": FieldValue.serverTimestamp(),
    });
  }

  // Realtime Database: Update sensor status
  Future<void> updateSensorStatus(bool isMotionDetected) async {
    final db = _realtimeDb;
    if (db == null) return;
    
    await db.child("security/sensors").update({
      "pir": isMotionDetected,
      "lastUpdate": ServerValue.timestamp,
    });
  }

  // Realtime Database: Listen to sensor changes
  Stream<DatabaseEvent>? getSensorStream() {
    return _realtimeDb?.child("security/sensors").onValue;
  }
}
