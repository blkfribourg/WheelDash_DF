import Toybox.Lang;
using Toybox.Communications;
using Toybox.System;

// Wheel data coming from a phone app instead of the wheel's BLE frames.
//
//   eucData.dataSource == 1 : WheelLife   (polled over HTTP, "live data for displays")
//   eucData.dataSource == 2 : DarknessBot (phone app message, Dictionary)
//   eucData.dataSource == 3 : EUC World   (polled over HTTP)
//
// All of them write into the same eucData raw variables the BLE decoders use (speed in
// km/h, distances in km, temperature in C), so the rest of the data field is
// untouched. Values a source does not provide are flagged through
// eucData.hasVoltage / hasCurrent / hasTemp / hasPWM / hasBatt.
//
// Protocol notes:
//  - WheelLife: local HTTP server of the phone app (Settings > Live data for
//    displays, port 8686, /v1/telemetry). The user pastes the address shown
//    there, key included. Use 127.0.0.1 as host: Garmin Connect only allows
//    plain http to localhost.
//  - DarknessBot: documented in github.com/ILYA2606/DarknessBotGarmin README.
//    Only wheel-related keys are used; phone/app keys (settings.*, units, the
//    wheel's own limits) are ignored.
module PhoneSource {
  // No valid data for this long -> data is considered stale.
  const STALE_MS = 6000;

  var lastRxTime = null; // System.getTimer() of the last accepted message
  var hasData = false; // at least one valid message since startup / disconnect
  // Why the last HTTP poll gave no data (shown on the waiting screen), or null.
  var lastError = null;

  // Alarm the phone app reports, from the last reply: [kind, text] with kind
  // one of EUCAlarms.APP_*. Only WheelLife and EUC World's 8281 server send
  // alarms; the 8080 API and DarknessBot have none.
  var appAlarm = [EUCAlarms.APP_NONE, ""];

  //! WheelLife "alarms" (names of the alarms active in the app, e.g.
  //! ["speed", "pwm"]) -> [kind, text] of the most urgent one.
  function wheelLifeAlarm(alarms) as Array {
    var best = [EUCAlarms.APP_NONE, ""];
    if (!(alarms instanceof Array)) {
      return best;
    }
    for (var i = 0; i < alarms.size(); i++) {
      var a = alarms[i];
      if (!(a instanceof String)) {
        continue;
      }
      var s = a.toLower();
      var al;
      if (s.equals("pwm")) {
        al = [EUCAlarms.APP_PWM, "PWM"];
      } else if (s.find("temperature") != null) {
        al = [EUCAlarms.APP_TEMP, "Temperature"];
      } else if (s.equals("speed")) {
        al = [EUCAlarms.APP_SPEED, "Speed"];
      } else if (s.equals("battery")) {
        al = [EUCAlarms.APP_SPEED, "Battery"];
      } else {
        al = [EUCAlarms.APP_SPEED, a]; // unknown name: still alert
      }
      if ((al[0] as Number) > (best[0] as Number)) {
        best = al;
      }
    }
    return best;
  }

  //! EUC World 8281 "a": bitmask of the alarms raised since the last request
  //! (EUC World clears it on each read). Bits: 0-2 speed 1st/2nd/3rd, 3 peak
  //! current, 4 sustained current, 5 temperature, 6 overvoltage, 7 data
  //! marker (not an alarm), 8 safety margin, 9 speed limit, 10 undervoltage,
  //! 11 tire pressure.
  function eucWorldAlarm(mask) as Array {
    var m = toNum(mask);
    if (m == null) {
      return [EUCAlarms.APP_NONE, ""];
    }
    var a = m.toNumber();
    if ((a & 0x100) != 0) {
      return [EUCAlarms.APP_PWM, "Safety margin"];
    }
    if ((a & 0x18) != 0) {
      return [EUCAlarms.APP_PWM, "Current"];
    }
    if ((a & 0x20) != 0) {
      return [EUCAlarms.APP_TEMP, "Temperature"];
    }
    if ((a & 0x440) != 0) {
      return [EUCAlarms.APP_TEMP, "Voltage"];
    }
    if ((a & 0x800) != 0) {
      return [EUCAlarms.APP_TEMP, "Tire pressure"];
    }
    if ((a & 0x207) != 0) {
      return [EUCAlarms.APP_SPEED, "Speed"];
    }
    return [EUCAlarms.APP_NONE, ""];
  }

  //! The app alarm to play now: none once the data has gone stale.
  function currentAlarm() as Array {
    return isFresh() ? appAlarm : [EUCAlarms.APP_NONE, ""];
  }

