// mobiquo.js - client for the Tapatalk/mobiquo (XML-RPC) protocol for phpBB.
// Pure JS, no Qt dependency (own base64/UTF-8) - testable outside QML too.
// Parsing uses responseXML (the DOM from XMLHttpRequest).
.pragma library

// ---------- base64 + UTF-8 decoding ----------
var _B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

function b64ToBytes(input) {
    input = String(input).replace(/[^A-Za-z0-9+/=]/g, "");
    var bytes = [], i = 0;
    while (i < input.length) {
        var c1 = _B64.indexOf(input.charAt(i++));
        var c2 = _B64.indexOf(input.charAt(i++));
        var c3p = input.charAt(i++), c4p = input.charAt(i++);
        var c3 = _B64.indexOf(c3p), c4 = _B64.indexOf(c4p);
        var n = (c1 << 18) | (c2 << 12) | ((c3 < 0 ? 0 : c3) << 6) | (c4 < 0 ? 0 : c4);
        bytes.push((n >> 16) & 0xFF);
        if (c3p !== "=" && c3 >= 0) bytes.push((n >> 8) & 0xFF);
        if (c4p !== "=" && c4 >= 0) bytes.push(n & 0xFF);
    }
    return bytes;
}

function utf8BytesToStr(bytes) {
    var out = "", k = 0;
    while (k < bytes.length) {
        var b = bytes[k++];
        if (b < 0x80) {
            out += String.fromCharCode(b);
        } else if (b >= 0xC0 && b < 0xE0) {
            var b2 = bytes[k++] || 0;
            out += String.fromCharCode(((b & 0x1F) << 6) | (b2 & 0x3F));
        } else if (b >= 0xE0 && b < 0xF0) {
            var c2 = bytes[k++] || 0, c3 = bytes[k++] || 0;
            out += String.fromCharCode(((b & 0x0F) << 12) | ((c2 & 0x3F) << 6) | (c3 & 0x3F));
        } else {
            var d2 = bytes[k++] || 0, d3 = bytes[k++] || 0, d4 = bytes[k++] || 0;
            var cp = ((b & 0x07) << 18) | ((d2 & 0x3F) << 12) | ((d3 & 0x3F) << 6) | (d4 & 0x3F);
            cp -= 0x10000;
            out += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
        }
    }
    return out;
}

function b64utf8(s) { return utf8BytesToStr(b64ToBytes(s)); }

// base64 encode (for login) from UTF-8 text
function strToUtf8Bytes(str) {
    var bytes = [];
    for (var i = 0; i < str.length; i++) {
        var c = str.charCodeAt(i);
        if (c < 0x80) bytes.push(c);
        else if (c < 0x800) { bytes.push(0xC0 | (c >> 6), 0x80 | (c & 0x3F)); }
        else { bytes.push(0xE0 | (c >> 12), 0x80 | ((c >> 6) & 0x3F), 0x80 | (c & 0x3F)); }
    }
    return bytes;
}
function bytesToB64(bytes) {
    var out = "", i = 0;
    while (i < bytes.length) {
        var b1 = bytes[i++], b2 = (i < bytes.length ? bytes[i] : 0), b3 = (i + 1 < bytes.length ? bytes[i + 1] : 0);
        var has2 = i < bytes.length; i++; var has3 = i < bytes.length; i++;
        var n = (b1 << 16) | (b2 << 8) | b3;
        out += _B64.charAt((n >> 18) & 63) + _B64.charAt((n >> 12) & 63)
             + (has2 ? _B64.charAt((n >> 6) & 63) : "=") + (has3 ? _B64.charAt(n & 63) : "=");
    }
    return out;
}
function b64encodeUtf8(str) { return bytesToB64(strToUtf8Bytes(str)); }

// ---------- DOM helpers ----------
function _elems(node) {
    var r = [], c = node.childNodes, i;
    for (i = 0; i < c.length; i++) if (c[i].nodeType === 1) r.push(c[i]);
    return r;
}
function _text(node) {
    var s = "", c = node.childNodes, i;
    for (i = 0; i < c.length; i++)
        if (c[i].nodeType === 3 || c[i].nodeType === 4) s += c[i].nodeValue;
    return s;
}

