pragma Singleton
import QtQuick 2.6

// Shared helpers for the store UI. Colours/background stay system (Theme/ambience);
// this only maps a category (or special row) to its line icon.
QtObject {
    function icon(name) {
        var n = (name || "").toLowerCase();
        var known = ["banking","car","fun","games","graphics","internet","libraries","maps",
            "multimedia","network","productivity","reading","science","system","travel",
            "utilities","weather","ambiences","other","favorites","installed","updates","social","new","risky"];
        var f = known.indexOf(n) >= 0 ? n : "other";
        return Qt.resolvedUrl("icons/cat/" + f + ".png");
    }
}