  //! True while the last accepted message is recent enough to be shown as live.
  function isFresh() as Boolean {
    if (lastRxTime == null) {
      return false;
    }
    var age = System.getTimer() - lastRxTime;
    return age >= 0 && age < STALE_MS;
  }

  //! Register for phone app messages. Safe to call on devices without support.
  function register(callback) as Void {
    if (eucData.dataSource != 2) {
      return; // WheelLife and EUC World are polled, they do not push messages
    }
    if (Communications has :registerForPhoneAppMessages) {
      try {
        Communications.registerForPhoneAppMessages(callback);
      } catch (e instanceof Lang.Exception) {
        // not available for this app type / device
      }
    }
  }

  // ---------------------------------------------------------------- EUC World
  // Same approach as the WheelDash watch app (BLE/EUCWorldCompat.mc): EUC World
  // exposes a local HTTP server on the phone, reached through the phone's
  // connection with makeWebRequest. Two interfaces, tried in turn: the one
  // that answers is kept, and a failed request switches to the other.
  //  - web server, port 8080 (EUC World: Settings > Web server):
  //    /api/values. EUC World 2.68 answers
  //    {"values":[{"w":"vsp","v":31.2,"l":true}, ...]}; the older
  //    {"vsp":{"v":31.2}, ...} form (WheelDash, mock) is read too.
  //  - legacy, port 8281 (only up while EUC World's Connect IQ service runs):
  //    /main every poll, /voltage, /distance and /current in turn every 5th
  //    poll; replies carry the connection flag "f".
  const EUCWORLD_API =
    "http://127.0.0.1:8080/api/values?filter=vba|vsp|vdi|vsmg|vte|vvo|vdt|vcu&attrs=0";
  const EUCWORLD_LEGACY = "http://127.0.0.1:8281";
  var legacyCount = 0;
  var eucWorldLegacy = false; // interface in use: false = 8080, true = 8281
  var eucWorldLastLegacy = false; // interface of the request in flight

  //! Legacy endpoint for poll number n: the slow values first (as WheelDash
  //! does on its first call), then /main with one slow value every 5th poll.
  function legacyPath(n as Number) as String {
    if (n == 0) {
      return "/voltage";
    }
    if (n == 1) {
      return "/distance";
    }
    if (n % 5 == 4) {
      var slow = ["/voltage", "/distance", "/current"];
      return slow[(n / 5) % 3];
    }
    return "/main";
  }
  var reqInFlight = false;
  var reqStartTime = 0;

  //! Call once per compute() for the HTTP sources: sends a request unless one
  //! is still pending (a lost request is given up after 5 s).
  function poll() as Void {
    var now = System.getTimer();
    if (reqInFlight && now - reqStartTime < 5000 && now >= reqStartTime) {
      return;
    }
    if (!(Communications has :makeWebRequest)) {
      lastError = "no web requests";
      return;
    }
    var url;
    var options = {
      :method => Communications.HTTP_REQUEST_METHOD_GET,
      :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON,
    };
    if (eucData.dataSource == 1) {
      url = wheelLifeUrl(eucData.wheelLifeUrl);
      if (url == null) {
        lastError = "no key set";
        return;
      }
      // The key goes in a header, not in the URL: WheelLife accepts
      // "Authorization: Bearer <key>", and a query string may not reach it
      // unchanged through Garmin Connect (seen as 401 from an iPhone).
      var token = wheelLifeToken(eucData.wheelLifeUrl);
      if (token == null) {
        lastError = "no key set";
        return;
      }
      options.put(:headers, { "Authorization" => "Bearer " + token });
    } else if (eucData.dataSource == 3) {
      if (eucWorldLegacy) {
        url = EUCWORLD_LEGACY + legacyPath(legacyCount);
        legacyCount = legacyCount >= 1000 ? 2 : legacyCount + 1;
      } else {
        url = EUCWORLD_API;
      }
      eucWorldLastLegacy = eucWorldLegacy;
      options.put(:headers, {
        "Content-Type" => Communications.REQUEST_CONTENT_TYPE_URL_ENCODED,
      });
    } else {
      return;
    }
    reqInFlight = true;
    reqStartTime = now;
    try {
      Communications.makeWebRequest(
        url,
        null,
        options,
        new Lang.Method(PhoneSource, :onHttpResponse)
      );
    } catch (e instanceof Lang.Exception) {
      reqInFlight = false;
      lastError = "request failed";
    }
  }

