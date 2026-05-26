import 'package:cloud_firestore/cloud_firestore.dart';

class FirebaseService {

  final FirebaseFirestore firestore =
      FirebaseFirestore.instance;

  Future addAlert(String alert) async {

    await firestore.collection("alerts").add({
      "message": alert,
      "time": DateTime.now(),
    });
  }
}