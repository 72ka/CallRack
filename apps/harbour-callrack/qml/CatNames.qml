pragma Singleton
import QtQuick 2.6

// Localized category display names. Uses qsTr (which works on the device) rather
// than qsTranslate with a custom context (which Sailfish QML does not resolve
// reliably). The translations live in the "CatNames" context of the .ts files.
QtObject {
    function name(c) {
        switch (c) {
        case "Banking":      return qsTr("Banking");
        case "Car":          return qsTr("Car");
        case "Fun":          return qsTr("Fun");
        case "Games":        return qsTr("Games");
        case "Graphics":     return qsTr("Graphics");
        case "Internet":     return qsTr("Internet");
        case "Libraries":    return qsTr("Libraries");
        case "Maps":         return qsTr("Maps");
        case "Multimedia":   return qsTr("Multimedia");
        case "Network":      return qsTr("Network");
        case "Productivity": return qsTr("Productivity");
        case "Reading":      return qsTr("Reading");
        case "Science":      return qsTr("Science");
        case "System":       return qsTr("System");
        case "Risky":        return qsTr("Risky");
        case "Travel":       return qsTr("Travel");
        case "Utilities":    return qsTr("Utilities");
        case "Weather":      return qsTr("Weather");
        case "Ambiences":    return qsTr("Ambiences");
        case "Other":        return qsTr("Other");
        case "New":          return qsTr("New");
        case "Favorites":    return qsTr("Favorites");
        case "Installed":    return qsTr("Installed");
        default:             return c;
        }
    }
}
