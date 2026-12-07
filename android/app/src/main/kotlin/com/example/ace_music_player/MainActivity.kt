package com.example.ace_music_player

import android.content.Context
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var storage: AndroidStorageBridge? = null
    private var storageChannel: MethodChannel? = null

    // Keep the player and media channel alive when Android detaches the UI.
    // Let FlutterActivity launch the Dart entrypoint after configureFlutterEngine
    // so both android_media and android_storage channels are bound before frame 1.
    override fun provideFlutterEngine(context: Context): FlutterEngine =
        playbackEngine ?: FlutterEngine(context.applicationContext).also { engine ->
            AceMediaPlaybackService.connect(context.applicationContext, engine.dartExecutor.binaryMessenger)
            playbackEngine = engine
        }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val bridge = AndroidStorageBridge(this)
        storage = bridge
        storageChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ace_music_player/android_storage")
            .also { it.setMethodCallHandler(bridge::handle) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        storageChannel?.setMethodCallHandler(null)
        storage?.dispose()
        storage = null
        storageChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        storage?.onPermissionResult(requestCode)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        storage?.onActivityResult(requestCode, resultCode, data)
    }

    private companion object {
        var playbackEngine: FlutterEngine? = null
    }
}
