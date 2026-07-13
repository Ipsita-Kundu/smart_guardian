import 'package:flutter/foundation.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

class MQTTService {

  final client = MqttServerClient(
    'broker.hivemq.com',
    'flutter_client',
  );

  Future connect() async {

    client.port = 1883;
    client.keepAlivePeriod = 20;

    await client.connect();

    debugPrint("MQTT Connected");
  }

  void subscribe() {

    client.subscribe(
      'home/security/status',
      MqttQos.atLeastOnce,
    );
  }

  void publish(String message) {

    final builder = MqttClientPayloadBuilder();

    builder.addString(message);

    client.publishMessage(
      'home/security/control',
      MqttQos.atLeastOnce,
      builder.payload!,
    );
  }
}