  function onHttpResponse(
    responseCode as Number,
    data as Dictionary or String or Null
  ) as Void {
    reqInFlight = false;
    appAlarm = [EUCAlarms.APP_NONE, ""];
    if (responseCode != 200 || !(data instanceof Dictionary)) {
      // negative codes are Connect IQ / phone errors; Garmin Connect reports
      // any network error (connection refused included) as -300.
      lastError = "HTTP " + responseCode;
      if (eucData.dataSource == 3) {
        // try EUC World's other interface next time
        eucWorldLegacy = !eucWorldLastLegacy;
        lastError = (eucWorldLastLegacy ? "8281 " : "8080 ") + lastError;
      }
      return;
    }
    var ok = false;
    if (eucData.dataSource == 1) {
      ok = applyWheelLife(data);
      if (ok) {
        appAlarm = wheelLifeAlarm(data.get("alarms"));
      } else {
        var st = data.get("state");
        lastError = st instanceof String ? "wheel " + st : "bad reply";
      }
    } else if (eucData.dataSource == 3) {
      ok = eucWorldLastLegacy
        ? applyEucWorldLegacy(data)
        : applyEucWorldApi(data);
      if (!ok) {
        lastError = "no wheel";
      } else if (eucWorldLastLegacy) {
        appAlarm = eucWorldAlarm(data.get("a"));
      }
    }
    if (ok) {
      lastRxTime = System.getTimer();
      hasData = true;
      lastError = null;
    }
  }

  //! EUC World web server (8080) reply -> {key => value or null}. Accepts the
  //! 2.68 array form {"values":[{"w":"vba","v":80,"l":true}, ...]} (an entry
  //! with "l" false counts as no value) and the older {"vba":{"v":80}, ...}.
  function eucWorldApiValues(d as Dictionary) as Dictionary {
    var out = {};
    var arr = d.get("values");
    if (arr instanceof Array) {
      for (var i = 0; i < arr.size(); i++) {
        var e = arr[i];
        if (e instanceof Dictionary) {
          var w = e.get("w");
          if (w instanceof String) {
            var l = e.get("l");
            out.put(w, (l instanceof Boolean && !l) ? null : toNum(e.get("v")));
          }
        }
      }
      return out;
    }
    var keys = d.keys();
    for (var i = 0; i < keys.size(); i++) {
      var e = d.get(keys[i]);
      if (e instanceof Dictionary) {
        out.put(keys[i], toNum(e.get("v")));
      }
    }
    return out;
  }

  //! Store an 8080 reply in eucData. False when EUC World reports no wheel
  //! (no valid battery %, as WheelDash checks).
  function applyEucWorldApi(d as Dictionary) as Boolean {
    var m = eucWorldApiValues(d);
    var vba = m.get("vba");
    if (vba == null) {
      return false;
    }
    eucData.battery = vba;
    eucData.hasBatt = true;
    var vsp = m.get("vsp");
    if (vsp != null) {
      eucData.speed = vsp;
    }
    var vdi = m.get("vdi");
    if (vdi != null) {
      eucData.tripDistance = vdi;
    }
    var vdt = m.get("vdt");
    if (vdt != null) {
      eucData.totalDistance = vdt;
    }
    var vsmg = m.get("vsmg"); // safety margin, PWM = 100 - margin
    eucData.hasPWM = vsmg != null;
    if (vsmg != null) {
      eucData.hPWM = 100.0 - (vsmg as Float);
    }
    var vte = m.get("vte");
    eucData.hasTemp = vte != null;
    if (vte != null) {
      eucData.temperature = vte;
    }
    var vvo = m.get("vvo");
    eucData.hasVoltage = vvo != null;
    if (vvo != null) {
      eucData.voltage = vvo;
    }
    var vcu = m.get("vcu"); // battery current
    eucData.hasCurrent = vcu != null;
    if (vcu != null) {
      eucData.current = vcu;
    }
    return true;
  }

