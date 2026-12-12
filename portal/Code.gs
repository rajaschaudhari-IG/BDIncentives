/**
 * ImpactGuru BD Incentive Portal (Google Apps Script web app).
 * Deploy: Execute as "Me", Who has access "Anyone within impactguru.com".
 * Data comes from the private sheet the Command Center publishes to. People never get access to the sheet:
 * this script reads it as the owner and returns only the rows the signed-in person may see.
 */
var SHEET_ID = 'PASTE_SHEET_ID_HERE';
var CACHE_MIN = 5;

function doGet() {
  return HtmlService.createHtmlOutputFromFile('Index')
    .setTitle('ImpactGuru BD Incentive')
    .addMetaTag('viewport', 'width=device-width, initial-scale=1');
}

function me_() { return String(Session.getActiveUser().getEmail() || '').trim().toLowerCase(); }

function cacheGet_(key) {
  var c = CacheService.getScriptCache(), n = c.get(key + ':n');
  if (!n) return null;
  var keys = []; for (var i = 0; i < +n; i++) keys.push(key + ':' + i);
  var parts = c.getAll(keys), out = '';
  for (var j = 0; j < keys.length; j++) { if (parts[keys[j]] == null) return null; out += parts[keys[j]]; }
  return JSON.parse(out);
}
function cachePut_(key, obj) {
  var s = JSON.stringify(obj), size = 90000, map = {}, n = Math.ceil(s.length / size) || 1;
  for (var i = 0; i < n; i++) map[key + ':' + i] = s.substr(i * size, size);
  map[key + ':n'] = String(n);
  try { CacheService.getScriptCache().putAll(map, CACHE_MIN * 60); } catch (e) {}
}
function values_(tab) {
  var key = 'v:' + tab, v = cacheGet_(key);
  if (v) return v;
  var sh = SpreadsheetApp.openById(SHEET_ID).getSheetByName(tab);
  v = sh ? sh.getDataRange().getDisplayValues() : [];
  cachePut_(key, v);
  return v;
}
function months_() {
  var key = 'months', m = cacheGet_(key);
  if (m) return m;
  m = SpreadsheetApp.openById(SHEET_ID).getSheets().map(function (s) { return s.getName(); })
    .filter(function (n) { return /^M_\d{4}-\d{2}$/.test(n); }).map(function (n) { return n.slice(2); }).sort().reverse();
  cachePut_(key, m);
  return m;
}
function access_(email) {
  return values_('Access').slice(1).filter(function (r) { return String(r[0]).trim().toLowerCase() === email && r[1]; })
    .map(function (r) { return { role: String(r[1]).trim().toUpperCase(), scope: String(r[2]).trim() }; });
}

/** Called by the page. Returns only what this person may see. */
function getData(month) {
  var email = me_();
  if (!email) return { error: 'Sign in with your ImpactGuru Google account to see your incentive.' };
  var acc = access_(email);
  if (!acc.length) return { email: email, error: 'You have not been given access yet. Ask your Super Admin to add ' + email + ' to the portal.' };
  var ms = months_();
  if (!ms.length) return { email: email, error: 'Nothing has been published yet.' };
  if (ms.indexOf(month) < 0) month = ms[0];
  var ok = function (r) {
    return acc.some(function (a) {
      if (a.role === 'ADMIN') return true;
      if (a.role === 'RH') return String(r[4]).trim() === a.scope;
      if (a.role === 'CL') return String(r[3]).trim() === a.scope;
      if (a.role === 'BD') return String(r[1]).trim() === a.scope;
      return false;
    });
  };
  var rows = values_('M_' + month).slice(1).filter(ok).map(function (r) {
    var d = {}; try { d = JSON.parse(r[7]); } catch (e) {}
    return { id: r[1], name: r[2], cl: r[3], rh: r[4], zone: r[5], city: r[6], d: d };
  });
  var ann = values_('Announcements').slice(1).map(function (r) { return { id: r[0], at: r[1], cat: r[2], title: r[3], body: r[4] }; });
  var meta = {}; values_('Meta').forEach(function (r) { meta[r[0]] = r[1]; });
  return { email: email, roles: acc.map(function (a) { return a.role === 'ADMIN' ? 'Admin' : a.role + ' · ' + a.scope; }),
    month: month, months: ms, rows: rows, ann: ann, synced: meta['Data synced'] || '' };
}
