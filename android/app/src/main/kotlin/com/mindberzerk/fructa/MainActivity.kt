package com.mindberzerk.fructa

import android.os.Bundle
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Edge-to-edge on every Android version (Android 15+ forces it at targetSdk 35+).
        // Same effect as enableEdgeToEdge(); Flutter hands the bar sizes to SafeArea.
        WindowCompat.setDecorFitsSystemWindows(window, false)
        super.onCreate(savedInstanceState)
    }
}