  //! Legacy 8281 reply: {"f": 5, "vsp": 31.2, ...}. "f" 5 or 1 = wheel
  //! connected, 4 or 0 = none. Each endpoint carries only some keys, so only
  //! the keys present are stored (and only their availability flags change).
  function applyEucWorldLegacy(d as Dictionary) as Boolean {
    var f = toNum(d.get("f"));
    if (f == null || (f != 5.0 && f != 1.0)) {
      return false;
    }
    if (d.hasKey("vba")) {
      var vba = toNum(d.get("vba"));
      eucData.hasBatt = vba != null;
      if (vba != null) {
        eucData.battery = vba;
      }
    }
    var vsp = toNum(d.get("vsp"));
    if (vsp != null) {
      eucData.speed = vsp;
    }
    var vdi = toNum(d.get("vdi"));
    if (vdi != null) {
      eucData.tripDistance = vdi;
    }
    var vdt = toNum(d.get("vdt"));
    if (vdt != null) {
      eucData.totalDistance = vdt;
    }
    if (d.hasKey("vsmg")) {
      var vsmg = toNum(d.get("vsmg"));
      eucData.hasPWM = vsmg != null;
      if (vsmg != null) {
        eucData.hPWM = 100.0 - vsmg;
      }
    }
    if (d.hasKey("vte")) {
      var vte = toNum(d.get("vte"));
      eucData.hasTemp = vte != null;
      if (vte != null) {
        eucData.temperature = vte;
      }
    }
    if (d.hasKey("vvo")) {
      var vvo = toNum(d.get("vvo"));
      eucData.hasVoltage = vvo != null;
      if (vvo != null) {
        eucData.voltage = vvo;
      }
    }
    if (d.hasKey("vcu")) {
      var vcu = toNum(d.get("vcu"));
      eucData.hasCurrent = vcu != null;
      if (vcu != null) {
        eucData.current = vcu;
      }
    }
    return true;
  }

  //! Entry point for every PhoneAppMessage.data (DarknessBot).
  function onMessage(data) as Void {
    if (eucData.dataSource == 2 && data instanceof Dictionary) {
      if (applyDarknessBot(data)) {
        lastRxTime = System.getTimer();
        hasData = true;
      }
    }
  }

  //! Value (Number/Float/Long/Double or numeric String) -> Float, else null.
  function toNum(x) {
    if (x == null) {
      return null;
    }
    if (x instanceof String) {
      return x.toFloat();
    }
    if (
      x instanceof Number ||
      x instanceof Float ||
      x instanceof Long ||
      x instanceof Double
    ) {
      return x.toFloat();
    }
    return null;
  }

  // ---------------------------------------------------------------- WheelLife

  //! The address pasted from WheelLife's settings, made usable: trimmed,
  //! host replaced by 127.0.0.1 (WheelLife shows the phone's Wi-Fi address,
  //! but Garmin Connect only allows plain http to localhost), port 8686 added
  //! when missing, query (the key) removed, path set to /v1/telemetry (also
  //! when /v1/stream, SSE, was pasted). Null when nothing is set.
  function wheelLifeUrl(raw) as String? {
    if (raw == null || !(raw instanceof String)) {
      return null;
    }
    var u = trim(raw);
    if (u.length() == 0) {
      return null;
    }
    if (wheelLifeToken(u) != null && u.find("token=") == null) {
      return "http://127.0.0.1:8686/v1/telemetry"; // only the key was given
    }
    var sch = u.find("://");
    if (sch != null) {
      u = u.substring(sch + 3, u.length());
    }
    // u is now host[:port][/path?query]
    var slash = u.find("/");
    var hostPort = slash == null ? u : u.substring(0, slash);
    var rest = slash == null ? "" : u.substring(slash, u.length());
    var colon = hostPort.find(":");
    var port = colon == null ? "8686" : hostPort.substring(colon + 1, hostPort.length());
    var q = rest.find("?");
    var path = q == null ? rest : rest.substring(0, q);
    if (path.length() <= 1 || path.equals("/v1/stream")) {
      path = "/v1/telemetry";
    }
    return "http://127.0.0.1:" + port + path;
  }

  //! The key from the pasted address ("...?token=<key>"), or the pasted text
  //! itself when it is a bare 32-character key. Null when there is none.
  function wheelLifeToken(raw) as String? {
    if (raw == null || !(raw instanceof String)) {
      return null;
    }
    var u = trim(raw);
    var t = u.find("token=");
    if (t == null) {
      return (u.length() == 32 && u.find("/") == null && u.find(":") == null) ? u : null;
    }
    var k = u.substring(t + 6, u.length());
    var amp = k.find("&");
    if (amp != null) {
      k = k.substring(0, amp);
    }
    return k.length() > 0 ? k : null;
  }

  function trim(s as String) as String {
    var a = 0;
    var b = s.length();
    while (a < b && " \t\r\n".find(s.substring(a, a + 1)) != null) {
      a++;
    }
    while (b > a && " \t\r\n".find(s.substring(b - 1, b)) != null) {
      b--;
    }
    return s.substring(a, b);
  }

  //! {"fields": {"speedKmh": {"value": 31.2, "status": "verified"}, ...}}
  //! -> value of one field, or null when missing / unavailable.
  function wheelLifeValue(fields as Dictionary, key as String) {
    var e = fields.get(key);
    if (e instanceof Dictionary) {
      return toNum(e.get("value"));
    }
    return null;
  }

