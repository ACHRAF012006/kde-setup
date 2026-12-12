import QtQuick
import org.kde.kscreenlocker as ScreenLocker

Item {
    id: methods
    property bool fingerprintAvailable: false
    readonly property bool fingerprintSelected: authenticator.authenticator === ScreenLocker.Authenticators.Fingerprint
    readonly property bool passwordSelected: authenticator.authenticator === ScreenLocker.Authenticators.Regular

    function updateAvailable() {
        let available = false
        for (let index = 0; index < choices.count; index++) {
            const method = choices.objectAt(index)
            if (method && method.type === ScreenLocker.Authenticators.Fingerprint && method.functional) {
                available = true
                break
            }
        }
        fingerprintAvailable = available
        if (fingerprintSelected && !available)
            selectFingerprint(false)
    }

    function selectFingerprint(selected) {
        if (selected && !fingerprintAvailable)
            return false
        authenticator.authenticator = selected ? ScreenLocker.Authenticators.Fingerprint
                                               : ScreenLocker.Authenticators.Regular
        return true
    }

    Instantiator {
        id: choices
        model: ScreenLocker.AuthenticatorModel
        delegate: QtObject {
            required property int type
            required property bool functional
            onFunctionalChanged: Qt.callLater(methods.updateAvailable)
        }
        onObjectAdded: Qt.callLater(methods.updateAvailable)
        onObjectRemoved: Qt.callLater(methods.updateAvailable)
    }
    Component.onCompleted: Qt.callLater(updateAvailable)
}
