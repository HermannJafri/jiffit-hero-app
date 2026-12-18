package com.jiffit.jiffit_hero_app

import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val ENGINE_ID = "jiffit_hero_engine"
    }

    /**
     * One Flutter engine for the life of the process, not of this screen.
     *
     * Swiping the app away from Recents destroys the activity, and by default
     * the engine with it — and the engine is where the Dart code that uploads
     * the hero's location lives. The duty foreground service kept running and
     * kept the process alive, but nothing was sending the fixes any more, so
     * ten minutes later the hero showed as "No location" and dispatch measured
     * them from wherever they last were. Kept here, the engine outlives the
     * activity: location, the socket and booking offers carry on, and opening
     * the app again shows it exactly as it was.
     */
    override fun provideFlutterEngine(context: Context): FlutterEngine {
        FlutterEngineCache.getInstance().get(ENGINE_ID)?.let { return it }
        // Plugins are registered by the engine's constructor.
        val engine = FlutterEngine(context.applicationContext)
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ENGINE_ID, engine)
        return engine
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    private val channelName = "jiffit/system_audio"
    private val bookingAlertsChannelId = "booking_alerts_v3_full_screen"
    private var systemAudioChannel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var audioAccessNotifyRunnable: Runnable? = null
    private var audioAccessReceiverRegistered = false
    private val audioAccessReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            notifyAudioAccessChanged()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        prepareBookingAlertWindow()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        prepareBookingAlertWindow()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        systemAudioChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        systemAudioChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getRingerMode" -> {
                    result.success(getEffectiveRingerMode())
                }
                "prepareBookingAlertWindow" -> {
                    prepareBookingAlertWindow()
                    result.success(null)
                }
                "clearBookingAlertWindow" -> {
                    clearBookingAlertWindow()
                    result.success(null)
                }
                "canUseFullScreenIntent" -> {
                    result.success(canUseFullScreenIntent())
                }
                "canSendLoudNotifications" -> {
                    result.success(canSendLoudNotifications())
                }
                "openFullScreenIntentSettings" -> {
                    openFullScreenIntentSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        registerAudioAccessReceiver()
    }

    // The engine stays when this activity goes, so nothing on it may keep
    // pointing at a window that no longer exists. Dart calls in the meantime
    // get "not implemented" and the next activity sets the handler again.
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        systemAudioChannel?.setMethodCallHandler(null)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        unregisterAudioAccessReceiver()
        audioAccessNotifyRunnable?.let { mainHandler.removeCallbacks(it) }
        audioAccessNotifyRunnable = null
        systemAudioChannel = null
        super.onDestroy()
    }

    private fun registerAudioAccessReceiver() {
        if (audioAccessReceiverRegistered) return

        val filter = IntentFilter().apply {
            addAction(AudioManager.RINGER_MODE_CHANGED_ACTION)
            addAction("android.media.VOLUME_CHANGED_ACTION")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                addAction(NotificationManager.ACTION_INTERRUPTION_FILTER_CHANGED)
                addAction(NotificationManager.ACTION_NOTIFICATION_POLICY_CHANGED)
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(audioAccessReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(audioAccessReceiver, filter)
        }
        audioAccessReceiverRegistered = true
    }

    private fun unregisterAudioAccessReceiver() {
        if (!audioAccessReceiverRegistered) return
        try {
            unregisterReceiver(audioAccessReceiver)
        } catch (_: IllegalArgumentException) {
        }
        audioAccessReceiverRegistered = false
    }

    private fun notifyAudioAccessChanged() {
        audioAccessNotifyRunnable?.let { mainHandler.removeCallbacks(it) }
        val runnable = Runnable {
            systemAudioChannel?.invokeMethod("audioAccessChanged", null)
        }
        audioAccessNotifyRunnable = runnable
        mainHandler.postDelayed(runnable, 250)
    }

    private fun getEffectiveRingerMode(): String {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val notificationManager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val dndAllowsAll = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            notificationManager.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL ||
                notificationManager.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_UNKNOWN
        } else {
            true
        }
        val ringVolume = am.getStreamVolume(AudioManager.STREAM_RING)
        val notificationVolume = am.getStreamVolume(AudioManager.STREAM_NOTIFICATION)
        return when {
            !dndAllowsAll -> "silent"
            am.ringerMode == AudioManager.RINGER_MODE_SILENT -> "silent"
            am.ringerMode == AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
            ringVolume <= 0 || notificationVolume <= 0 -> "silent"
            am.ringerMode == AudioManager.RINGER_MODE_NORMAL -> "normal"
            else -> "unknown"
        }
    }

    private fun prepareBookingAlertWindow() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            keyguard.requestDismissKeyguard(this, null)
        }

        @Suppress("DEPRECATION")
        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        )
    }

    private fun clearBookingAlertWindow() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(false)
            setTurnScreenOn(false)
        }

        @Suppress("DEPRECATION")
        window.clearFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        )
    }

    private fun canUseFullScreenIntent(): Boolean {
        return if (Build.VERSION.SDK_INT >= 34) {
            val notificationManager =
                getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.canUseFullScreenIntent()
        } else {
            true
        }
    }

    private fun canSendLoudNotifications(): Boolean {
        val notificationManager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !notificationManager.areNotificationsEnabled()) {
            return false
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = notificationManager.getNotificationChannel(bookingAlertsChannelId)
            if (channel != null) {
                return channel.importance >= NotificationManager.IMPORTANCE_HIGH && channel.sound != null
            }
        }

        return true
    }

    private fun openFullScreenIntentSettings() {
        if (Build.VERSION.SDK_INT >= 34) {
            val intent = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                data = Uri.parse("package:$packageName")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } else {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:$packageName")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        }
    }
}