// ---------- XML-RPC value -> JS ----------
function parseValue(valueEl) {
    var kids = _elems(valueEl);
    if (kids.length === 0) return _text(valueEl);          // bare string
    var el = kids[0], tag = el.nodeName;
    if (tag === "string") return _text(el);
    if (tag === "int" || tag === "i4") return parseInt(_text(el), 10);
    if (tag === "boolean") return _text(el) === "1";
    if (tag === "double") return parseFloat(_text(el));
    if (tag === "base64") return b64utf8(_text(el));
    if (tag === "dateTime.iso8601") return _text(el);
    if (tag === "array") {
        var out = [], data = _elems(el)[0], i;
        if (data) { var vs = _elems(data); for (i = 0; i < vs.length; i++) out.push(parseValue(vs[i])); }
        return out;
    }
    if (tag === "struct") {
        var obj = {}, ms = _elems(el), i;
        for (i = 0; i < ms.length; i++) {
            var mk = _elems(ms[i]), name = null, val = null, j;
            for (j = 0; j < mk.length; j++) {
                if (mk[j].nodeName === "name") name = _text(mk[j]);
                else if (mk[j].nodeName === "value") val = parseValue(mk[j]);
            }
            if (name !== null) obj[name] = val;
        }
        return obj;
    }
    return _text(el);
}

function parseResponse(doc) {
    if (!doc || !doc.documentElement) return { ok: false, error: "no XML document" };
    var kids = _elems(doc.documentElement), i;
    for (i = 0; i < kids.length; i++) {
        if (kids[i].nodeName === "params") {
            var param = _elems(kids[i])[0];
            var value = param ? _elems(param)[0] : null;
            return { ok: true, value: value ? parseValue(value) : null };
        }
        if (kids[i].nodeName === "fault") {
            var fv = _elems(kids[i])[0];
            return { ok: false, fault: parseValue(fv) };
        }
    }
    return { ok: false, error: "no params/fault" };
}

// ---------- building the methodCall ----------
function _xmlEscape(s) {
    return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}
// p = a value; supports {s:"str"}, {i:int}, {b:true}, {b64:"utftext"}, or a plain string/number
function _paramXml(p) {
    if (p === null || p === undefined) return "";
    if (typeof p === "object") {
        if ("s" in p) return "<value><string>" + _xmlEscape(p.s) + "</string></value>";
        if ("i" in p) return "<value><int>" + (p.i | 0) + "</int></value>";
        if ("b" in p) return "<value><boolean>" + (p.b ? 1 : 0) + "</boolean></value>";
        if ("b64" in p) return "<value><base64>" + b64encodeUtf8(p.b64) + "</base64></value>";
    }
    if (typeof p === "number") return "<value><int>" + (p | 0) + "</int></value>";
    return "<value><string>" + _xmlEscape(p) + "</string></value>";
}
function buildCall(method, params) {
    var x = '<?xml version="1.0" encoding="UTF-8"?><methodCall><methodName>' + method + "</methodName><params>";
    if (params) for (var i = 0; i < params.length; i++) x += "<param>" + _paramXml(params[i]) + "</param>";
    return x + "</params></methodCall>";
}

// ---------- HTTP call ----------
// endpoint = ".../mobiquo/mobiquo.php"
function call(endpoint, method, params, onOk, onErr) {
    var xhr = new XMLHttpRequest();
    xhr.open("POST", endpoint);
    xhr.setRequestHeader("Content-Type", "text/xml; charset=UTF-8");
    xhr.onreadystatechange = function () {
        if (xhr.readyState !== XMLHttpRequest.DONE) return;
        if (xhr.status !== 200 && xhr.status !== 0) {
            if (onErr) onErr("HTTP " + xhr.status); return;
        }
        var res = parseResponse(xhr.responseXML);
        if (res.ok) { if (onOk) onOk(res.value); }
        else { if (onErr) onErr(res.fault ? JSON.stringify(res.fault) : (res.error || "parse error")); }
    };
    xhr.send(buildCall(method, params));
}

