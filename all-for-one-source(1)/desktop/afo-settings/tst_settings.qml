// tst_settings.qml — qmltestrunner checks for AFO Settings.
//
// Run from this directory:
//   xvfb-run /usr/lib/qt6/bin/qmltestrunner -import <staging> -input tst_settings.qml
// where <staging> is a dir containing AFO/Brand -> <repo>/desktop/afo-brand
// (the launcher creates it at runtime under the temp dir; create it by
// hand for the test, e.g. /tmp/afo-qml-imports).
//
// The C++ backend is not present under qmltestrunner, so Main.qml loads
// with its null-backend fallback and the test assigns this mock backend
// before exercising config, wallpaper, and About behaviour.

import QtQuick
import QtTest
import AFO.Brand 1.0

TestCase {
    id: testCase
    name: "AfoSettings"
    when: true

    // Mock of the C++ AfoBackend context property.
    QtObject {
        id: mockBackend
        property bool autotest: false
        property bool afoInfoAvailable: true
        property var store: ({})

        function configValue(key, defaultValue) {
            return (key in store) ? store[key] : defaultValue;
        }
        function setConfigValue(key, value) {
            store[key] = value;
        }
        function listWallpapers() {
            return [
                { name: "afo-hero-dark.png", url: Qt.resolvedUrl("../afo-brand/wallpapers/afo-hero-dark.png") },
                { name: "afo-hero-light.png", url: Qt.resolvedUrl("../afo-brand/wallpapers/afo-hero-light.png") },
                { name: "afo-subtle.png", url: Qt.resolvedUrl("../afo-brand/wallpapers/afo-subtle.png") },
                { name: "afo-japan-fuji-pagoda.jpg", url: Qt.resolvedUrl("../afo-brand/wallpapers/afo-japan-fuji-pagoda.jpg") }
            ];
        }
        function runAfoInfo() {
            return '{"name":"All For One","version":"0.1 (development)","version_id":"0.1","id":"afo","id_like":"debian","architecture":"x86_64","kernel":"6.1.0-afo","package_maintenance":"Debian maintains system, desktop, and application packages"}';
        }
        function openSystemSettings(module) { return false; }
        function applyWallpaper(fileUrl) { return false; }
        property var appearanceApplied: null
        function applyAppearance(dark) { appearanceApplied = dark; return true; }
    }

    function createMain() {
        var comp = Qt.createComponent("Main.qml");
        verify(comp.status === Component.Ready, "Main.qml failed to load: " + comp.errorString());
        var obj = comp.createObject(testCase);
        verify(obj !== null, "Main.qml failed to instantiate");
        return obj;
    }

    function test_windowSizeAndDefaultPanel() {
        var obj = createMain();
        compare(obj.width, 1000);
        compare(obj.height, 650);
        compare(obj.currentPanel, "appearance");
        compare(obj.accentName, "heroRed");   // null-backend fallback default
        compare(obj.darkMode, true);
        obj.destroy();
    }

    function test_panelSwitching() {
        var obj = createMain();
        obj.switchPanel("wallpaper");
        compare(obj.currentPanel, "wallpaper");
        obj.switchPanel("about");
        compare(obj.currentPanel, "about");
        obj.switchPanel("network");
        compare(obj.currentPanel, "network");
        obj.switchPanel("sound");
        compare(obj.currentPanel, "sound");
        obj.destroy();
    }

    function test_configRoundTripWithMockBackend() {
        var obj = createMain();
        obj.backend = mockBackend;
        obj.loadConfig();
        compare(obj.accentName, "heroRed");   // mock store is empty: defaults
        obj.setAccent("gold");
        compare(mockBackend.configValue("accent", ""), "gold");
        obj.setDarkMode(false);
        compare(mockBackend.configValue("darkMode", ""), "false");
        compare(mockBackend.appearanceApplied, false);  // AFOLight applied
        verify(obj.appearanceStatus.indexOf("AFO Light") !== -1);
        compare(obj.darkMode, false);
        obj.setAccent("green");
        obj.loadConfig();                     // re-read from the mock store
        compare(obj.accentName, "green");
        compare(obj.darkMode, false);
        obj.destroy();
    }

    function test_wallpaperListAndSelection() {
        var obj = createMain();
        obj.backend = mockBackend;
        obj.refreshWallpapers();
        compare(obj.wallpapers.length, 4);
        obj.selectWallpaper("afo-hero-dark.png", Qt.resolvedUrl("../afo-brand/wallpapers/afo-hero-dark.png"));
        compare(obj.wallpaperName, "afo-hero-dark.png");
        compare(mockBackend.configValue("wallpaper", ""), "afo-hero-dark.png");
        obj.destroy();
    }

    function test_aboutFromMockAfoInfo() {
        var obj = createMain();
        obj.backend = mockBackend;
        obj.refreshAbout();
        verify(obj.sysInfo !== null, "sysInfo should be populated from afo-info JSON");
        compare(obj.sysInfo.name, "All For One");
        compare(obj.sysInfo.architecture, "x86_64");
        compare(obj.sysInfo.kernel, "6.1.0-afo");
        compare(obj.sysInfo.package_maintenance,
                "Debian maintains system, desktop, and application packages");
        compare(obj.aboutError, "");
        obj.destroy();
    }
}