  //! Store a WheelLife /v1/telemetry snapshot in eucData. False unless the
  //! phone reports a live wheel ("stale" / "disconnected" carry no values).
  function applyWheelLife(d as Dictionary) as Boolean {
    var state = d.get("state");
    if (!(state instanceof String) || !state.equals("live")) {
      return false;
    }
    var fields = d.get("fields");
    if (!(fields instanceof Dictionary)) {
      return false;
    }
    var spd = wheelLifeValue(fields, "speedKmh");
    if (spd != null) {
      eucData.speed = spd;
    }
    var batt = wheelLifeValue(fields, "batteryPercent");
    eucData.hasBatt = batt != null;
    if (batt != null) {
      eucData.battery = batt;
    }
    var v = wheelLifeValue(fields, "voltageV");
    eucData.hasVoltage = v != null;
    if (v != null) {
      eucData.voltage = v;
    }
    var c = wheelLifeValue(fields, "currentA");
    eucData.hasCurrent = c != null;
    if (c != null) {
      eucData.current = c;
    }
    var pwm = wheelLifeValue(fields, "pwmPercent");
    eucData.hasPWM = pwm != null;
    if (pwm != null) {
      eucData.hPWM = pwm;
    }
    var t = wheelLifeValue(fields, "temperatureC");
    eucData.hasTemp = t != null;
    if (t != null) {
      eucData.temperature = t;
    }
    var odo = wheelLifeValue(fields, "odometerKm");
    if (odo != null) {
      eucData.totalDistance = odo;
    }
    var trip = wheelLifeValue(fields, "tripKm");
    if (trip != null) {
      eucData.tripDistance = trip;
    }
    return true;
  }

  // -------------------------------------------------------------- DarknessBot

  //! Store a DarknessBot message in eucData. False if it carries no usable
  //! data (wheel disconnected).
  function applyDarknessBot(d as Dictionary) as Boolean {
    var connected = toNum(d.get("connected"));
    if (connected != null && connected != 1) {
      // 2 = transport disconnected: nothing to show, go back to "waiting".
      lastRxTime = null;
      hasData = false;
      return false;
    }
    var spd = toNum(d.get("speed"));
    if (spd != null) {
      eucData.speed = spd;
    }
    var v = toNum(d.get("voltage"));
    eucData.hasVoltage = v != null;
    if (v != null) {
      eucData.voltage = v;
    }
    var c = toNum(d.get("current"));
    eucData.hasCurrent = c != null;
    if (c != null) {
      eucData.current = c;
    }
    var t = toNum(d.get("temperature")); // mainboard, always in C
    eucData.hasTemp = t != null;
    if (t != null) {
      eucData.temperature = t;
    }
    var pwm = toNum(d.get("pwm"));
    eucData.hasPWM = pwm != null;
    if (pwm != null) {
      eucData.hPWM = pwm;
    }
    var batt = toNum(d.get("battery"));
    eucData.hasBatt = batt != null;
    if (batt != null) {
      eucData.battery = batt;
    }
    var trip = toNum(d.get("distance"));
    if (trip != null) {
      eucData.tripDistance = trip;
    }
    var total = toNum(d.get("totalMileage"));
    if (total != null) {
      eucData.totalDistance = total;
    }
    return true;
  }

  // ------------------------------------------------------------- field helper

  //! True when the active source cannot provide the data field with this id
  //! (ids as in getFieldValues()), so the display must show "--".
  function fieldUnavailable(fieldType as Number) as Boolean {
    if (eucData.dataSource == 0) {
      return false;
    }
    if (!eucData.hasVoltage && (fieldType == 1 || fieldType == 14 || fieldType == 15)) {
      return true;
    }
    if (
      !eucData.hasCurrent &&
      (fieldType == 3 || fieldType == 16 || fieldType == 17 || fieldType == 20 || fieldType == 21)
    ) {
      return true;
    }
    if (!eucData.hasVoltage && (fieldType == 20 || fieldType == 21)) {
      return true;
    }
    if (!eucData.hasTemp && (fieldType == 4 || fieldType == 9 || fieldType == 10)) {
      return true;
    }
    if (!eucData.hasPWM && fieldType == 6) {
      return true;
    }
    if (
      !eucData.hasBatt &&
      (fieldType == 7 || fieldType == 8 || fieldType == 18 || fieldType == 19)
    ) {
      return true;
    }
    return false;
  }
}
