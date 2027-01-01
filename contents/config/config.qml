import QtQuick
import org.kde.plasma.configuration

// i18n() é injetada em tempo de execução pelo Plasma (KLocalizedContext)
// qmllint disable unqualified
ConfigModel {
    ConfigCategory {
        name: i18n("General")
        icon: "plasma"
        source: "ConfigGeneral.qml"
    }
}
