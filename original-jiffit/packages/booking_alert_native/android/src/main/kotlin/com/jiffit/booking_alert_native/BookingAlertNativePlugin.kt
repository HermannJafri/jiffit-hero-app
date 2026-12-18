package com.jiffit.booking_alert_native

import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class BookingAlertNativePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "booking_alert_native")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startRinging" -> {
                BookingRingtoneService.start(
                    context = context,
                    bookingId = call.argument<String>("bookingId") ?: "",
                    customerName = call.argument<String>("customerName") ?: "New Booking",
                    serviceCategory = call.argument<String>("serviceCategory") ?: "Service",
                    serviceAddress = call.argument<String>("serviceAddress") ?: "",
                    durationMs = call.argument<Int>("durationMs")?.toLong() ?: 60000L,
                    soundPath = call.argument<String>("soundPath"),
                )
                result.success(null)
            }
            "stopRinging" -> {
                BookingRingtoneService.stop(context)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }
}
