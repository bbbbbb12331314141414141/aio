// live_driver.cpp — one-shot live exercise of the REAL StoreBackend
// against the real system flatpak/snapd on this host. Not part of the
// shipped store; used once to prove the backend's Flatpak/Snap paths
// against real tools (not the fakebin harness in tests/).
//
// Usage: live-driver
// Prints, in order:
//   checkFlathub, checkSnapd,
//   checkStatus(org.kde.kcalc, Flatpak) — kcalc was installed live
//     earlier by the shell flatpak install,
//   runAction(remove, org.kde.kcalc, Flatpak) — real uninstall + re-query,
//   checkStatus(org.kde.kcalc, Flatpak) again,
//   checkStatus(hello-world, Snap) — after the live snap install.
#include <QCoreApplication>
#include <QDebug>

#include "StoreBackend.h"

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    StoreBackend backend;

    auto show = [](const char *label, const QString &json) {
        qInfo().noquote() << label << ":" << json;
    };

    show("checkFlathub", backend.checkFlathub());
    show("checkSnapd", backend.checkSnapd());
    show("checkStatus kcalc (Flatpak, before remove)",
         backend.checkStatus("org.kde.kcalc", "Flatpak", "org.kde.kcalc"));
    show("runAction remove kcalc (Flatpak)",
         backend.runAction("remove", "org.kde.kcalc", "Flatpak",
                           "org.kde.kcalc"));
    show("checkStatus kcalc (Flatpak, after remove)",
         backend.checkStatus("org.kde.kcalc", "Flatpak", "org.kde.kcalc"));
    show("checkStatus hello-world (Snap)",
         backend.checkStatus("hello-world", "Snap", ""));
    show("checkStatus org.kde.Platform (Flatpak runtime, still installed)",
         backend.checkStatus("x", "Flatpak", "org.kde.Platform"));
    return 0;
}
