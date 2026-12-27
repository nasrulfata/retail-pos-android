package com.retailpos.retail_pos

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ThermalPrinterHandler.CHANNEL
        ).setMethodCallHandler(ThermalPrinterHandler(this))
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            FileExportHandler.CHANNEL
        ).setMethodCallHandler(FileExportHandler(this))
    }
}
