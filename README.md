# 🛡️ Smart Guardian

Smart Guardian is an IoT-based Smart Home Security System designed to provide real-time monitoring, intrusion detection, and remote home surveillance through a Flutter mobile application integrated with ESP32 devices, MQTT communication, and Firebase services.

## 📱 Overview

Smart Guardian enables users to monitor their home security system remotely, receive instant alerts, view security events, and interact with connected IoT devices through an intuitive mobile interface.

## ✨ Features

### 🔐 Authentication
- Secure user login
- Firebase Authentication integration
- Session management

### 🏠 Smart Home Monitoring
- Real-time device status monitoring
- Connected IoT device management
- Remote access to security data

### 📹 Camera Integration
- ESP32-CAM support
- Live monitoring capabilities
- Remote surveillance access

### 🚨 Security Alerts
- Intrusion detection notifications
- Real-time alert generation
- Alert history tracking

### ☁️ Cloud Integration
- Firebase Authentication
- Cloud Firestore Database
- Real-time data synchronization

### 📡 MQTT Communication
- MQTT-based device communication
- Real-time data exchange
- HiveMQ broker integration

## 🏗️ System Architecture

```text
ESP32 / ESP32-CAM Devices
            │
            ▼
      MQTT Broker
        (HiveMQ)
            │
            ▼
     Flutter Mobile App
            │
            ▼
      Firebase Services
            │
            ▼
 Real-Time Monitoring & Alerts
```

## 🛠️ Technology Stack

| Technology | Purpose |
|------------|---------|
| Flutter | Mobile Application Development |
| Dart | Programming Language |
| Firebase Authentication | User Authentication |
| Cloud Firestore | Cloud Database |
| ESP32 | IoT Controller |
| ESP32-CAM | Camera Streaming |
| MQTT (HiveMQ) | Device Communication |

## 📂 Project Structure

```text
smart_guardian/
│
├── android/
├── ios/
├── lib/
│   ├── screens/
│   ├── services/
│   ├── widgets/
│   ├── models/
│   └── main.dart
│
├── assets/
├── pubspec.yaml
└── README.md
```

## 🚀 Installation

### 1. Clone Repository

```bash
git clone https://github.com/Ipsita-Kundu/smart_guardian.git
cd smart_guardian
```

### 2. Install Dependencies

```bash
flutter pub get
```

### 3. Firebase Setup

- Create a Firebase project.
- Enable Authentication.
- Enable Firestore Database.
- Download `google-services.json`.
- Place it inside:

```text
android/app/google-services.json
```

### 4. Run Application

```bash
flutter run
```

## 📦 Build APK

Generate a release APK:

```bash
flutter build apk --release
```

APK location:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## 🔒 Security Features

- Secure Authentication
- Cloud-Based Data Storage
- Real-Time Monitoring
- Intrusion Detection Alerts
- Remote Access Control

## 🎯 Future Enhancements

- Push Notifications
- Facial Recognition
- Multiple Camera Support
- AI-Based Threat Detection
- Smart Device Automation

## 👩‍💻 Developer

**Ipsita Kundu**

GitHub:  
https://github.com/Ipsita-Kundu

## 📄 License

This project is developed for educational, academic, and research purposes.

---

### Smart Guardian
**Protecting Homes with Smart IoT Security**
