package com.example.ace_music_player

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.util.ArrayDeque
import java.util.concurrent.Executors

internal class AndroidStorageBridge(private val activity: Activity) {
    private var permissionResult: MethodChannel.Result? = null
    private var directoryResult: MethodChannel.Result? = null
    private var pickingLyrics = false
    private val resolver = activity.contentResolver
    private val mainHandler = Handler(Looper.getMainLooper())
    private val safExecutor = Executors.newSingleThreadExecutor()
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
                "pickDirectoryPath" -> pickDirectory(call.argument<Boolean>("forLyrics") == true, result)
                "detectCommonMusicDirectories" -> result.success(commonMusicDirectories())
                "canReadSafDirectory" -> runSaf(result) {
                    val path = requireNotNull(call.argument<String>("directoryPath"))
                    canReadSafDirectory(path)
                }
                "listSafLyrics" -> runSaf(result) {
                    val path = requireNotNull(call.argument<String>("directoryPath"))
                    listSafLyrics(path, call.argument<Boolean>("recursive") ?: true)
                }
                "readSafFileBytes" -> runSaf(result) {
                    readSafFileBytes(requireNotNull(call.argument<String>("uri")))
                }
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
    private fun pickDirectory(forLyrics: Boolean, result: MethodChannel.Result) {
        if (directoryResult != null) {
            result.error("BUSY", "文件夹选择正在进行", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
        )
        activity.startActivityForResult(intent, REQUEST_DIRECTORY)
        directoryResult = result
        pickingLyrics = forLyrics
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST_DIRECTORY) return
        val result = directoryResult ?: return
        directoryResult = null
        val forLyrics = pickingLyrics
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        val path = resolveSafTreePath(uri.toString())
        if (path == null) {
            result.error("UNSUPPORTED_URI", "请选择本机存储或 SD 卡中的文件夹", uri.toString())
            return
        }
        runSaf(result) {
            resolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            val directory = File(path)
            if ((!forLyrics && directory.isDirectory && directory.canRead()) ||
                canReadSafDirectory(path)
            ) {
                path
            } else {
                throw IOException("无法读取文件夹：$path")
            }
        }
    }

    private fun runSaf(result: MethodChannel.Result, action: () -> Any?) {
        if (safExecutor.isShutdown) {
            mainHandler.post { result.error("SAF_DISPOSED", "存储服务已关闭", null) }
            return
        }
        safExecutor.execute {
            try {
                val value = action()
                mainHandler.post { result.success(value) }
            } catch (error: Exception) {
                mainHandler.post {
                    result.error("SAF_READ_FAILED", "无法读取已授权的文件或文件夹", error.message)
                }
            }
        }
    }

    private data class Child(val id: String, val name: String, val isDirectory: Boolean)

    private fun queryChildren(tree: Uri, parentId: String): List<Child> {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId)
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE
        )
        val cursor = resolver.query(uri, columns, null, null, null)
            ?: throw IOException("无法枚举 SAF 目录")
        return cursor.use {
            buildList {
                while (it.moveToNext()) {
                    val id = it.getString(0) ?: continue
                    val name = it.getString(1) ?: continue
                    if (isSafPathComponent(name)) {
                        add(Child(id, name, it.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR))
                    }
                }
            }
        }
    }

    private fun readableTrees() = resolver.persistedUriPermissions.asSequence()
        .filter { it.isReadPermission }
        .map { it.uri }
        .filter(DocumentsContract::isTreeUri)

    private fun authorizedDirectories(path: String) = readableTrees().mapNotNull { tree ->
        val root = resolveSafTreePath(tree.toString()) ?: return@mapNotNull null
        val relative = relativeSafDirectory(root, path) ?: return@mapNotNull null
        tree to relative
    }.sortedBy { (_, relative) -> relative.size }

    private fun locateDirectory(tree: Uri, relative: List<String>): String? {
        var id = DocumentsContract.getTreeDocumentId(tree)
        for (name in relative) {
            id = queryChildren(tree, id).firstOrNull { it.isDirectory && it.name == name }?.id
                ?: return null
        }
        return id
    }

    private fun <T> trySafQuery(action: () -> T): T? = try {
        action()
    } catch (_: SecurityException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    } catch (_: IOException) {
        null
    }

    private fun canReadSafDirectory(path: String): Boolean =
        authorizedDirectories(path).any { (tree, relative) ->
            trySafQuery {
                val id = locateDirectory(tree, relative) ?: return@trySafQuery false
                queryChildren(tree, id)
                true
            } == true
        }

    private fun listSafLyrics(path: String, recursive: Boolean): List<Map<String, String>> {
        val entries = linkedMapOf<String, Map<String, String>>()
        val directoryPath = path.trimEnd('/')
        for ((tree, relative) in authorizedDirectories(directoryPath)) {
            val start = trySafQuery { locateDirectory(tree, relative) } ?: continue
            val pending = ArrayDeque<Pair<String, String>>()
            val visited = mutableSetOf<String>()
            pending.add(start to directoryPath)
            while (pending.isNotEmpty()) {
                val (id, directory) = pending.removeFirst()
                if (!visited.add(id)) continue
                val children = trySafQuery { queryChildren(tree, id) } ?: continue
                for (child in children) {
                    val virtualPath = File(directory, child.name).path
                    if (child.isDirectory) {
                        if (recursive) pending.add(child.id to virtualPath)
                    } else if (child.name.endsWith(".lrc", ignoreCase = true)) {
                        entries.putIfAbsent(virtualPath, mapOf(
                            "uri" to DocumentsContract.buildDocumentUriUsingTree(tree, child.id).toString(),
                            "name" to child.name,
                            "virtualPath" to virtualPath
                        ))
                    }
                }
            }
        }
        return entries.values.toList()
    }

    private fun readSafFileBytes(value: String): ByteArray? {
        if (!isSafLyricDocumentUri(value)) return null
        val uri = Uri.parse(value)
        val treeId = DocumentsContract.getTreeDocumentId(uri)
        if (readableTrees().none {
                it.authority == uri.authority && DocumentsContract.getTreeDocumentId(it) == treeId
            }
        ) return null
        return trySafQuery {
            resolver.openInputStream(uri)?.use { input ->
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(8192)
                while (true) {
                    val count = input.read(buffer)
                    if (count < 0) break
                    if (output.size() + count > MAX_LYRIC_BYTES) return@use null
                    output.write(buffer, 0, count)
                }
                output.toByteArray()
            }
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
        safExecutor.shutdown()
    }

    private companion object {
        const val REQUEST_PERMISSIONS = 6101
        const val REQUEST_DIRECTORY = 6102
        const val MAX_LYRIC_BYTES = 5 * 1024 * 1024
    }
}
