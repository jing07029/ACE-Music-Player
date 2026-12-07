package com.example.ace_music_player

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

internal class AndroidStorageBridge(private val activity: Activity) {
    private var permissionResult: MethodChannel.Result? = null
    private var directoryResult: MethodChannel.Result? = null
    private val sdk = Build.VERSION.SDK_INT
    private val audioPermission = if (sdk >= 33) Manifest.permission.READ_MEDIA_AUDIO
        else Manifest.permission.READ_EXTERNAL_STORAGE
    private val packageUri get() = Uri.fromParts("package", activity.packageName, null)

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "checkPermissions" -> result.success(permissions())
                "requestAudioPermissions" -> requestAudioPermissions(result)
                "requestAllFilesAccess" -> {
                    if (sdk >= 30) {
                        try {
                            activity.startActivity(
                                Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, packageUri)
                            )
                        } catch (_: ActivityNotFoundException) {
                            activity.startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                        } catch (_: SecurityException) {
                            activity.startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                        }
                    }
                    result.success(null)
                }
                "openAppSettings" -> {
                    activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri))
                    result.success(null)
                }
                "pickDirectoryPath" -> pickDirectory(result)
                "detectCommonMusicDirectories" -> result.success(commonMusicDirectories())
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("STORAGE_ACTION_FAILED", "无法完成存储操作，请检查系统权限", error.message)
        }
    }

    private fun granted(permission: String): Boolean =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun permissions(): Map<String, Any> = mapOf(
        "audioGranted" to granted(audioPermission),
        "allFilesGranted" to (sdk >= 30 && Environment.isExternalStorageManager()),
        "notificationGranted" to (sdk < 33 || granted(Manifest.permission.POST_NOTIFICATIONS)),
        "sdkInt" to sdk
    )

    private fun requestAudioPermissions(result: MethodChannel.Result) {
        if (permissionResult != null) {
            result.error("BUSY", "系统权限请求正在进行", null)
            return
        }
        val missing = buildList {
            if (!granted(audioPermission)) add(audioPermission)
            if (sdk >= 33 && !granted(Manifest.permission.POST_NOTIFICATIONS)) {
                add(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
        if (missing.isEmpty()) {
            result.success(permissions())
            return
        }
        activity.requestPermissions(missing.toTypedArray(), REQUEST_PERMISSIONS)
        permissionResult = result
    }

    fun onPermissionResult(requestCode: Int) {
        if (requestCode != REQUEST_PERMISSIONS) return
        val result = permissionResult ?: return
        permissionResult = null
        result.success(permissions())
    }

    @Suppress("DEPRECATION")
    private fun pickDirectory(result: MethodChannel.Result) {
        if (directoryResult != null) {
            result.error("BUSY", "文件夹选择正在进行", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
        )
        activity.startActivityForResult(intent, REQUEST_DIRECTORY)
        directoryResult = result
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST_DIRECTORY) return
        val result = directoryResult ?: return
        directoryResult = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        val path = resolveTreePath(uri)
        if (path == null) {
            result.error("UNSUPPORTED_URI", "请选择本机存储或 SD 卡中的音乐文件夹", uri.toString())
            return
        }
        try {
            activity.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            val directory = File(path)
            if (!directory.isDirectory || !directory.canRead()) {
                result.error("DIRECTORY_UNREADABLE", "无法直接读取此文件夹，请检查存储权限", path)
                return
            }
            result.success(path)
        } catch (error: SecurityException) {
            result.error("DIRECTORY_UNREADABLE", "无法读取此文件夹，请检查存储权限", error.message)
        }
    }

    private fun commonMusicDirectories(): List<String> {
        val root = File("/storage/emulated/0")
        return listOf("Music", "Download", "KuGou", "Netease/cloudmusic/Music", "QQMusic")
            .map { File(root, it) }
            .filter { it.isDirectory && it.canRead() }
            .map { it.path }
    }

    fun dispose() {
        permissionResult?.success(permissions())
        directoryResult?.success(null)
        permissionResult = null
        directoryResult = null
    }

    private companion object {
        const val REQUEST_PERMISSIONS = 6101
        const val REQUEST_DIRECTORY = 6102
        val sdVolume = Regex("[0-9a-fA-F]{4}-[0-9a-fA-F]{4}")

        fun resolveTreePath(uri: Uri): String? {
            if (uri.scheme != "content" || uri.encodedAuthority != "com.android.externalstorage.documents") {
                return null
            }
            // Split before decoding so encoded slashes in the document ID stay together.
            val segments = uri.encodedPath?.split('/') ?: return null
            if (segments.size != 3 || segments[0].isNotEmpty() || Uri.decode(segments[1]) != "tree") {
                return null
            }
            val document = Uri.decode(segments[2])
            val colon = document.indexOf(':')
            if (colon < 0) return null
            val volume = document.substring(0, colon)
            val path = document.substring(colon + 1)
            val components = if (path.isEmpty()) emptyList() else path.split('/')
            if (components.any { it.isEmpty() || it == "." || it == ".." || '\\' in it || '\u0000' in it }) {
                return null
            }
            val root = when {
                volume == "primary" -> File("/storage/emulated/0")
                sdVolume.matches(volume) -> File("/storage", volume)
                else -> return null
            }
            return components.fold(root) { parent, name -> File(parent, name) }.path
        }
    }
}
