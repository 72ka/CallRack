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
    // cache-bust: a CDN/edge may otherwise serve a stale catalog after a feed update
    xhr.open("GET", url(base, "catalog.json") + "?t=" + Date.now());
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

// download status.json (optional) -> { maintenance, message, updatedAt }, or null.
// The feed publishes it so the client can show a maintenance notice instead of a
// raw error. A missing or unreadable status.json is treated as "no status".
function fetchStatus(base, onDone) {
    var xhr = new XMLHttpRequest();
    xhr.open("GET", url(base, "status.json") + "?t=" + Date.now());
    xhr.onreadystatechange = function () {
        if (xhr.readyState !== XMLHttpRequest.DONE) return;
        if (xhr.status === 200 || xhr.status === 0) {
            try { onDone(JSON.parse(xhr.responseText)); return; } catch (e) {}
        }
        onDone(null);
    };
    xhr.send();
}

// download changelog.json -> list of change entries (newest first)
function fetchChangelog(base, onOk, onErr) {
    var xhr = new XMLHttpRequest();
    xhr.open("GET", url(base, "changelog.json") + "?t=" + Date.now());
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

// Compare two version strings the way RPM roughly does: split into runs of digits or
// letters, compare run by run (numerically for digit runs, so 1.10 > 1.9; a digit run
// outranks a letter run). Returns -1 if a < b, 0 if equal, 1 if a > b.
function verCmp(a, b) {
    a = String(a === undefined || a === null ? "" : a);
    b = String(b === undefined || b === null ? "" : b);
    if (a === b) return 0;
    var ra = a.match(/\d+|[a-zA-Z]+/g) || [];
    var rb = b.match(/\d+|[a-zA-Z]+/g) || [];
    var n = Math.min(ra.length, rb.length);
    for (var i = 0; i < n; i++) {
        var x = ra[i], y = rb[i];
        var xd = /^\d+$/.test(x), yd = /^\d+$/.test(y);
        if (xd && yd) {
            var xn = x.replace(/^0+(?=\d)/, ""), yn = y.replace(/^0+(?=\d)/, "");
            if (xn.length !== yn.length) return xn.length < yn.length ? -1 : 1;
            if (xn !== yn) return xn < yn ? -1 : 1;
        } else if (xd !== yd) {
            return xd ? 1 : -1; // a number is newer than a word (1.0 > 1.0beta)
        } else if (x !== y) {
            return x < y ? -1 : 1;
        }
    }
    if (ra.length !== rb.length) return ra.length < rb.length ? -1 : 1;
    return 0;
}

// Is the catalog version strictly newer than what is installed? (Never offer a downgrade.)
function isNewer(candidate, installed) {
    return verCmp(candidate, installed) > 0;
}

// Some installed apps don't expose a readable version to the sandbox: Android (APK)
// apps, and third-party Sailfish RPMs without an X-CallRack-Version marker. Since the
// client is the one installing them, it remembers the version it installed, keyed by
// app name, in one JSON-string setting. These helpers read/update that string.
function installedMap(json) {
    try { return JSON.parse(json || "{}") || {}; } catch (e) { return {}; }
}
function rememberedVersion(json, name) {
    var m = installedMap(json);
    return (name && m[name]) ? String(m[name]) : "";
}
function rememberInstalled(json, name, version) {
    var m = installedMap(json);
    if (name) m[name] = version || "";
    return JSON.stringify(m);
}
function forgetInstalled(json, name) {
    var m = installedMap(json);
    if (name && (name in m)) { delete m[name]; return JSON.stringify(m); }
    return json || "{}";
}
// The installed version to show, given file-based detection (""=not installed,
// "?"=installed but version unreadable, else a real version) and the remembered map.
// A real detected version wins; for "?" we fall back to what we recorded on install.
function effectiveVersion(rawDetected, json, name) {
    if (rawDetected === "") return "";
    if (rawDetected === "?") return rememberedVersion(json, name) || "?";
    return rawDetected;
}

// Human-readable byte size, e.g. "2.3 MB". Returns "" for 0/unknown.
function humanSize(bytes) {
    bytes = Number(bytes) || 0;
    if (bytes <= 0) return "";
    if (bytes < 1024) return bytes + " B";
    if (bytes < 1048576) return Math.round(bytes / 1024) + " kB";
    return (bytes / 1048576).toFixed(1) + " MB";
}

// Total download size for an app: its own RPM plus any feed dependencies. 0 if unknown.
function totalDownload(app) {
    var t = Number(app.download) || 0;
    var deps = app.deps || [];
    for (var i = 0; i < deps.length; i++) t += Number(deps[i].download) || 0;
    return t;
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
