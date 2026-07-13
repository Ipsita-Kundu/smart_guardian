package com.example.smart_guardian

import android.os.Bundle
import com.google.firebase.appdistribution.FirebaseAppDistribution
import com.google.firebase.appdistribution.InterruptionLevel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.example.smart_guardian.R

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.smart_guardian/feedback"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        // Option A: Show a persistent notification for feedback
        try {
            FirebaseAppDistribution.getInstance().showFeedbackNotification(
                R.string.additionalFormText,
                InterruptionLevel.HIGH
            )
        } catch (e: Exception) {
            // SDK might not be available in debug variants or before sync
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Option B: Custom Trigger - Allow triggering feedback from Flutter
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "showFeedback") {
                try {
                    FirebaseAppDistribution.getInstance().startFeedback(R.string.feedbackMessage)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("SDK_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
