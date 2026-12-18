package com.jiffit.booking_alert_native

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import androidx.core.app.NotificationCompat
import java.io.File

class BookingRingtoneService : Service() {
    private var player: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var audioManager: AudioManager? = null
    private var focusRequest: AudioFocusRequest? = null
    private val handler = Handler(Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val bookingId = intent?.getStringExtra(EXTRA_BOOKING_ID).orEmpty()
        val customerName = intent?.getStringExtra(EXTRA_CUSTOMER_NAME) ?: "New Booking"
        val serviceCategory = intent?.getStringExtra(EXTRA_SERVICE_CATEGORY) ?: "Service"
        val serviceAddress = intent?.getStringExtra(EXTRA_SERVICE_ADDRESS).orEmpty()
        val durationMs = intent?.getLongExtra(EXTRA_DURATION_MS, 60000L) ?: 60000L
        val soundPath = intent?.getStringExtra(EXTRA_SOUND_PATH)

        createChannel()
        startForeground(
            NOTIFICATION_ID,
            buildNotification(bookingId, customerName, serviceCategory, serviceAddress),
        )
        startAudio(soundPath)
        startVibration()

        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({ stopSelf() }, durationMs.coerceIn(1L, 60000L))
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        stopAudio()
        stopVibration()
        super.onDestroy()
    }

    // `soundPath` is an absolute file path to a dashboard-configured custom
    // ringtone cached by the Flutter side (SoundCacheService). Null, blank,
    // or a path that no longer exists on disk falls back to the bundled
    // `res/raw/jiffit_booking` resource exactly as before.
    private fun startAudio(soundPath: String? = null) {
        if (player?.isPlaying == true) return

        val useCustomFile = !soundPath.isNullOrBlank() && File(soundPath).exists()
        val resId = if (useCustomFile) 0 else resources.getIdentifier(SOUND_NAME, "raw", packageName)
        if (!useCustomFile && resId == 0) return

        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        try {
            audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                    .setAudioAttributes(attrs)
                    .setOnAudioFocusChangeListener { }
                    .build()
                audioManager?.requestAudioFocus(focusRequest!!)
            } else {
                @Suppress("DEPRECATION")
                audioManager?.requestAudioFocus(
                    null,
                    AudioManager.STREAM_ALARM,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
                )
            }

            if (useCustomFile) {
                player = MediaPlayer().apply {
                    setAudioAttributes(attrs)
                    setDataSource(soundPath)
                    isLooping = true
                    setVolume(1f, 1f)
                    prepare()
                    start()
                }
            } else {
                val afd = resources.openRawResourceFd(resId)
                player = MediaPlayer().apply {
                    setAudioAttributes(attrs)
                    setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                    isLooping = true
                    setVolume(1f, 1f)
                    prepare()
                    start()
                }
                afd.close()
            }
        } catch (_: Exception) {
            stopAudio()
        }
    }

    private fun stopAudio() {
        try {
            player?.stop()
        } catch (_: Exception) {}
        try {
            player?.release()
        } catch (_: Exception) {}
        player = null

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focusRequest?.let { audioManager?.abandonAudioFocusRequest(it) }
            } else {
                @Suppress("DEPRECATION")
                audioManager?.abandonAudioFocus(null)
            }
        } catch (_: Exception) {}
        focusRequest = null
    }

    private fun startVibration() {
        try {
            vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            val pattern = longArrayOf(0, 800, 600)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator?.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION")
                vibrator?.vibrate(pattern, 0)
            }
        } catch (_: Exception) {}
    }

    private fun stopVibration() {
        try {
            vibrator?.cancel()
        } catch (_: Exception) {}
        vibrator = null
    }

    private fun buildNotification(
        bookingId: String,
        customerName: String,
        serviceCategory: String,
        serviceAddress: String,
    ): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
            ?: Intent(Intent.ACTION_MAIN).apply {
                setPackage(packageName)
                addCategory(Intent.CATEGORY_LAUNCHER)
            }
        launchIntent.addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP,
        )
        launchIntent.putExtra("bookingId", bookingId)
        launchIntent.putExtra("type", "BOOKING_ALERT")

        val pendingIntent = PendingIntent.getActivity(
            this,
            9102,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or immutableFlag(),
        )
        val soundUri = soundUri()
        val body = listOf(serviceCategory, serviceAddress)
            .filter { it.isNotBlank() }
            .joinToString(" · ")

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle("New Booking - $customerName")
            .setContentText(body.ifBlank { "Open Jiffit Hero to accept" })
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setFullScreenIntent(pendingIntent, true)
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .setAutoCancel(false)
            .setSound(soundUri)
            .setVibrate(longArrayOf(0, 800, 600))
            .setTimeoutAfter(60000L)
            .build()
            .apply { flags = flags or Notification.FLAG_INSISTENT }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Booking Alert Ringtone",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Continuous ringtone for new booking assignments"
            setSound(
                soundUri(),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 800, 600)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.createNotificationChannel(channel)
    }

    private fun soundUri(): Uri {
        return Uri.parse("android.resource://$packageName/raw/$SOUND_NAME")
    }

    private fun immutableFlag(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_IMMUTABLE
        } else {
            0
        }
    }

    companion object {
        private const val ACTION_START = "com.jiffit.booking_alert_native.START"
        private const val ACTION_STOP = "com.jiffit.booking_alert_native.STOP"
        private const val EXTRA_BOOKING_ID = "bookingId"
        private const val EXTRA_CUSTOMER_NAME = "customerName"
        private const val EXTRA_SERVICE_CATEGORY = "serviceCategory"
        private const val EXTRA_SERVICE_ADDRESS = "serviceAddress"
        private const val EXTRA_DURATION_MS = "durationMs"
        private const val EXTRA_SOUND_PATH = "soundPath"
        private const val CHANNEL_ID = "booking_alert_native_ringtone_v1"
        private const val NOTIFICATION_ID = 987321
        private const val SOUND_NAME = "jiffit_booking"

        fun start(
            context: Context,
            bookingId: String,
            customerName: String,
            serviceCategory: String,
            serviceAddress: String,
            durationMs: Long,
            soundPath: String? = null,
        ) {
            val intent = Intent(context, BookingRingtoneService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_BOOKING_ID, bookingId)
                putExtra(EXTRA_CUSTOMER_NAME, customerName)
                putExtra(EXTRA_SERVICE_CATEGORY, serviceCategory)
                putExtra(EXTRA_SERVICE_ADDRESS, serviceAddress)
                putExtra(EXTRA_DURATION_MS, durationMs)
                if (soundPath != null) putExtra(EXTRA_SOUND_PATH, soundPath)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, BookingRingtoneService::class.java).apply {
                action = ACTION_STOP
            }
            context.stopService(intent)
        }
    }
}
