/* All For One installer slideshow (Calamares slideshow API 2).
 * AFO-original text and emblem only.
 */
import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation
{
    id: presentation

    function nextSlide() {
        presentation.goToNextSlide();
    }

    Timer {
        interval: 6000
        running: presentation.activatedInCalamares
        repeat: true
        onTriggered: nextSlide()
    }

    Slide {
        Image {
            id: emblem
            source: "afo-emblem.svg"
            width: 160; height: 160
            fillMode: Image.PreserveAspectFit
            anchors.centerIn: parent
        }
        Text {
            anchors.horizontalCenter: emblem.horizontalCenter
            anchors.top: emblem.bottom
            anchors.topMargin: 16
            text: qsTr("Installing All For One.\nThis can take a few minutes.")
            horizontalAlignment: Text.AlignHCenter
        }
    }

    Slide {
        centeredText: qsTr("All For One is built on Debian.\n" +
                           "Debian maintains the kernel, desktop and " +
                           "security updates; AFO adds its own branding, " +
                           "apps and configuration on top.")
    }

    Slide {
        centeredText: qsTr("Your firewall and AFO Shield antivirus " +
                           "are enabled on the installed system.\n" +
                           "You can review them after first boot.")
    }

    function onActivate() {
        presentation.currentSlide = 0;
    }

    function onLeave() {
    }
}
