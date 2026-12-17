package com.example.ace_music_player

import java.net.URI
import java.net.URISyntaxException
import java.net.URLDecoder

private const val EXTERNAL_STORAGE_AUTHORITY = "com.android.externalstorage.documents"
private val sdVolume = Regex("[0-9a-fA-F]{4}-[0-9a-fA-F]{4}")

internal fun isSafPathComponent(name: String): Boolean =
    name.isNotEmpty() && name != "." && name != ".." &&
        name.none { it == '/' || it == '\\' || it == '\u0000' || it == '\uFFFD' }

internal fun relativeSafDirectory(root: String, path: String): List<String>? {
    val directory = path.trimEnd('/')
    if (directory == root) return emptyList()
    if (!directory.startsWith("$root/")) return null
    return directory.substring(root.length + 1).split('/')
        .takeIf { parts -> parts.all(::isSafPathComponent) }
}

private fun documentPath(id: String): String? {
    val colon = id.indexOf(':')
    if (colon < 0) return null
    val volume = id.substring(0, colon)
    val root = when {
        volume == "primary" -> "/storage/emulated/0"
        sdVolume.matches(volume) -> "/storage/$volume"
        else -> return null
    }
    val relative = id.substring(colon + 1)
    if (relative.isEmpty()) return root
    if (!relative.split('/').all(::isSafPathComponent)) return null
    return "$root/$relative"
}

private fun safUriSegments(value: String): List<String>? {
    val uri = try {
        URI(value)
    } catch (_: URISyntaxException) {
        return null
    }
    if (uri.scheme != "content" || uri.rawAuthority != EXTERNAL_STORAGE_AUTHORITY ||
        uri.rawQuery != null || uri.rawFragment != null
    ) return null
    // Decode after splitting so escaped slashes remain inside document IDs.
    return uri.rawPath.removePrefix("/").split('/').map {
        URLDecoder.decode(it.replace("+", "%2B"), "UTF-8")
    }
}

internal fun resolveSafTreePath(value: String): String? {
    val segments = safUriSegments(value) ?: return null
    if (segments.size != 2 || segments[0] != "tree") return null
    return documentPath(segments[1])
}

internal fun isSafLyricDocumentUri(value: String): Boolean {
    val segments = safUriSegments(value) ?: return false
    if (segments.size != 4 || segments[0] != "tree" || segments[2] != "document") return false
    val root = documentPath(segments[1]) ?: return false
    val path = documentPath(segments[3]) ?: return false
    val relative = relativeSafDirectory(root, path) ?: return false
    return relative.lastOrNull()?.endsWith(".lrc", ignoreCase = true) == true
}
