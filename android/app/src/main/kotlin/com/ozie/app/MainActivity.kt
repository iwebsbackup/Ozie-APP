package com.ozie.app

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Screenshot, screen recording aur recents preview block
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}