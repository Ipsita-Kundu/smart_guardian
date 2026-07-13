import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

class AuthService {
  final FirebaseAuth auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<void> login(String email, String password) async {
    try {
      await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'invalid-credential') {
        throw 'Invalid email or password.';
      } else if (e.code == 'user-disabled') {
        throw 'This user account has been disabled.';
      } else if (e.code == 'too-many-requests') {
        throw 'Too many attempts. Please try again later.';
      }
      rethrow;
    }
  }

  Future<void> signup(String email, String password, {String role = 'Guest'}) async {
    UserCredential userCredential;
    try {
      userCredential = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      debugPrint("Firebase Auth Error: ${e.code} - ${e.message}");
      rethrow;
    }

    try {
      if (userCredential.user != null) {
        await _firestore.collection('users').doc(userCredential.user!.uid).set({
          'uid': userCredential.user!.uid,
          'email': email,
          'role': role,
          'createdAt': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 10), onTimeout: () {
          debugPrint("Firestore Timeout: Could not save user role. Check Firestore rules or connectivity.");
          throw TimeoutException("Firestore operation timed out");
        });
      }
    } catch (e) {
      debugPrint("Firestore Error (User Role): $e");
      // If it's a timeout or rule error, we still want the user to proceed if Auth succeeded
    }
  }

  Future<String> getUserRole() async {
    User? user = auth.currentUser;
    if (user != null) {
      DocumentSnapshot doc = await _firestore.collection('users').doc(user.uid).get();
      if (doc.exists) {
        return (doc.data() as Map<String, dynamic>)['role'] ?? 'Guest';
      }
    }
    return 'Guest';
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        throw 'No user found with this email.';
      } else if (e.code == 'invalid-email') {
        throw 'Invalid email format.';
      }
      rethrow;
    }
  }
}
