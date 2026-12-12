// tst_afofiles.qml — qmltestrunner suite for the pure-QML helpers in
// FileUtils.js (shared with Main.qml). Run:
//   xvfb-run -a qmltestrunner -input tests/tst_afofiles.qml
import QtQuick
import QtTest
import "../FileUtils.js" as FileUtils

TestCase {
    name: "AFOFilesUtils"

    function test_formatSize() {
        compare(FileUtils.formatSize(0), "0 B")
        compare(FileUtils.formatSize(512), "512 B")
        compare(FileUtils.formatSize(1024), "1.0 KB")
        compare(FileUtils.formatSize(1536), "1.5 KB")
        compare(FileUtils.formatSize(1048576), "1.0 MB")
        compare(FileUtils.formatSize(2147483648), "2.0 GB")
    }

    function test_formatDate() {
        var d = new Date(2026, 11, 10, 23, 14, 0)
        compare(FileUtils.formatDate(d), "2026-12-10 23:14")
        compare(FileUtils.formatDate(new Date(NaN)), "—")
    }

    function test_category() {
        compare(FileUtils.category("notes.txt", false), "document")
        compare(FileUtils.category("photo.PNG", false), "image")
        compare(FileUtils.category("song.ogg", false), "audio")
        compare(FileUtils.category("clip.mp4", false), "video")
        compare(FileUtils.category("arc.zip", false), "archive")
        compare(FileUtils.category("main.qml", false), "code")
        compare(FileUtils.category("whatever", false), "file")
        compare(FileUtils.category("anything", true), "folder")
    }

    function test_breadcrumbParts() {
        var root = FileUtils.breadcrumbParts("/")
        compare(root.length, 1)
        compare(root[0].label, "/")
        compare(root[0].path, "/")

        var parts = FileUtils.breadcrumbParts("/home/adrian/docs")
        compare(parts.length, 4)
        compare(parts[0].path, "/")
        compare(parts[1].label, "home")
        compare(parts[1].path, "/home")
        compare(parts[3].label, "docs")
        compare(parts[3].path, "/home/adrian/docs")
    }
}
