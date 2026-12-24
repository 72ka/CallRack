.pragma library

// join the feed base with a relative path from the catalog
function url(base, rel) {
    if (!rel) return "";
    if (rel.indexOf("http") === 0) return rel;
    if (!base) return rel;
    return base.replace(/\/+$/, "") + "/" + rel.replace(/^\/+/, "");
}

// download catalog.json
function fetchCatalog(base, onOk, onErr) {
    var xhr = new XMLHttpRequest();
    xhr.open("GET", url(base, "catalog.json"));
    xhr.onreadystatechange = function () {
        if (xhr.readyState !== XMLHttpRequest.DONE) return;
        if (xhr.status === 200 || xhr.status === 0) {
            try {
                var data = JSON.parse(xhr.responseText);
                onOk(data.apps || []);
            } catch (e) {
                if (onErr) onErr("Invalid catalog");
            }
        } else {
            if (onErr) onErr("HTTP " + xhr.status);
        }
    };
    xhr.send();
}

// download changelog.json -> list of change entries (newest first)
function fetchChangelog(base, onOk, onErr) {
    var xhr = new XMLHttpRequest();
    xhr.open("GET", url(base, "changelog.json"));
    xhr.onreadystatechange = function () {
        if (xhr.readyState !== XMLHttpRequest.DONE) return;
        if (xhr.status === 200 || xhr.status === 0) {
            try {
                var data = JSON.parse(xhr.responseText);
                onOk(data.entries || []);
            } catch (e) {
                if (onErr) onErr("Invalid changelog");
            }
        } else {
            if (onErr) onErr("HTTP " + xhr.status);
        }
    };
    xhr.send();
}

// group apps by category -> [{category, apps:[...]}]
function byCategory(apps) {
    var map = {};
    for (var i = 0; i < apps.length; i++) {
        var c = apps[i].category || "Other";
        if (!map[c]) map[c] = [];
        map[c].push(apps[i]);
    }
    var out = [];
    var keys = Object.keys(map).sort();
    for (var k = 0; k < keys.length; k++) out.push({ category: keys[k], apps: map[keys[k]] });
    return out;
}