// ---------- high-level methods ----------
function getForum(endpoint, onOk, onErr) { call(endpoint, "get_forum", [], onOk, onErr); }
function getTopic(endpoint, forumId, start, last, onOk, onErr) {
    call(endpoint, "get_topic", [{ s: String(forumId) }, { i: start }, { i: last }], onOk, onErr);
}
function getLatestTopic(endpoint, start, last, onOk, onErr) {
    call(endpoint, "get_latest_topic", [{ i: start }, { i: last }], onOk, onErr);
}
function getThread(endpoint, topicId, start, last, onOk, onErr) {
    call(endpoint, "get_thread", [{ s: String(topicId) }, { i: start }, { i: last }, { b: true }], onOk, onErr);
}
function login(endpoint, user, pass, onOk, onErr) {
    call(endpoint, "login", [{ b64: user }, { b64: pass }], onOk, onErr);
}
function logout(endpoint, onOk, onErr) {
    call(endpoint, "logout", [], onOk, onErr);
}
// reply_post(forum_id, topic_id, subject(base64), body(base64))
function replyPost(endpoint, forumId, topicId, subject, body, onOk, onErr) {
    call(endpoint, "reply_post",
        [{ s: String(forumId) }, { s: String(topicId) }, { b64: subject || "" }, { b64: body }],
        onOk, onErr);
}

// ---------- post content rendering ----------
// Content from the mobiquo API is a mix of HTML (e.g. <br>, smiley <img>) and
// BBCode ([img], [url], ...). Keep the HTML, convert the BBCode, auto-link bare
// URLs, and turn [img] into a block-image marker so the UI can render those as
// separate, width-limited images (text keeps inline smilies).
var IMG_MARK = "\u0000IMG:";

function prepareHtml(s) {
    if (!s) return "";
    s = String(s);
    // [img] -> block-image marker (rendered as a separate scaled Image)
    s = s.replace(/\[img[^\]]*\]\s*([^\[]+?)\s*\[\/img\]/gi, IMG_MARK + "$1\u0000");
    // links
    s = s.replace(/\[url=([^\]]+)\]([\s\S]*?)\[\/url\]/gi, '<a href="$1">$2</a>');
    s = s.replace(/\[url\]([^\[]+)\[\/url\]/gi, '<a href="$1">$1</a>');
    // basic formatting
    s = s.replace(/\[b\]([\s\S]*?)\[\/b\]/gi, '<b>$1</b>');
    s = s.replace(/\[i\]([\s\S]*?)\[\/i\]/gi, '<i>$1</i>');
    s = s.replace(/\[u\]([\s\S]*?)\[\/u\]/gi, '<u>$1</u>');
    // quote / code
    s = s.replace(/\[quote(?:=[^\]]*)?\]/gi, '<br><i>» ');
    s = s.replace(/\[\/quote\]/gi, '</i><br>');
    s = s.replace(/\[code\]([\s\S]*?)\[\/code\]/gi, '<tt>$1</tt>');
    // drop any remaining BBCode tags (keep HTML intact)
    s = s.replace(/\[\/?[a-z][^\]]*\]/gi, '');
    // auto-link bare URLs (preceded by start, whitespace or '('; skips attr/text)
    s = s.replace(/(^|[\s(])(https?:\/\/[^\s<)\]]+)/gi, '$1<a href="$2">$2</a>');
    return s;
}

// Format a post timestamp (ISO8601, basic or extended) into a human string
// like "11. 10. 2024 14:23". No timezone math (shows the server's time as-is);
// unrecognized values are returned unchanged.
function formatTime(s) {
    if (!s) return "";
    s = String(s).trim();
    var m = s.match(/^(\d{4})-?(\d{2})-?(\d{2})[T ](\d{2}):(\d{2})/);
    if (!m) return s;
    return parseInt(m[3], 10) + ". " + parseInt(m[2], 10) + ". " + m[1] + " " + m[4] + ":" + m[5];
}

// Split prepared content into an ordered list of parts:
//   { t: "text", v: "<html>" }  or  { t: "img", v: "url" }
function postParts(raw) {
    var html = prepareHtml(raw);
    var parts = [];
    var re = /\u0000IMG:([^\u0000]+)\u0000/g;
    var last = 0, m;
    while ((m = re.exec(html)) !== null) {
        if (m.index > last) parts.push({ t: "text", v: html.substring(last, m.index) });
        parts.push({ t: "img", v: m[1] });
        last = re.lastIndex;
    }
    if (last < html.length) parts.push({ t: "text", v: html.substring(last) });
    return parts;
}

// Shared session state (the network cookie jar keeps the login for this app run).
var session = { user: "" };
