import Toybox.Lang;
import Toybox.Test;
using Toybox.System;

// Phone-app data sources (WheelLife string protocol, DarknessBot dictionary).
(:test)
module PhoneSourceTests {
  function resetState() as Void {
    PhoneSource.lastRxTime = null;
    PhoneSource.hasData = false;
    eucData.speed = 0.0;
    eucData.battery = 0;
    eucData.hPWM = 0.0;
    eucData.voltage = 0.0;
    eucData.current = 0.0;
    eucData.temperature = 0.0;
    eucData.tripDistance = 0.0;
    eucData.totalDistance = 0.0;
    eucData.hasVoltage = true;
    eucData.hasCurrent = true;
    eucData.hasTemp = true;
    eucData.hasPWM = true;
    eucData.hasBatt = true;
  }

  (:test)
  function wheelLifeAppliesLiveSnapshot(logger as Logger) as Boolean {
    resetState();
    var d = {
      "v" => 1,
      "atMs" => 1764855000000l,
      "state" => "live",
      "ageMs" => 120,
      "brand" => "Leaperkim",
      "fields" => {
        "speedKmh" => { "value" => 31.2, "status" => "verified" },
        "batteryPercent" => { "value" => 78, "status" => "verified" },
        "voltageV" => { "value" => 126.4, "status" => "verified" },
        "currentA" => { "value" => 12.5, "status" => "verified" },
        "pwmPercent" => { "value" => 41.0, "status" => "verified" },
        "temperatureC" => { "value" => null, "status" => "unavailable" },
        "odometerKm" => { "value" => 1234.56, "status" => "verified" },
        "tripKm" => { "value" => 12.34, "status" => "verified" },
      },
      "alarms" => [],
    };
    var ok = PhoneSource.applyWheelLife(d);
    ok = ok && eucData.speed == 31.2f && eucData.battery == 78.0f;
    ok = ok && eucData.voltage == 126.4f && eucData.current == 12.5f;
    ok = ok && eucData.hPWM == 41.0f;
    ok = ok && eucData.totalDistance == 1234.56f && eucData.tripDistance == 12.34f;
    ok = ok && eucData.hasVoltage && eucData.hasCurrent && eucData.hasPWM;
    ok = ok && !eucData.hasTemp; // null / unavailable
    resetState();
    return ok;
  }

  (:test)
  function wheelLifeIgnoresStaleAndDisconnected(logger as Logger) as Boolean {
    resetState();
    var off = {
      "speedKmh" => { "value" => null, "status" => "unavailable" },
    };
    var ok = !PhoneSource.applyWheelLife({ "state" => "stale", "fields" => off });
    ok = ok && !PhoneSource.applyWheelLife({ "state" => "disconnected", "fields" => off });
    ok = ok && !PhoneSource.applyWheelLife({ "error" => "unauthorized" });
    ok = ok && eucData.speed == 0.0;
    resetState();
    return ok;
  }

  (:test)
  function wheelLifeUrlNormalised(logger as Logger) as Boolean {
    var k = "0123456789abcdef0123456789abcdef";
    var pasted = "http://192.168.1.20:8686/v1/telemetry?token=" + k;
    var want = "http://127.0.0.1:8686/v1/telemetry";
    var ok = PhoneSource.wheelLifeUrl(pasted).equals(want);
    ok = ok && PhoneSource.wheelLifeUrl("  " + pasted + "\n").equals(want);
    ok = ok && PhoneSource.wheelLifeUrl("172.20.10.1:8686/v1/telemetry?token=" + k).equals(want);
    ok = ok && PhoneSource.wheelLifeUrl("http://192.168.1.20:8686/v1/stream?token=" + k).equals(want);
    ok = ok && PhoneSource.wheelLifeUrl("192.168.1.20/?token=" + k).equals(want);
    ok = ok && PhoneSource.wheelLifeUrl(" " + k + " ").equals(want); // bare key
    ok = ok && PhoneSource.wheelLifeUrl("") == null && PhoneSource.wheelLifeUrl(null) == null;
    if (!ok) {
      logger.error("url: " + PhoneSource.wheelLifeUrl(pasted));
    }
    return ok;
  }

  (:test)
  function wheelLifeTokenExtracted(logger as Logger) as Boolean {
    var k = "0123456789abcdef0123456789abcdef";
    var ok = k.equals(PhoneSource.wheelLifeToken("http://192.168.1.20:8686/v1/telemetry?token=" + k));
    ok = ok && k.equals(PhoneSource.wheelLifeToken(" http://x:8686/v1/stream?a=1&token=" + k + "&b=2 "));
    ok = ok && k.equals(PhoneSource.wheelLifeToken(k)); // bare key pasted
    ok = ok && PhoneSource.wheelLifeToken("http://192.168.1.20:8686/v1/telemetry") == null;
    ok = ok && PhoneSource.wheelLifeToken(null) == null;
    return ok;
  }

