package com.example.ace_music_player

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AndroidSafPathsTest {
    private val authority = "content://com.android.externalstorage.documents"

    @Test
    fun resolvesPrimaryAndSdCardTrees() {
        assertEquals(
            "/storage/emulated/0/音乐/Live+Mix",
            resolveSafTreePath("$authority/tree/primary%3A%E9%9F%B3%E4%B9%90%2FLive+Mix")
        )
        assertEquals("/storage/AB12-34CD", resolveSafTreePath("$authority/tree/AB12-34CD%3A"))
        assertNull(resolveSafTreePath("$authority/tree/primary%3AMusic%2F%2e%2e"))
        assertNull(resolveSafTreePath("$authority/tree/primary%3AMusic%5CSub"))
        assertNull(resolveSafTreePath("$authority/tree/primary%3A%FF"))
        assertNull(resolveSafTreePath("$authority/tree/primary%3A%00"))
        assertNull(resolveSafTreePath("$authority/tree/virtual%3A"))
    }

    @Test
    fun resolvesOnlyEqualOrDescendantDirectoryPaths() {
        val root = "/storage/emulated/0/Music"
        assertEquals(emptyList<String>(), relativeSafDirectory(root, "$root/"))
        assertEquals(listOf("子目录", "Lyrics"), relativeSafDirectory(root, "$root/子目录/Lyrics"))
        assertNull(relativeSafDirectory(root, "${root}Archive"))
        assertNull(relativeSafDirectory(root, "$root/../Secret"))
        assertNull(relativeSafDirectory(root, "$root//Lyrics"))
    }

    @Test
    fun limitsReadsToLyricDocumentsInsideTheGrantedTree() {
        val tree = "$authority/tree/primary%3AMusic"
        assertTrue(isSafLyricDocumentUri("$tree/document/primary%3AMusic%2FSub%2Fabc.LRC"))
        assertFalse(isSafLyricDocumentUri("$tree/document/primary%3AMusicArchive%2Fabc.lrc"))
        assertFalse(isSafLyricDocumentUri("$tree/document/primary%3AMusic%2F..%2Fabc.lrc"))
        assertFalse(isSafLyricDocumentUri("$tree/document/AB12-34CD%3AMusic%2Fabc.lrc"))
        assertFalse(isSafLyricDocumentUri("$tree/document/primary%3AMusic%2Fabc.flac"))
        assertFalse(isSafLyricDocumentUri("file:///storage/emulated/0/Music/abc.lrc"))
        assertFalse(isSafLyricDocumentUri("$tree/document/primary%3AMusic%2Fabc.lrc?other=1"))
    }
}
