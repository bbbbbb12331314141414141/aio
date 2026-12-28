loadTemplate("org.kde.plasma.desktop.defaultPanel")

var desktopsArray = desktopsForActivity(currentActivity());
for( var j = 0; j < desktopsArray.length; j++) {
    desktopsArray[j].wallpaperPlugin = 'org.kde.image';
}

// All For One: the taskbar launcher (Kickoff) shows the AFO emblem
// instead of the stock KDE logo.
var panelArray = panels();
for (var i = 0; i < panelArray.length; i++) {
    var widgets = panelArray[i].widgets();
    for (var w = 0; w < widgets.length; w++) {
        if (widgets[w].type === "org.kde.plasma.kickoff") {
            widgets[w].currentConfigGroup = ["General"];
            widgets[w].writeConfig("icon", "afo-emblem");
        }
    }
}