  (:test)
  function darknessBotApplies(logger as Logger) as Boolean {
    resetState();
    var d = {
      "connected" => 1,
      "speed" => 32.5,
      "voltage" => 84.1,
      "current" => 12.0,
      "temperature" => 41.0,
      "pwm" => 48.0,
      "battery" => 77.0,
      "distance" => 3.5,
      "totalMileage" => 1200.0,
    };
    var ok = PhoneSource.applyDarknessBot(d);
    ok = ok && eucData.speed == 32.5f && eucData.voltage == 84.1f;
    ok = ok && eucData.current == 12.0f && eucData.temperature == 41.0f;
    ok = ok && eucData.hPWM == 48.0f && eucData.battery == 77.0f;
    ok = ok && eucData.tripDistance == 3.5f && eucData.totalDistance == 1200.0f;
    ok = ok && eucData.hasVoltage && eucData.hasTemp;
    resetState();
    return ok;
  }

  (:test)
  function darknessBotDisconnectedAndMissing(logger as Logger) as Boolean {
    resetState();
    var ok = !PhoneSource.applyDarknessBot({ "connected" => 2, "speed" => 10.0 });
    ok = ok && eucData.speed == 0.0;
    ok = ok && PhoneSource.applyDarknessBot({ "connected" => 1, "speed" => 10.0 });
    ok = ok && !eucData.hasVoltage && !eucData.hasTemp && !eucData.hasBatt;
    resetState();
    return ok;
  }

  (:test)
  function unavailableFieldsShowDashes(logger as Logger) as Boolean {
    resetState();
    eucData.dataSource = 1;
    eucData.hasVoltage = false;
    var ok = PhoneSource.fieldUnavailable(1) && !PhoneSource.fieldUnavailable(0);
    eucData.dataSource = 0;
    ok = ok && !PhoneSource.fieldUnavailable(1); // BLE: everything available
    resetState();
    return ok;
  }
}

(:test)
module EucWorldLegacyTests {
  (:test)
  function legacyMainAndVoltage(logger as Logger) as Boolean {
    PhoneSourceTests.resetState();
    var ok = PhoneSource.applyEucWorldLegacy({
      "f" => 5, "vba" => 80, "vdi" => 3.2, "vsmg" => 65.0, "vsp" => 31.2, "vte" => 41.0,
    });
    ok = ok && eucData.speed == 31.2f && eucData.battery == 80.0f;
    ok = ok && eucData.hPWM == 35.0f && eucData.temperature == 41.0f && eucData.tripDistance == 3.2f;
    eucData.hasVoltage = false;
    ok = ok && PhoneSource.applyEucWorldLegacy({ "f" => 1, "vvo" => 96.4 });
    ok = ok && eucData.voltage == 96.4f && eucData.hasVoltage;
    ok = ok && eucData.hasTemp && eucData.hasPWM; // untouched by /voltage
    PhoneSourceTests.resetState();
    return ok;
  }

  (:test)
  function legacyNoWheel(logger as Logger) as Boolean {
    PhoneSourceTests.resetState();
    var ok = !PhoneSource.applyEucWorldLegacy({ "f" => 4 });
    ok = ok && !PhoneSource.applyEucWorldLegacy({ "f" => 0, "vsp" => 10.0 });
    ok = ok && !PhoneSource.applyEucWorldLegacy({ "vsp" => 10.0 });
    ok = ok && eucData.speed == 0.0;
    PhoneSourceTests.resetState();
    return ok;
  }

  (:test)
  function legacyPollOrder(logger as Logger) as Boolean {
    var got = "";
    for (var i = 0; i < 15; i++) {
      got += PhoneSource.legacyPath(i) + " ";
    }
    var want = "/voltage /distance /main /main /voltage /main /main /main /main /distance /main /main /main /main /current ";
    if (!got.equals(want)) {
      logger.error("got " + got);
      return false;
    }
    return true;
  }
}

(:test)
module EucWorldApiTests {
  (:test)
  function api268ArrayForm(logger as Logger) as Boolean {
    PhoneSourceTests.resetState();
    var d = {
      "values" => [
        { "v" => 80, "l" => true, "w" => "vba" },
        { "v" => 9.5, "l" => true, "w" => "vcu" },
        { "v" => 3.2, "l" => true, "w" => "vdi" },
        { "v" => 1234.5, "l" => true, "w" => "vdt" },
        { "v" => 70.0, "l" => true, "w" => "vsmg" },
        { "v" => 28.4, "l" => true, "w" => "vsp" },
        { "v" => 0.0, "l" => false, "w" => "vte" },
        { "v" => 96.4, "l" => true, "w" => "vvo" },
      ],
    };
    var ok = PhoneSource.applyEucWorldApi(d);
    ok = ok && eucData.battery == 80.0f && eucData.speed == 28.4f && eucData.hPWM == 30.0f;
    ok = ok && eucData.voltage == 96.4f && eucData.current == 9.5f;
    ok = ok && eucData.tripDistance == 3.2f && eucData.totalDistance == 1234.5f;
    ok = ok && !eucData.hasTemp; // "l": false
    PhoneSourceTests.resetState();
    return ok;
  }

