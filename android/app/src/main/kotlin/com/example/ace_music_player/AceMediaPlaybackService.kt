package com.example.ace_music_player

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class AceMediaPlaybackService : Service() {
    private lateinit var audio: AudioManager
    private lateinit var notifications: NotificationManager
    private lateinit var session: MediaSession
    private lateinit var wakeLock: PowerManager.WakeLock
    private lateinit var contentIntent: PendingIntent
    private val handler = Handler(Looper.getMainLooper())
    private val artworkLoader = Executors.newSingleThreadExecutor()
    private var focusRequest: AudioFocusRequest? = null
    private var hasFocus = false
    private var ducked = false
    private var foreground = false
    private var stopping = false
    private var playback: Snapshot? = null
    private var previousMetadata: Metadata? = null
    private var artwork: Bitmap? = null
    private var artworkPath: String? = null
    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS, AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> dispatch("pause")
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                if (!ducked && playback?.playing == true) {
                    ducked = true
                    dispatch("duckStart")
                }
            }
            AudioManager.AUDIOFOCUS_GAIN -> restoreVolume()
        }
    }
    private val noisyReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY &&
                playback?.playing == true
            ) dispatch("pause")
        }
    }

    override fun onCreate() {
        super.onCreate()
        active = this
        audio = requireNotNull(getSystemService(AudioManager::class.java))
        notifications = requireNotNull(getSystemService(NotificationManager::class.java))
        wakeLock = requireNotNull(getSystemService(PowerManager::class.java))
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ace_music_player:playback")
            .apply { setReferenceCounted(false) }
        if (Build.VERSION.SDK_INT >= 26) {
            notifications.createNotificationChannel(
                NotificationChannel(CHANNEL, "音乐播放", NotificationManager.IMPORTANCE_LOW).apply {
                    setSound(null, null)
                    enableVibration(false)
                    setShowBadge(false)
                }
            )
        }
        contentIntent = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).addFlags(
                Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            ), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        session = MediaSession(this, "ACE Music Player").apply {
            setSessionActivity(contentIntent)
            enableLegacyMediaButtons()
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() = dispatch("play")
                override fun onPause() = dispatch("pause")
                override fun onSkipToNext() = dispatch("next")
                override fun onSkipToPrevious() = dispatch("previous")
                override fun onSeekTo(pos: Long) = dispatch("seek", pos)
                override fun onStop() = stopFromSystem()
            }, handler)
            isActive = true
        }

        val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(noisyReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(noisyReceiver, filter)
        }
    }

    @Suppress("DEPRECATION")
    private fun MediaSession.enableLegacyMediaButtons() {
        if (Build.VERSION.SDK_INT < 26) {
            setFlags(MediaSession.FLAG_HANDLES_MEDIA_BUTTONS or MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (val action = intent?.action.orEmpty()) {
            UPDATE -> applyPendingStart()
            "next", "previous", "togglePlayPause" -> {
                if (playback != null) dispatch(action) else stopSelf(startId)
            }
            "stop" -> stopFromSystem()
            else -> if (playback == null) stopSelf(startId)
        }
        return START_NOT_STICKY
    }

    private fun applyPendingStart() {
        val pending = pendingUpdate ?: return
        pendingUpdate = null
        val snapshot = pending.snapshot
        if (pending.stop || !snapshot.playing) {
            // A pause or stop can arrive before Android delivers the service start.
            // Honor the foreground-service start contract even in that case.
            if (!promote(snapshot.copy(playing = false))) return
        }
        if (pending.stop) {
            stopping = true
            stopSelf()
        } else {
            update(snapshot)
        }
    }

    private fun promote(snapshot: Snapshot): Boolean {
        try {
            val notification = notification(snapshot)
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            foreground = true
            return true
        } catch (error: RuntimeException) {
            Log.w(TAG, "Unable to promote playback service", error)
            stopFromSystem()
            return false
        }
    }

    private fun update(snapshot: Snapshot) {
        val metadataChanged = snapshot.metadata != previousMetadata
        playback = snapshot
        publishSession(snapshot)
        if (snapshot.playing) {
            if (!foreground) {
                if (!promote(snapshot)) return
            } else if (metadataChanged) {
                notifications.notify(NOTIFICATION_ID, notification(snapshot))
            }
            // Android 15 requires foreground status before requesting audio focus.
            if (!hasFocus && !requestFocus()) {
                dispatch("pause")
                return
            }
            if (!wakeLock.isHeld) wakeLock.acquire()
        } else {
            releasePlaybackResources()
            val wasForeground = foreground
            if (wasForeground) {
                stopForeground(STOP_FOREGROUND_DETACH)
                foreground = false
            }
            // Only update the paused notification on the transition. Position or
            // artwork updates must never resurrect a notification the user swiped.
            if (wasForeground) notifications.notify(NOTIFICATION_ID, notification(snapshot))
        }
        if (snapshot.metadata.coverPath != artworkPath) loadArtwork(snapshot.metadata.coverPath)
    }

    private fun publishSession(snapshot: Snapshot) {
        val meta = snapshot.metadata
        if (meta != previousMetadata) {
            previousMetadata = meta
            if (meta.coverPath != artworkPath) artwork = null
            session.setMetadata(
                MediaMetadata.Builder()
                    .putString(MediaMetadata.METADATA_KEY_MEDIA_ID, meta.id)
                    .putString(MediaMetadata.METADATA_KEY_TITLE, meta.title)
                    .putString(MediaMetadata.METADATA_KEY_ARTIST, meta.artist)
                    .putString(MediaMetadata.METADATA_KEY_ALBUM, meta.album)
                    .putLong(MediaMetadata.METADATA_KEY_DURATION, meta.durationMs)
                    .apply { artwork?.let { putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, it) } }
                    .build()
            )
        }
        session.setPlaybackState(
            PlaybackState.Builder()
                .setActions(
                    PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or
                        PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_SKIP_TO_NEXT or
                        PlaybackState.ACTION_SKIP_TO_PREVIOUS or PlaybackState.ACTION_SEEK_TO or
                        PlaybackState.ACTION_STOP
                )
                .setState(
                    if (snapshot.playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                    snapshot.positionMs, if (snapshot.playing) 1f else 0f, SystemClock.elapsedRealtime()
                )
                .build()
        )
    }

    @Suppress("DEPRECATION")
    private fun notification(snapshot: Snapshot): Notification {
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
            else Notification.Builder(this)
        val meta = snapshot.metadata
        return builder
            .setContentTitle(meta.title)
            .setContentText(meta.artist)
            .setSubText(meta.album)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setLargeIcon(artwork)
            .setContentIntent(contentIntent)
            .setDeleteIntent(actionIntent("stop", 4))
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setCategory(Notification.CATEGORY_TRANSPORT)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setOngoing(snapshot.playing)
            .addAction(android.R.drawable.ic_media_previous, "上一首", actionIntent("previous", 1))
            .addAction(
                if (snapshot.playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                if (snapshot.playing) "暂停" else "播放",
                actionIntent("togglePlayPause", 2)
            )
            .addAction(android.R.drawable.ic_media_next, "下一首", actionIntent("next", 3))
            .setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken).setShowActionsInCompactView(0, 1, 2))
            .build()
    }

    private fun actionIntent(action: String, code: Int): PendingIntent =
        PendingIntent.getService(
            this, code, Intent(this, AceMediaPlaybackService::class.java).setAction(action),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

    private fun loadArtwork(path: String?) {
        artworkPath = path
        artwork = null
        if (path == null) return
        artworkLoader.execute {
            val bitmap = try {
                decodeArtwork(path)
            } catch (error: Exception) {
                Log.w(TAG, "Unable to read notification artwork", error)
                null
            }
            handler.post {
                val snapshot = playback
                if (active !== this || snapshot == null || snapshot.metadata.coverPath != path) return@post
                artwork = bitmap
                previousMetadata = null
                publishSession(snapshot)
                if (foreground || notifications.activeNotifications.any { it.id == NOTIFICATION_ID }) {
                    notifications.notify(NOTIFICATION_ID, notification(snapshot))
                }
            }
        }
    }

    private fun decodeArtwork(path: String): Bitmap? {
        val file = File(path).canonicalFile
        if (!file.isFile || listOf(filesDir, cacheDir).none {
                file.path.startsWith(it.canonicalPath + File.separator)
            }
        ) return null
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, options)
        val edge = maxOf(options.outWidth, options.outHeight)
        if (edge <= 0) return null
        var sample = 1
        while ((edge.toLong() + sample - 1) / sample > 256) sample *= 2
        val bitmap = BitmapFactory.decodeFile(
            file.path, BitmapFactory.Options().apply { inSampleSize = sample }
        ) ?: return null
        val decodedEdge = maxOf(bitmap.width, bitmap.height)
        if (decodedEdge <= 256) return bitmap
        return Bitmap.createScaledBitmap(
            bitmap, maxOf(1, bitmap.width * 256 / decodedEdge),
            maxOf(1, bitmap.height * 256 / decodedEdge), true
        ).also { bitmap.recycle() }
    }

    @Suppress("DEPRECATION")
    private fun requestFocus(): Boolean {
        val result = if (Build.VERSION.SDK_INT >= 26) {
            val request = focusRequest ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(
                    AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()
                )
                // Request duck callbacks so the engine can apply the temporary multiplier.
                .setWillPauseWhenDucked(true)
                .setOnAudioFocusChangeListener(focusListener, handler)
                .build().also { focusRequest = it }
            audio.requestAudioFocus(request)
        } else {
            audio.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN)
        }
        hasFocus = result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        return hasFocus
    }

    private fun restoreVolume() {
        if (!ducked) return
        ducked = false
        dispatch("duckEnd")
    }

    @Suppress("DEPRECATION")
    private fun releasePlaybackResources() {
        if (wakeLock.isHeld) wakeLock.release()
        if (hasFocus) {
            if (Build.VERSION.SDK_INT >= 26) {
                focusRequest?.let { audio.abandonAudioFocusRequest(it) }
            } else {
                audio.abandonAudioFocus(focusListener)
            }
            hasFocus = false
        }
        restoreVolume()
    }

    private fun stopFromSystem() {
        if (stopping) return
        stopping = true
        dispatch("stop")
        stopSelf()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopFromSystem()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        if (active === this) active = null
        if (playback?.playing == true && !stopping) dispatch("pause")
        playback = null
        artworkLoader.shutdownNow()
        unregisterReceiver(noisyReceiver)
        releasePlaybackResources()
        session.release()
        stopForeground(STOP_FOREGROUND_REMOVE)
        notifications.cancel(NOTIFICATION_ID)
        super.onDestroy()
    }

    private data class Metadata(
        val id: String, val title: String, val artist: String, val album: String,
        val coverPath: String?, val durationMs: Long
    )

    private data class Snapshot(val metadata: Metadata, val playing: Boolean, val positionMs: Long) {
        companion object {
            fun from(call: MethodCall) = Snapshot(
                Metadata(
                    call.argument<String>("trackId").orEmpty(),
                    call.argument<String>("title").orEmpty(),
                    call.argument<String>("artist").orEmpty(),
                    call.argument<String>("album").orEmpty(),
                    call.argument<String>("coverPath"),
                    call.argument<Number>("durationMs")?.toLong() ?: 0
                ),
                call.argument<Boolean>("isPlaying") == true,
                call.argument<Number>("positionMs")?.toLong() ?: 0
            )
        }
    }

    private data class PendingUpdate(var snapshot: Snapshot, var stop: Boolean = false)

    companion object {
        private const val TAG = "AceMediaPlayback"
        private const val CHANNEL = "ace_playback"
        private const val UPDATE = "updatePlaybackState"
        private const val NOTIFICATION_ID = 617
        private var active: AceMediaPlaybackService? = null
        private var pendingUpdate: PendingUpdate? = null
        private var channel: MethodChannel? = null

        internal fun connect(context: Context, messenger: BinaryMessenger) {
            channel = MethodChannel(messenger, "ace_music_player/android_media").also { bridge ->
                bridge.setMethodCallHandler { call, result ->
                    val intent = Intent(context, AceMediaPlaybackService::class.java)
                    when (call.method) {
                        UPDATE -> {
                            val snapshot = Snapshot.from(call)
                            val service = active
                            val pending = pendingUpdate
                            try {
                                if (pending != null) {
                                    pending.snapshot = snapshot
                                    if (snapshot.playing) pending.stop = false
                                } else if (service != null && !service.stopping) {
                                    service.update(snapshot)
                                } else if (snapshot.playing) {
                                    pendingUpdate = PendingUpdate(snapshot)
                                    intent.setAction(UPDATE)
                                    if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                                    else context.startService(intent)
                                }
                                result.success(null)
                            } catch (error: RuntimeException) {
                                pendingUpdate = null
                                dispatch("pause")
                                result.error("MEDIA_SERVICE_FAILED", "无法启动后台播放", error.message)
                            }
                        }
                        "stopService" -> {
                            val pending = pendingUpdate
                            if (pending != null) {
                                pending.stop = true
                            } else {
                                active?.stopping = true
                                context.stopService(intent)
                            }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }
            }
        }

        private fun dispatch(action: String, positionMs: Long? = null) {
            val data = mutableMapOf<String, Any>("action" to action)
            if (positionMs != null) data["positionMs"] = positionMs
            channel?.invokeMethod("onMediaAction", data)
        }
    }
}
