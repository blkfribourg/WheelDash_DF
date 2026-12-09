module eucData {
  //var GUI = false;
  // Kingsong model -> pack-voltage-class lookup, shared by getBatteryPercentage().
  // Hoisted to module scope: these were previously re-allocated on every call
  // (every compute() tick while paired), which is unnecessary heap churn on a
  // RAM-constrained watch for data that never changes at runtime.
  const KSwheels84v = [
    "KS-18L",
    "KS-16X",
    "KS-16XF",
    "RW",
    "KS-18LH",
    "KS-18LY",
    "KS-S18",
  ];
  const KSwheels100v = ["KS-S19"];
  const KSwheels126v = ["KS-S20", "KS-S22"];

  var fieldNB;
  var fieldIDs;
  var JSONFetch = "";
  var settingsUrl;
  var ready = false;
  var settingsChanged = false;
  var profilesNb = 0;
  var loadedProfile = 1;
  var BLEReadInterval = 0;
  var BLEReadProcTime = 0;
  var BLEWriteInterval = 0;
  var DFComputeInterval = 0;
  var BLENotifRate = 0;
  var orangeColoringThreshold = 80;
  var redColoringThreshold = 90;
  var mainNumber = 0;
  var topBar = 0;
  var maxDisplayedSpeed = 0;
  var isFirst = false;
  var logoFill = "";
  var logoEmpty = "";
  var logoOffsetx = 0;
  var logoOffsety = 0;
  var fontID = 0;
  var logoColor = 0x1f1f1f;
  var txtColor = 0xffffff;
  var txtColor_unpr = 0xff8000;
  var linesColor = 0xffffff;
  var drawLines = true;
  var wheelBrand=1;
  var paired = false;
  // Where the wheel data comes from: 0 = wheel over BLE, 1 = WheelLife phone
  // app, 2 = DarknessBot phone app (see PhoneSource.mc). In 1 and 2 the DF never
  // scans for / pairs with a wheel; "paired" then means "fresh phone message".
  var dataSource = 0;
  // WheelLife "live data for displays" key (32 hex characters), or the whole
  // address shown by the app (http://<phone-ip>:8686/v1/telemetry?token=<key>).
  var wheelLifeUrl = "";
  // Which values the current source actually provides. Always true over BLE.
  // Phone sources set them per message so missing values show "--" and are not
  // recorded as zeros.
  var hasVoltage = true;
  var hasCurrent = true;
  var hasTemp = true;
  var hasPWM = true;
  var hasBatt = true;
  var debug = false;

  var displayNorth = false;
  var displayWind = false;
  var activityTimerTime = 0;
  // Calculated PWM variables :
  // PLEASE UPDATE WITH YOU OWN VALUES BEFORE USE !
  var rotationSpeed; // cutoff speed when freespin test performed
  var powerFactor; // 0.9 for better safety
  var rotationVoltage; // voltage when freespin test performed
  var speedCorrectionFactor = 1; // correct distance aswell ...
  var voltage_scaling = 1;
  var minCellVolt = 0.0;
  // Battery % the KingSong reports in 0xf6 (byte 4 - 1), null until it sends
  // a usable one. Cleared on each connection. As in the Amazfit build, it comes
  // before the voltage curve: it is the official app's first choice.
  var ksWheelSoc = null;
  var speed = 0.0;
  var correctedSpeed = 0.0;
  var CorrectedTotalDistance = 0.0;
  var CorrectedTripDistance = 0.0;
  var correctedTemperature = 0.0;
  var voltage = 0.0;
  var lowestBatteryPercentage = 101;
  var tripDistance = 0.0;
  var Phcurrent = 0.0;
  var current = 0.0;
  var temperature = 0.0;
  var maxTemperature = 65;
  var totalDistance = 0.0;
  var PWM = 0;
  var hPWM = 0.0;
  var currentCorrection;
  var gothPWN = false;
  var battery = 0;
  // Veteran specific
  var version = 0;
  var enableBeep = false;

  // Kingsong specific
  var KSName = "";
  var KS18L_scale_toggle = false;
  var model = "none";
  //var temperature2 = 0;
  //var cpuLoad = 0;

  //alarms
  var motorbikeHeadset = false;
  var alarmThreshold_PWM = 0;
  var alarmThreshold2_PWM = 0;
  var alarmThreshold_speed = 0;
  var alarmThreshold_temp = 0;
  var vibeIntensity = 90;

  //Varia
  var radar = null;
  var totalVehCount = 0;
  var variaTargetNb = 0;
  var variaTargetDist = 0;
  var variaTargetSpeed = 0;
  var timerState = -1;
  var variaCloseAlarmDistThr = 15;
  var variaFarAlarmDistThr = 50;

  var useRadar = false;

  // Engo
  var useEngo = false;
  var engoPaired = false;
  var engoPage = 3;
  var engoBattery = null;
  var engoTouch = 0;
  var engoPageNb = 3;
  var engoCfgUpdate = null;

  var turnId = null;
  var prevTurnId = "";
  var nextPointName = null;
  var nextPointDistance = null;

  var ETE = null;
  var ETA = null;

  var customLayout = true;

  // Units
  var convertToMiles = false;
  var convertToFahrenheit = false;

  //stats
  var engoMaxSpeed = 0.0;
  var engoAverageMovingSpeed = 0.0;
  var engoSessionDistance = 0.0;
  var engoCurrentBatteryPerc = 0.0;

  function getBatteryPercentage() {
    if (dataSource != 0) {
      return battery; // reported by the phone app
    }
    // If a min cell voltage has been set -> compute bat % using
    if (voltage != null) {
      if (minCellVolt != 0) {
        if (wheelBrand == 0) {
          // note this may not work for recent begode EUCs (reports real voltage)
          battery = estimateSoc(
            voltage * voltage_scaling,
            16 * voltage_scaling,
            minCellVolt
          );
        }
        if (wheelBrand == 1) {
          var cellNbS = 24;
          if (version < 4) {
            cellNbS = 24;
          }
          if (
            (version >= 4 && version < 5) ||
            (version >= 7 && version < 8) ||
            (version >= 43 && version < 44) ||
            (version >= 45 && version < 46)
          ) {
            cellNbS = 30;
          }
          if ((version >= 8 && version < 9) || (version >= 10 && version < 11)) {
            cellNbS = 42; // Oryx, Sherman P
          }
          if (
            (version >= 5 && version < 7) ||
            (version >= 9 && version < 10) ||
            (version >= 42 && version < 43) ||
            (version >= 44 && version < 45)
          ) {
            cellNbS = 36;
          }
          battery = estimateSoc(voltage, cellNbS, minCellVolt);
        }
        if (wheelBrand == 2) {
          var cellNbS = 20;
          if (KSwheels84v.indexOf(model) != -1) {
            cellNbS = 20;
          } else if (KSwheels100v.indexOf(model) != -1) {
            cellNbS = 24;
          } else if (KSwheels126v.indexOf(model) != -1) {
            cellNbS = 30;
          }
          battery = estimateSoc(voltage, cellNbS, minCellVolt);
        }
        if (wheelBrand == 4 || wheelBrand == 5) {
          var imCells = inmotionCells();
          battery = imCells == 0 ? 0.0 : estimateSoc(voltage, imCells, minCellVolt);
        }
      } else {
        // using better battery formula from wheellog
        // GOTWAY ---------------------------------------------------
        if (wheelBrand == 0) {
          if (voltage > 66.8) {
            battery = 100.0;
          } else if (voltage > 54.4) {
            battery = (voltage - 53.8) / 0.13;
          } else if (voltage > 52.9) {
            battery = (voltage - 52.9) / 0.325;
          } else {
            battery = 0.0;
          }
        }
        // ----------------------------------------------------------
        // VETERAN ------------------------------------------------
        if (wheelBrand == 1) {
          //  System.println(version);
          if (version < 4) {
            // Models before Patton
            if (voltage > 100.2) {
              battery = 100.0;
            } else if (voltage > 81.6) {
              battery = (voltage - 80.7) / 0.195;
            } else if (voltage > 79.35) {
              battery = (voltage - 79.35) / 0.4875;
            } else {
              battery = 0.0;
            }
          } else if (
            (version >= 4 && version < 5) ||
            (version >= 7 && version < 8) ||
            (version >= 43 && version < 44) ||
            (version >= 45 && version < 46)
          ) {
            // Patton, Patton S, Nosfet Aero, Nosfet Xeno
            if (voltage > 125.25) {
              battery = 100.0;
            } else if (voltage > 102.0) {
              battery = (voltage - 99.75) / 0.255;
            } else if (voltage > 96.0) {
              battery = (voltage - 96.0) / 0.675;
            } else {
              battery = 0.0;
            }
          } else if (
            (version >= 5 && version < 7) ||
            (version >= 9 && version < 10) ||
            (version >= 42 && version < 43) ||
            (version >= 44 && version < 45)
          ) {
            // Lynx, Lynx S, Sherman L, Nosfet Apex, Nosfet Aeon
            if (voltage > 150.3) {
              battery = 100.0;
            } else if (voltage > 122.4) {
              battery = (voltage - 119.7) / 0.306;
            } else if (voltage > 115.2) {
              battery = (voltage - 115.2) / 0.81;
            } else {
              battery = 0.0;
            }
          } else if ((version >= 8 && version < 9) || (version >= 10 && version < 11)) {
            // Oryx, Sherman P (42S). The Sherman P is version 10 in the Amazfit
            // build: its firmware calls itself "Sherman-P", 176.4 V = 42 x 4.2 V.
            // No capture from a wheel yet.
            if (voltage > 175.35) {
              battery = 100.0;
            } else if (voltage > 142.8) {
              battery = (voltage - 141.23) / 0.34125;
            } else if (voltage > 138.86) {
              battery = (voltage - 138.86) / 0.853125;
            } else {
              battery = 0.0;
            }
          } else {
            battery = 1.0;
          }
        }
        //-----------------------------------------------------------
        //Kingsong --------------------------------------------------

        if (wheelBrand == 2 && ksWheelSoc != null) {
          battery = ksWheelSoc.toFloat();
        } else if (wheelBrand == 2) {
          if (KSwheels84v.indexOf(model) != -1) {
            if (voltage > 83.5) {
              battery = 100.0;
            } else if (voltage > 68.0) {
              battery = (voltage - 66.5) / 0.17;
            } else if (voltage > 64.0) {
              battery = (voltage - 64.0) / 0.45;
            } else {
              battery = 0.0;
            }
          } else if (KSwheels100v.indexOf(model) != -1) {
            if (voltage > 100.2) {
              battery = 100.0;
            } else if (voltage > 81.6) {
              battery = (voltage - 79.8) / 0.204;
            } else if (voltage > 76.8) {
              battery = (voltage - 76.8) / 0.54;
            } else {
              battery = 0.0;
            }
          } else if (KSwheels126v.indexOf(model) != -1) {
            if (voltage > 125.25) {
              battery = 100.0;
            } else if (voltage > 102.0) {
              battery = (voltage - 99.75) / 0.255;
            } else if (voltage > 96.0) {
              battery = (voltage - 96.0) / 0.675;
            } else {
              battery = 0.0;
            }
          } else {
            // unknown model
            battery = 0.0;
          }
        }
        // InMotion: the wheel's own battery % is past the 20 bytes Garmin
        // receives, so it comes from the voltage.
        if (wheelBrand == 4 || wheelBrand == 5) {
          battery = inmotionBattery(voltage, inmotionCells());
        }
      }
    } else {
      battery = 0.0;
    }
    // ----------------------------------------------------------
    return battery;
  }

  // InMotion V2 pack size, from the model (advertised name before its "-").
  // From the Amazfit build's INMOTION_CELLS. 0 = unknown (V12S, X1, V6...).
  function inmotionCells() {
    if (model.equals("V9") || model.equals("V11") || model.equals("V11Y")) {
      return 20; // 84 V
    }
    if (model.equals("V12")) {
      return 24; // 100.8 V (V12 HS/HT/PRO)
    }
    if (model.equals("V13")) {
      return 30; // 126 V
    }
    if (model.equals("V14") || model.equals("Adventure")) {
      return 32; // 134.4 V
    }
    if (model.equals("P6")) {
      return 56; // 235.2 V
    }
    return 0;
  }

  // The KingSong / watch-app InMotion curve, per cell: its 20, 24 and 30 cell
  // versions are this one scaled (full above 4.175 V, knee at 3.4 V).
  function inmotionBattery(volt, cells) {
    if (cells == 0) {
      return 0.0;
    }
    if (volt > 4.175 * cells) {
      return 100.0;
    } else if (volt > 3.4 * cells) {
      return (volt - 3.325 * cells) / (0.0085 * cells);
    } else if (volt > 3.2 * cells) {
      return (volt - 3.2 * cells) / (0.0225 * cells);
    }
    return 0.0;
  }

  function getPWM() {
    if (dataSource != 0) {
      return hPWM; // reported by the phone app
    }
    if (eucData.voltage != null) {
      //Quick&dirty fix for now, need to rewrite this:
      // InMotion V11/V12 send PWM in the bytes Garmin receives; the V9/V11Y/
      // V12S/V13/V14/P6 layout puts it past them, so it is computed there.
      if (
        wheelBrand == 1 ||
        wheelBrand == 2 ||
        gothPWN == true ||
        (wheelBrand == 4 && !model.equals("V12S"))
      ) {
        return hPWM;
      } else {
        if (eucData.voltage != 0) {
          var CalculatedPWM =
            eucData.speed.toFloat() /
            ((rotationSpeed / rotationVoltage) *
              eucData.voltage.toFloat() *
              eucData.voltage_scaling *
              powerFactor);
          return CalculatedPWM * 100;
        } else {
          return 0.0;
        }
      }
    } else {
      return 0.0;
    }
  }
  function getCurrent() {
    if (dataSource != 0) {
      return current; // reported by the phone app
    }
    var currentCurrent = 0;
    if (wheelBrand == 0 || wheelBrand == 1) {
      if (currentCorrection == 0) {
        currentCurrent = (getPWM() / 100) * eucData.Phcurrent;
      }
      if (currentCorrection == 1) {
        currentCurrent = (getPWM() / 100) * -eucData.Phcurrent;
      }
      if (currentCorrection == 2) {
        currentCurrent = (getPWM() / 100) * eucData.Phcurrent.abs();
      }
    } else {
      currentCurrent = current;
    }

    return currentCurrent;
  }
  // The wheel-calibration factor only applies to BLE data; a phone app already
  // reports corrected values.
  function corrFactor() {
    return dataSource == 0 ? speedCorrectionFactor.toFloat() : 1.0;
  }
  function getCorrectedSpeed() {
    if (convertToMiles == true) {
      return convertKmToMiles(speed * corrFactor());
    } else {
      return speed * corrFactor();
    }
  }
  function getCorrectedTripDistance() {
    if (convertToMiles == true) {
      return convertKmToMiles(tripDistance * corrFactor());
    } else {
      return tripDistance * corrFactor();
    }
  }
  function getCorrectedTotalDistance() {
    if (convertToMiles == true) {
      return convertKmToMiles(totalDistance * corrFactor());
    } else {
      return totalDistance * corrFactor();
    }
  }
  function getTemperature() {
    if (convertToFahrenheit == true) {
      return convertToF(temperature);
    } else {
      return temperature;
    }
  }

  function getVoltage() {
    if (dataSource != 0) {
      return voltage;
    }
    if (voltage != null) {
      if (wheelBrand == 0) {
        // gotway
        return voltage * voltage_scaling;
      } else {
        return voltage;
      }
    } else {
      return voltage;
    }
  }
}