  (:test)
  function api268NoWheel(logger as Logger) as Boolean {
    PhoneSourceTests.resetState();
    // what EUC World 2.68 answered with no wheel connected
    var d = {
      "values" => [
        { "v" => 0.0, "l" => false, "w" => "vba" },
        { "v" => 0.0, "l" => false, "w" => "vsp" },
      ],
    };
    var ok = !PhoneSource.applyEucWorldApi(d) && eucData.speed == 0.0;
    PhoneSourceTests.resetState();
    return ok;
  }

  (:test)
  function apiOldDictForm(logger as Logger) as Boolean {
    PhoneSourceTests.resetState();
    var ok = PhoneSource.applyEucWorldApi({
      "vba" => { "v" => 64 }, "vsp" => { "v" => 20.0 }, "vsmg" => { "v" => 80.0 },
    });
    ok = ok && eucData.battery == 64.0f && eucData.speed == 20.0f && eucData.hPWM == 20.0f;
    ok = ok && !PhoneSource.applyEucWorldApi({ "vba" => { "v" => null } });
    PhoneSourceTests.resetState();
    return ok;
  }
}

// Phone app alarms -> [kind, text] played through EUCAlarms.checkAppAlarm.
(:test)
module AppAlarmTests {
  (:test)
  function wheelLifeNames(logger as Logger) as Boolean {
    var none = PhoneSource.wheelLifeAlarm([]);
    var miss = PhoneSource.wheelLifeAlarm(null);
    var spd = PhoneSource.wheelLifeAlarm(["speed"]);
    var top = PhoneSource.wheelLifeAlarm(["speed", "motorTemperature", "pwm"]);
    var tmp = PhoneSource.wheelLifeAlarm(["battery", "batteryTemperature"]);
    var bat = PhoneSource.wheelLifeAlarm(["battery"]);
    var unk = PhoneSource.wheelLifeAlarm(["somethingNew"]);
    return none[0] == EUCAlarms.APP_NONE && miss[0] == EUCAlarms.APP_NONE &&
      spd[0] == EUCAlarms.APP_SPEED && (spd[1] as String).equals("Speed") &&
      top[0] == EUCAlarms.APP_PWM && (top[1] as String).equals("PWM") &&
      tmp[0] == EUCAlarms.APP_TEMP &&
      bat[0] == EUCAlarms.APP_SPEED && (bat[1] as String).equals("Battery") &&
      unk[0] == EUCAlarms.APP_SPEED;
  }

  (:test)
  function eucWorldBits(logger as Logger) as Boolean {
    return PhoneSource.eucWorldAlarm(null)[0] == EUCAlarms.APP_NONE &&
      PhoneSource.eucWorldAlarm(0)[0] == EUCAlarms.APP_NONE &&
      PhoneSource.eucWorldAlarm(0x80)[0] == EUCAlarms.APP_NONE && // data marker
      PhoneSource.eucWorldAlarm(1)[0] == EUCAlarms.APP_SPEED &&
      PhoneSource.eucWorldAlarm(0x200)[0] == EUCAlarms.APP_SPEED &&
      PhoneSource.eucWorldAlarm(0x20)[0] == EUCAlarms.APP_TEMP &&
      PhoneSource.eucWorldAlarm(0x400)[0] == EUCAlarms.APP_TEMP &&
      PhoneSource.eucWorldAlarm(0x10)[0] == EUCAlarms.APP_PWM &&
      PhoneSource.eucWorldAlarm(0x121)[0] == EUCAlarms.APP_PWM && // margin wins
      (PhoneSource.eucWorldAlarm(0x101)[1] as String).equals("Safety margin");
  }

  (:test)
  function staleClearsAlarm(logger as Logger) as Boolean {
    PhoneSource.appAlarm = [EUCAlarms.APP_PWM, "PWM"];
    PhoneSource.lastRxTime = null;
    var ok = PhoneSource.currentAlarm()[0] == EUCAlarms.APP_NONE;
    PhoneSource.lastRxTime = System.getTimer();
    ok = ok && PhoneSource.currentAlarm()[0] == EUCAlarms.APP_PWM;
    PhoneSource.lastRxTime = null;
    PhoneSource.appAlarm = [EUCAlarms.APP_NONE, ""];
    return ok;
  }
}
