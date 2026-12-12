// FileUtils.js — Pure-QML helpers shared by Main.qml and the qmltestrunner
// suite (tests/tst_afofiles.qml). No filesystem access here; the C++
// FileModel backend owns all real filesystem work.
.pragma library

function formatSize(bytes) {
    if (bytes === undefined || bytes === null || isNaN(bytes))
        return "—"
    if (bytes < 1024)
        return bytes + " B"
    var units = ["KB", "MB", "GB", "TB"]
    var value = bytes
    var unit = -1
    while (value >= 1024 && unit < units.length - 1) {
        value /= 1024
        unit++
    }
    return value.toFixed(1) + " " + units[unit]
}

function formatDate(d) {
    if (!d || isNaN(d.getTime()))
        return "—"
    function p(n) { return (n < 10 ? "0" : "") + n }
    return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate())
        + " " + p(d.getHours()) + ":" + p(d.getMinutes())
}

// Short category for an entry, used to tint the file glyph in delegates.
function category(name, isDir) {
    if (isDir)
        return "folder"
    var dot = name.lastIndexOf(".")
    if (dot < 0)
        return "file"
    var ext = name.slice(dot + 1).toLowerCase()
    if (["txt", "md", "log", "csv", "json", "xml", "html", "pdf", "doc", "odt"].indexOf(ext) >= 0)
        return "document"
    if (["png", "jpg", "jpeg", "gif", "bmp", "svg", "webp"].indexOf(ext) >= 0)
        return "image"
    if (["mp3", "ogg", "wav", "flac", "m4a"].indexOf(ext) >= 0)
        return "audio"
    if (["mp4", "mkv", "webm", "mov", "avi"].indexOf(ext) >= 0)
        return "video"
    if (["zip", "tar", "gz", "xz", "7z", "deb", "iso"].indexOf(ext) >= 0)
        return "archive"
    if (["c", "cpp", "h", "py", "js", "qml", "sh", "rs", "java"].indexOf(ext) >= 0)
        return "code"
    return "file"
}

// Split an absolute path into breadcrumb segments:
// "/home/adrian/docs" -> [{label: "/", path: "/"}, {label: "home", path: "/home"}, ...]
function breadcrumbParts(path) {
    var parts = []
    if (!path)
        return parts
    var clean = path
    if (clean.length > 1 && clean[clean.length - 1] === "/")
        clean = clean.slice(0, -1)
    if (clean === "/")
        return [{ label: "/", path: "/" }]
    var segments = clean.split("/").filter(function (s) { return s.length > 0 })
    var acc = ""
    parts.push({ label: "/", path: "/" })
    for (var i = 0; i < segments.length; i++) {
        acc += "/" + segments[i]
        parts.push({ label: segments[i], path: acc })
    }
    return parts
}
