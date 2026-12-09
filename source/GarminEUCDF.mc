import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.WatchUi;
import Toybox.Graphics;
using Toybox.Math;
import Toybox.System;
using Toybox.Application.Storage;
using Toybox.Application.Properties;
class GarminEUCDF extends WatchUi.DataField {
  var bleDelegate = null;
  // Set once settings are loaded and the data source is up. Not tied to
  // bleDelegate: with a phone-app data source there is no delegate unless the
  // Engo glasses are enabled.
  var dfInitDone = false;

  // Phone app message callback (WheelLife / DarknessBot data sources).
  function onPhoneMessage(msg) as Void {
    PhoneSource.onMessage(msg.data);
  }
  var fill_logo;
  var empty_logo;
  var delay = 3;

  // Crash recovery: a resumed activity restores the stats saved by the previous run
  var resumeChecked = false;
  var sessionResumed = false;
  var restoreDone = false;

  var fieldNames;
  var fieldValues;
  const SPEED_FIELD_ID = 0;
  const PWM_FIELD_ID = 1;
  const VOLTAGE_FIELD_ID = 2;
  const TEMP_FIELD_ID = 5;
  const TRIPDISTANCE_FIELD_ID = 6;
  const AVGMVSPEED_FIELD_ID = 7;
  const AVGSPEED_FIELD_ID = 8;
  const MAXSPEED_FIELD_ID = 9;
  const MAXPWM_FIELD_ID = 10;
  const MAXTEMP_FIELD_ID = 16;
  const MINBATTERY_FIELD_ID = 19;
  const AVGUSEDBATTERY_FIELD_ID = 21;
  const EORBATTERY_FIELD_ID = 22;

  const VEH_RELATIVE_SPD_ID = 23;
  const VEH_TOTAL_CNT_ID = 24;

  // renderNorthOnUI/renderWindOnUI compass-arrow geometry
  const RAD_TO_DEG = -57.2958;
  const COMPASS_REFERENCE_SCREEN_DIAM = 454.0; // arrow size was tuned against this screen size

  var mSpeedField = null;
  var mPWMField = null;
  var mVoltageField = null;

  var mTempField = null;
  var mTripDistField = null;
  var mAvgMvSpeedField = null;
  var mMaxSpeedField = null;
  var mMaxPWMField = null;

  var mMaxTempField = null;

  var mAvgSpeedField = null;

  var mMinBatteryField = null;

  var mAvgUsedBatteryField = null;
  var mEORBatteryField = null;
  var mVehRelativeSpdField = null;
  var mVehTotalCntField = null;
  var _alertDisplayed = false;
  var nb_Font;

  var engoBattReq = 60;
  var turnId = null;
  var prevTurnId = "";
  var nextPointName = null;
  var nextPointDistance = null;
  var distanceToDestination = null;
  private var cDrawables = {};
  var web;
  var webTimeReq;

  function initialize() {
    DataField.initialize();
    // getSettingsUrl();

    eucData.loadedProfile = Properties.getValue("defaultProfile");
    // EasyConfig ---------------------------------------
    System.println("init");
    //  easyConfInit();
    eucData.JSONFetch = "none";
    //load custom number font
  }
  (:easyconfig)
  function getSettingsUrl() {
    eucData.settingsUrl = Properties.getValue("settingsUrl");
  }
  (:legacy)
  function getSettingsUrl() {
    eucData.settingsUrl = "";
  }
  (:easyconfig)
  function easyConfInit() {
    var uidsize = 10;
    if (eucData.settingsUrl.length() > uidsize) {
      eucData.JSONFetch = "started";
      web = new WebSettings();
      var url = eucData.settingsUrl.substring(
        0,
        eucData.settingsUrl.length() - uidsize
      );
      var uid = eucData.settingsUrl.substring(-uidsize, null);
      web.setParams(uid, url);
    } else {
      eucData.JSONFetch = "none";
    }
    if (eucData.settingsUrl.length() == 0) {
      // delete local JSON if no URL is set
      Storage.deleteValue("JSONSettings");
    }
  }

  (:legacy)
  function easyConfInit() {
    eucData.JSONFetch = "none";
    System.println("legacy");
  }

  public function restoreValues(
    _maxTemp,
    _minTemp,
    // _maxVoltage,
    _minVoltage,
    _maxBatteryPerc,
    _minBatteryPerc,
    _sessionDistance,
    _avgSpeed,
    _maxPWM,
    _movingmsec
    // _startingMoment
  ) {
    maxTemp = _maxTemp;
    minTemp = _minTemp;
    //  maxVoltage = _maxVoltage;
    minVoltage = _minVoltage;
    maxBatteryPerc = _maxBatteryPerc;
    minBatteryPerc = _minBatteryPerc;
    sessionDistance = _sessionDistance;
    avgSpeed = _avgSpeed;
    maxPWM = _maxPWM;
    movingmsec = _movingmsec;
    // startingMoment = _startingMoment;
  }
  function fieldsInitialize() {
    fieldNames = new [eucData.fieldNB];
    fieldValues = new [eucData.fieldNB];
    for (var i = 0; i < eucData.fieldNB; i++) {
      fieldNames[i] = "NC";
      fieldValues[i] = "--";
    }
    mSpeedField = createField(
      "speed",
      SPEED_FIELD_ID,
      FitContributor.DATA_TYPE_FLOAT,
      { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "km/h" }
    );

    mPWMField = createField(
      "PWM",
      PWM_FIELD_ID,
      FitContributor.DATA_TYPE_UINT8,
      { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "%" }
    );
    mVoltageField = createField(
      "Voltage",
      VOLTAGE_FIELD_ID,
      FitContributor.DATA_TYPE_FLOAT,
      { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "V" }
    );
    mTempField = createField(
      "Temperature",
      TEMP_FIELD_ID,
      FitContributor.DATA_TYPE_FLOAT,
      { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "°C" }
    );
    mMaxTempField = createField(
      "Max_Temp",
      MAXTEMP_FIELD_ID,
      FitContributor.DATA_TYPE_FLOAT,
      { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "°C" }
    );
    mTripDistField = createField(
      "TripDistance",
      TRIPDISTANCE_FIELD_ID,
      FitContributor.DATA_TYPE_FLOAT,
      { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "km" }
    );
    mAvgMvSpeedField = createField(
      "AvgMvSpeed",
      AVGMVSPEED_FIELD_ID,
      FitContributor.DATA_TYPE_FLOAT,
      { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "km/h" }
    );
    mMaxSpeedField = createField(
      "Max_speed",
      MAXSPEED_FIELD_ID,
      FitContributor.DATA_TYPE_FLOAT,
      { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "km/h" }
    );

    mMaxPWMField = createField(
      "Max_PWM",
      MAXPWM_FIELD_ID,
      FitContributor.DATA_TYPE_UINT8,
      { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "%" }
    );

    mAvgSpeedField = createField(
      "Avg_Speed",
      AVGSPEED_FIELD_ID,
      FitContributor.DATA_TYPE_FLOAT,
      { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "km/h" }
    );
    mMinBatteryField = createField(
      "Min_Battery",
      MINBATTERY_FIELD_ID,
      FitContributor.DATA_TYPE_UINT8,
      { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "%" }
    );
    mEORBatteryField = createField(
      "EORBattery",
      EORBATTERY_FIELD_ID,
      FitContributor.DATA_TYPE_UINT8,
      { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "%" }
    );
    mAvgUsedBatteryField = createField(
      "AvgUsedBattery",
      AVGUSEDBATTERY_FIELD_ID,
      FitContributor.DATA_TYPE_FLOAT,
      { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "%/km" }
    );

    if (eucData.useRadar == true) {
      if (eucData.radar != null) {
        try {
          //RadarConnState = eucData.radar.getDeviceState().state;
          //   if (RadarConnState > 2) {
          mVehRelativeSpdField = createField(
            "VehRelativeSpd",
            VEH_RELATIVE_SPD_ID,
            FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "" }
          );
          mVehTotalCntField = createField(
            "VehTotalCnt",
            VEH_TOTAL_CNT_ID,
            FitContributor.DATA_TYPE_UINT16,
            { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "" }
          );
          //    }
        } catch (e instanceof Lang.Exception) {
          // System.println(e.getErrorMessage());
        }
      }
    }

    // set fields to 0

    // V0.0.38
    mSpeedField.setData(0.0);
    mPWMField.setData(0.0);
    //mVoltageField.setData(0.0);
    mTempField.setData(0.0);
    mTripDistField.setData(0.0);
    mMaxSpeedField.setData(0.0);
    mMaxPWMField.setData(0.0);
    mMaxTempField.setData(0.0);
    mAvgSpeedField.setData(0.0);
    // mMinVoltageField.setData(0.0);
    // mMaxVoltageField.setData(0.0);
    //  mMaxBatteryField.setData(0.0);
    mMinBatteryField.setData(0.0);
    //    mMinTempField.setData(0.0);
  }

  var maxSpeed = 0.0;
  var maxPWM = 0.0;
  var maxCurrent = 0.0;
  var maxPower = 0.0;
  var maxTemp = -255.0;
  var minTemp = 255.0;
  var currentCurrent = 0.0;
  var currentVoltage = 0.0;
  var currentBatteryPerc = 0.0;
  var sumCurrent = 0.0;
  var callNb = 0.0;
  var currentPower = 0.0;
  var sumPower = 0.0;
  var sessionDistance = 0.0;
  var startingEUCTripDistance = 0;
  //var startingMoment = 0.0;
  var minVoltage = 255.0;
  var maxVoltage = 0.0;
  var minBatteryPerc = 101.0;
  var maxBatteryPerc = 0.0;
  var avgSpeed = 0.0;
  var avgCurrent = 0.0;
  var avgPower = 0.0;
  var movingmsec = 0.0;
  var averageMovingSpeed = 0.0;
  var lastComputeTime = 0;
  var EUCBatteryPercStart = null;
  var batteryUsg = 0;
  var currentbatteryUsg = 0;
  var batteryUsgValues = new [0];
  function updateFitData(garminInfo) {
    callNb++;
    currentVoltage = eucData.getVoltage();
    currentBatteryPerc = eucData.getBatteryPercentage();
    eucData.PWM = eucData.getPWM();
    eucData.correctedSpeed = eucData.getCorrectedSpeed();
    currentCurrent = eucData.getCurrent();
    currentPower = currentCurrent * currentVoltage;
    eucData.CorrectedTotalDistance = eucData.getCorrectedTotalDistance();
    eucData.CorrectedTripDistance = eucData.getCorrectedTripDistance();
    eucData.correctedTemperature = eucData.getTemperature();
    mSpeedField.setData(eucData.correctedSpeed); // id 0
    if (eucData.hasPWM) {
      mPWMField.setData(eucData.PWM); //id 1
    }
    if (eucData.hasVoltage) {
      mVoltageField.setData(currentVoltage); // id 2
    }
    //    mCurrentField.setData(currentCurrent); // id 3
    //    mPowerField.setData(currentPower); // id 4
    if (eucData.hasTemp) {
      mTempField.setData(eucData.correctedTemperature); // id 5
    }
    if (currentBatteryPerc > 0 && eucData.paired == true) {
      mEORBatteryField.setData(currentBatteryPerc);
    }
    if (eucData.correctedSpeed > maxSpeed) {
      maxSpeed = eucData.correctedSpeed;
      mMaxSpeedField.setData(maxSpeed); // id 7
    }

    if (eucData.hasPWM && eucData.PWM > maxPWM) {
      maxPWM = eucData.PWM;
      mMaxPWMField.setData(maxPWM); // id 8
    }
    if (currentCurrent > maxCurrent) {
      maxCurrent = currentCurrent;
      // mMaxCurrentField.setData(maxCurrent); // id 9
    }
    if (currentPower > maxPower) {
      maxPower = currentPower;
      //   mMaxPowerField.setData(maxPower); // id 10
    }

    if (eucData.hasTemp && eucData.correctedTemperature > maxTemp) {
      maxTemp = eucData.correctedTemperature;
      mMaxTempField.setData(maxTemp); // id 11
    }
    if (
      eucData.hasTemp &&
      eucData.correctedTemperature < minTemp &&
      eucData.correctedTemperature != 0.0
    ) {
      minTemp = eucData.correctedTemperature;
      // mMinTempField.setData(minTemp); // id 11
    }

    if (currentVoltage > maxVoltage && currentVoltage != 0.0) {
      maxVoltage = currentVoltage;
      //     mMaxVoltageField.setData(maxVoltage);
    }
    if (currentVoltage < minVoltage && currentVoltage != 0.0) {
      minVoltage = currentVoltage;
      //   mMinVoltageField.setData(minVoltage);
    }

    if (currentBatteryPerc > maxBatteryPerc) {
      maxBatteryPerc = currentBatteryPerc;
      // mMaxBatteryField.setData(maxBatteryPerc);
    }
    if (currentBatteryPerc < minBatteryPerc && currentBatteryPerc != 0.0) {
      minBatteryPerc = currentBatteryPerc;
      mMinBatteryField.setData(minBatteryPerc);
    }

    var elapsedTime = garminInfo.timerTime / 1000.0; // convert to seconds
    
    // Initialize starting distance when EUC data becomes available
    if (startingEUCTripDistance == 0 && eucData.CorrectedTotalDistance > 0) {
      startingEUCTripDistance = eucData.CorrectedTotalDistance;
    }
    
    // Calculate session distance and average speed
    if (elapsedTime != 0 && startingEUCTripDistance > 0) {
      sessionDistance = eucData.CorrectedTotalDistance - startingEUCTripDistance;
      // Ensure sessionDistance is never negative due to initialization timing
      if (sessionDistance < 0) {
        sessionDistance = 0.0;
      }
      avgSpeed = sessionDistance / (elapsedTime / 3600.0);
    } else {
      sessionDistance = 0.0;
      avgSpeed = 0.0;
    }
    mTripDistField.setData(sessionDistance); // id 6

    mAvgSpeedField.setData(avgSpeed); // id 12

    // Only accumulate averages when EUC is connected and providing valid data
    if (eucData.paired && currentCurrent > 0) {
      sumCurrent = sumCurrent + currentCurrent;
      sumPower = sumPower + currentPower;
      avgCurrent = sumCurrent / callNb;
      avgPower = sumPower / callNb;
    }

    // Calculate moving time using actual intervals
    var currentTime = System.getTimer();
    if (lastComputeTime > 0 && eucData.correctedSpeed > 2.5) {
      // Handle timer rollover
      var actualInterval = (currentTime >= lastComputeTime)
        ? currentTime - lastComputeTime
        : 1000; // fallback to ~1sec if timer rolled over
      movingmsec = movingmsec + actualInterval;
      averageMovingSpeed = sessionDistance / (movingmsec / 3600000.0);
    }
    lastComputeTime = currentTime;

    mAvgMvSpeedField.setData(averageMovingSpeed);
    //mAvgPowerField.setData(sumPower / callNb); // id 14

    // Update battery usage calculations
    if (currentBatteryPerc > 0) {
      // Initialize or update starting battery percentage
      if (EUCBatteryPercStart == null || EUCBatteryPercStart < currentBatteryPerc) {
        EUCBatteryPercStart = currentBatteryPerc;
      }
      
      if (sessionDistance > 0) {
        currentbatteryUsg = (EUCBatteryPercStart - currentBatteryPerc) / sessionDistance;
        batteryUsgValues.add(currentbatteryUsg);
        
        if (batteryUsgValues.size() > 10) {
          batteryUsgValues = batteryUsgValues.slice(1, batteryUsgValues.size());
          
          // Calculate average battery usage from recent values
          var tempBatteryUsg = 0.0;
          var valueCnt = 0;
          for (var i = 0; i < batteryUsgValues.size(); i++) {
            if (batteryUsgValues[i] != null) {
              tempBatteryUsg += batteryUsgValues[i];
              valueCnt++;
            }
          }
          
          if (valueCnt > 0) {
            batteryUsg = tempBatteryUsg / valueCnt;
            mAvgUsedBatteryField.setData(batteryUsg);
          }
        }
      }
    }

    if (
      eucData.useRadar == true &&
      mVehRelativeSpdField != null &&
      mVehTotalCntField != null
    ) {
      mVehRelativeSpdField.setData(eucData.variaTargetSpeed);
      mVehTotalCntField.setData(eucData.totalVehCount);
    }

    // Perform periodic save if needed
    performPeriodicSave();
  }
  function hasMinMaxAvgDataChanged() {
    return (maxSpeed != prevMaxSpeed ||
            maxPWM != prevMaxPWM ||
            maxCurrent != prevMaxCurrent ||
            maxPower != prevMaxPower ||
            maxTemp != prevMaxTemp ||
            minTemp != prevMinTemp ||
            minVoltage != prevMinVoltage ||
            maxVoltage != prevMaxVoltage ||
            minBatteryPerc != prevMinBatteryPerc ||
            maxBatteryPerc != prevMaxBatteryPerc);
  }

  function updatePreviousMinMaxAvgValues() {
    prevMaxSpeed = maxSpeed;
    prevMaxPWM = maxPWM;
    prevMaxCurrent = maxCurrent;
    prevMaxPower = maxPower;
    prevMaxTemp = maxTemp;
    prevMinTemp = minTemp;
    prevMinVoltage = minVoltage;
    prevMaxVoltage = maxVoltage;
    prevMinBatteryPerc = minBatteryPerc;
    prevMaxBatteryPerc = maxBatteryPerc;
  }

  function saveProgressData() {
    // Always save fast-changing computation values
    Storage.setValue("callNb", callNb);
    Storage.setValue("sumCurrent", sumCurrent);
    Storage.setValue("sumPower", sumPower);
    Storage.setValue("movingmsec", movingmsec);
    Storage.setValue("sessionDistance", sessionDistance);
    Storage.setValue("avgSpeed", avgSpeed);
    Storage.setValue("avgCurrent", avgCurrent);
    Storage.setValue("avgPower", avgPower);

    // Save constants that rarely change
    Storage.setValue("startingEUCTripDistance", startingEUCTripDistance);
    Storage.setValue("EUCBatteryPercStart", EUCBatteryPercStart);

    // Identify the session these stats belong to, so a later run only restores its own data
    Storage.setValue(
      "statsWheelName",
      Properties.getValue("wheelName_p" + eucData.loadedProfile)
    );
    Storage.setValue("statsTimerTime", eucData.activityTimerTime);

    // Save min/max values only if they changed
    if (hasMinMaxAvgDataChanged()) {
      Storage.setValue("maxSpeed", maxSpeed);
      Storage.setValue("maxPWM", maxPWM);
      Storage.setValue("maxCurrent", maxCurrent);
      Storage.setValue("maxPower", maxPower);
      Storage.setValue("maxTemp", maxTemp);
      Storage.setValue("minTemp", minTemp);
      Storage.setValue("minVoltage", minVoltage);
      Storage.setValue("maxVoltage", maxVoltage);
      Storage.setValue("minBatteryPerc", minBatteryPerc);
      Storage.setValue("maxBatteryPerc", maxBatteryPerc);

      updatePreviousMinMaxAvgValues();

      if (eucData.debug) {
        System.println("Min/max values saved");
      }
    }

    if (eucData.useRadar == true) {
      Storage.setValue("totalVehCount", eucData.totalVehCount);
    }
  }

  // Stats may only be restored if they were saved by this profile's wheel, during the
  // activity that is being resumed. A resumed activity picks its timer up where it was
  // left, so its timer time can never be behind the one the stats were saved with.
  function storedStatsMatchSession(garminInfo) {
    var storedTimerTime = Storage.getValue("statsTimerTime") as Number;
    if (storedTimerTime == null || garminInfo.timerTime == null) {
      return false;
    }

    var wheelName =
      Properties.getValue("wheelName_p" + eucData.loadedProfile) as String;
    if (!wheelName.equals(Storage.getValue("statsWheelName"))) {
      return false;
    }

    return garminInfo.timerTime >= storedTimerTime;
  }

  function clearStoredValues() {
    Storage.deleteValue("callNb");
    Storage.deleteValue("sumCurrent");
    Storage.deleteValue("sumPower");
    Storage.deleteValue("movingmsec");
    Storage.deleteValue("sessionDistance");
    Storage.deleteValue("avgSpeed");
    Storage.deleteValue("avgCurrent");
    Storage.deleteValue("avgPower");
    Storage.deleteValue("startingEUCTripDistance");
    Storage.deleteValue("EUCBatteryPercStart");
    Storage.deleteValue("maxSpeed");
    Storage.deleteValue("maxPWM");
    Storage.deleteValue("maxCurrent");
    Storage.deleteValue("maxPower");
    Storage.deleteValue("maxTemp");
    Storage.deleteValue("minTemp");
    Storage.deleteValue("minVoltage");
    Storage.deleteValue("maxVoltage");
    Storage.deleteValue("minBatteryPerc");
    Storage.deleteValue("maxBatteryPerc");
    Storage.deleteValue("totalVehCount");
    Storage.deleteValue("statsWheelName");
    Storage.deleteValue("statsTimerTime");
  }

  function performPeriodicSave() {
    var currentTime = System.getTimer();

    // Save every 30 seconds (handle timer rollover)
    if (currentTime - lastSaveTime >= saveInterval || currentTime < lastSaveTime) {
      saveProgressData();
      lastSaveTime = currentTime;

      if (eucData.debug) {
        System.println("Periodic save performed");
      }
    }
  }
  function getFieldValues() {
    for (var field_id = 0; field_id < eucData.fieldNB; field_id++) {
      var fieldType = eucData.fieldIDs[field_id];
      
      switch (fieldType) {
        case 0:
          fieldNames[field_id] = "SPEED";
          fieldValues[field_id] = speedText(eucData.correctedSpeed);
          break;
        case 1:
          fieldNames[field_id] = "VOLTAGE";
          fieldValues[field_id] = valueRound(currentVoltage, "%.1f");
          break;
        case 2:
          fieldNames[field_id] = "TRP DIST";
          fieldValues[field_id] = valueRound(sessionDistance, "%.1f");
          break;
        case 3:
          fieldNames[field_id] = "CURR";
          fieldValues[field_id] = valueRound(currentCurrent, "%.1f");
          break;
        case 4:
          fieldNames[field_id] = "TEMP";
          fieldValues[field_id] = valueRound(eucData.correctedTemperature, "%.1f");
          break;
        case 5:
          fieldNames[field_id] = "TT DIST";
          fieldValues[field_id] = valueRound(eucData.CorrectedTotalDistance, "%.1f");
          break;
        case 6:
          fieldNames[field_id] = "PWM";
          fieldValues[field_id] = valueRound(eucData.PWM, "%.1f");
          break;
        case 7:
          fieldNames[field_id] = "BATT %";
          fieldValues[field_id] = valueRound(currentBatteryPerc, "%.1f");
          break;
        case 8:
          fieldNames[field_id] = "BATT USG";
          fieldValues[field_id] = valueRound(batteryUsg, "%.1f");
          break;
        case 9:
          fieldNames[field_id] = "MIN TEMP";
          fieldValues[field_id] = valueRound(minTemp, "%.1f");
          break;
        case 10:
          fieldNames[field_id] = "MAX TEMP";
          fieldValues[field_id] = valueRound(maxTemp, "%.1f");
          break;
        case 11:
          fieldNames[field_id] = "MAX SPD";
          fieldValues[field_id] = speedText(maxSpeed);
          break;
        case 12:
          fieldNames[field_id] = "AVG SPD";
          fieldValues[field_id] = speedText(avgSpeed);
          break;
        case 13:
          fieldNames[field_id] = "AVG MV SPD";
          fieldValues[field_id] = speedText(averageMovingSpeed);
          break;
        case 14:
          fieldNames[field_id] = "MIN VOLT";
          fieldValues[field_id] = valueRound(minVoltage, "%.1f");
          break;
        case 15:
          fieldNames[field_id] = "MAX VOLT";
          fieldValues[field_id] = valueRound(maxVoltage, "%.1f");
          break;
        case 16:
          fieldNames[field_id] = "MAX CURR";
          fieldValues[field_id] = valueRound(maxCurrent, "%.1f");
          break;
        case 17:
          fieldNames[field_id] = "AVG CURR";
          fieldValues[field_id] = valueRound(avgCurrent, "%.1f");
          break;
        case 18:
          fieldNames[field_id] = "MIN BATT %";
          fieldValues[field_id] = valueRound(minBatteryPerc, "%.1f");
          break;
        case 19:
          fieldNames[field_id] = "MAX BATT %";
          fieldValues[field_id] = valueRound(maxBatteryPerc, "%.1f");
          break;
        case 20:
          fieldNames[field_id] = "AVG PWR";
          fieldValues[field_id] = valueRound(avgPower, "%.1f");
          break;
        case 21:
          fieldNames[field_id] = "MAX PWR";
          fieldValues[field_id] = valueRound(maxPower, "%.1f");
          break;
        case 22:
          fieldNames[field_id] = "VEH SPD";
          var targetSpeed = eucData.variaTargetSpeed;
          if (targetSpeed != null) {
            targetSpeed = eucData.convertToMiles ? convertKmToMiles(targetSpeed * 3.6) : targetSpeed * 3.6;
          }
          fieldValues[field_id] = speedText(targetSpeed);
          break;
        case 23:
          fieldNames[field_id] = "VEH DST";
          fieldValues[field_id] = valueRound(eucData.variaTargetDist, "%.1f");
          break;
        case 24:
          fieldNames[field_id] = "VEH NB";
          fieldValues[field_id] = valueRound(eucData.variaTargetNb, "%1d");
          break;
        case 25:
          fieldNames[field_id] = "RD V";
          fieldValues[field_id] = valueRound(getVariaVoltage(), "%.1f");
          break;
        case 26:
          fieldNames[field_id] = "TIME";
          var CurrentTime = System.getClockTime();
          fieldValues[field_id] = CurrentTime.hour.format("%d") + ":" + CurrentTime.min.format("%02d");
          break;
        case 27:
          fieldNames[field_id] = "GPS SPD";
          var PosInfo = Position.getInfo();
          var GPS_speed = null;
          if (PosInfo.accuracy > 1 && PosInfo.speed != null) {
            GPS_speed = eucData.convertToMiles ? convertKmToMiles(PosInfo.speed * 3.6) : PosInfo.speed * 3.6;
          }
          fieldValues[field_id] = speedText(GPS_speed);
          break;
        default:
          fieldNames[field_id] = "NC";
          fieldValues[field_id] = "--";
          break;
      }
      if (PhoneSource.fieldUnavailable(fieldType)) {
        fieldValues[field_id] = "--";
      }
    }
  }
  // Calculate the data to display in the field here
  var activityElapsedTime = "";
  var activityElapsedDist = "";
  var activityTimerState = "";
  var reset = "no";

  // Periodic save mechanism
  var lastSaveTime = 0;
  var saveInterval = 30000; // Save every 30 seconds (in milliseconds)

  // Previous values for change detection (only slow-changing min/max/avg values)
  var prevMaxSpeed = 0.0;
  var prevMaxPWM = 0.0;
  var prevMaxCurrent = 0.0;
  var prevMaxPower = 0.0;
  var prevMaxTemp = -255.0;
  var prevMinTemp = 255.0;
  var prevMinVoltage = 255.0;
  var prevMaxVoltage = 0.0;
  var prevMinBatteryPerc = 101.0;
  var prevMaxBatteryPerc = 0.0;
  // Calculate the data to display in the field here
  //var fakeVariaObj;
  function compute(info) {
    if (bleDelegate != null) {
      bleDelegate.checkScanStart();
      // InMotion: compute() is the only clock a data field has.
      bleDelegate.inmotionWatchdog();
    }
    // A fresh activity has its timer off and at 0 on the first compute, while an activity
    // resumed after a crash already carries the elapsed time it was saved with.
    if (!resumeChecked && info != null) {
      resumeChecked = true;
      sessionResumed =
        (info.timerTime != null && info.timerTime > 0) ||
        (info.elapsedTime != null && info.elapsedTime > 0) ||
        (info.timerState != null && info.timerState != 0);
      if (!sessionResumed) {
        // New ride: previous stats can never be restored anymore, don't leave them around
        clearStoredValues();
      }
      if (eucData.debug) {
        System.println("session resumed: " + sessionResumed);
      }
    }

    // DF init ---------------------------------------------------------------------
    // If settings are not loaded, load settings:

    if (eucData.JSONFetch.equals("none") && eucData.ready != true) {
      eucData.ready = setSettings(eucData.loadedProfile);
    } else {
      if (
        web != null &&
        !eucData.JSONFetch.equals("fetched") &&
        eucData.ready != true
      ) {
        EUCAlarms.textAlert = "Fetching EasyConfig cfg";
        if (webTimeReq == null) {
          if (eucData.debug) {
            System.println("webReq");
          }
          web.fetch();
          webTimeReq = System.getTimer();
        } else {
          if (eucData.debug) {
            System.println(System.getTimer() - webTimeReq);
          }
          if (
            System.getTimer() - webTimeReq > 1000 ||
            System.getTimer() - webTimeReq < 0 // in the unlikely event timer is rolled over during fetch
          ) {
            if (eucData.debug) {
              System.println("webReq");
            }
            web.fetch();
            webTimeReq = System.getTimer();
          }
        }
      }
    }
    if (eucData.JSONFetch.equals("fetched")) {
      // System.println("settings fetched");
      var JSONSettings =
        (Storage.getValue("JSONSettings") as Dictionary).get("settings") as
        Dictionary;
      if (JSONSettings != null) {
        // should check how profile is applied : no need for profile, just parse the setting first
        eucData.ready = setJSONSettings(JSONSettings);
        // eucData.JSONFetch = "done";
        EUCAlarms.textAlert = "none";
      }
    }

    if (!dfInitDone && eucData.ready == true) {
      dfInitDone = true;
      if (eucData.fontID == 0) {
        nb_Font = WatchUi.loadResource(Rez.Fonts.Roboto);
      } else {
        nb_Font = WatchUi.loadResource(Rez.Fonts.Rajdhani);
      }
      // Initialize BLEDelegate once settings are loaded:
      System.println("initializing BLEDelegate");
      if (eucData.dataSource < 0 || eucData.dataSource > 3) {
        eucData.dataSource = 0;
      }
      if (eucData.dataSource != 0) {
        // Phone app as data source: no wheel scan/pairing, BLE is only used
        // for the Engo glasses (if enabled).
        PhoneSource.register(method(:onPhoneMessage));
      }
      if (
        (eucData.dataSource == 0 || eucData.useEngo == true) &&
        Toybox has :BluetoothLowEnergy
      ) {
        bleDelegate = new eucBLEDelegate(frameDecoder.init());
        BluetoothLowEnergy.setDelegate(bleDelegate);
        if (eucData.dataSource == 0) {
          eucPM.registerProfiles();
        }
        if (eucData.useEngo == true) {
          System.print("engoInit");
          engoPM.init();
          engoPM.registerProfiles();
        }
      }
      // end of bleDelegate
      // The Varia radar is ANT+, not tied to the wheel: create it even when
      // no BLE delegate exists (phone data source without Engo).
      if (eucData.useRadar == true && eucData.radar == null) {
        eucData.radar = new AntPlus.BikeRadar(null);
      }
      // initialize alarms
      EUCAlarms.alarmsInit();
      // initialize DF recorded fields
      fieldsInitialize();
      // draw logo
      if (eucData.logoFill.length() > 10) {
        fill_logo = stringToArrays(eucData.logoFill);
      }
      if (eucData.logoEmpty.length() > 10) {
        empty_logo = stringToArrays(eucData.logoEmpty);
      }

      // System.println(fill_logo);
      eucData.logoFill = ""; // cleaning doesn't free memory, probably useless
      eucData.logoEmpty = "";
    }
    //End of DF Init ----------------------------------------------------------------

    if (dfInitDone) {
      var computeStartTime = System.getTimer();
      if (eucData.dataSource != 0) {
        // "paired" = a valid phone message arrived recently
        eucData.paired = PhoneSource.isFresh();
        if (eucData.dataSource == 1 || eucData.dataSource == 3) {
          PhoneSource.poll();
        }
      }
      if (info.elapsedTime != null) {
        activityElapsedTime = info.elapsedTime;
      }
      if (info.elapsedDistance != null) {
        activityElapsedDist = info.elapsedDistance;
      }

      if (info.timerState != null) {
        activityTimerState = info.timerState;
      }
      if (info.timerTime != null) {
        eucData.activityTimerTime = info.timerTime;
      }
      eucData.timerState = activityTimerState;

      // Restore the stats of the interrupted session. Done here, before any call to
      // updateFitData(), so a periodic save can never overwrite them beforehand. It must
      // not depend on the wheel being connected: the rider may well restart the activity
      // before the BLE connection is back.
      if (sessionResumed && !restoreDone) {
        restoreDone = true;
        if (storedStatsMatchSession(info)) {
          loadStoredValues();
          lastSaveTime = System.getTimer();
          if (eucData.debug) {
            System.println("stored stats restored");
          }
        } else if (eucData.debug) {
          System.println("no matching stats to restore");
        }
      }

      if (eucData.useEngo == true) {
        engoUpdate();

        if (
          info has :distanceToNextPoint &&
          info has :nameOfNextPoint &&
          info has :distanceToDestination
        ) {
          eucData.engoPageNb = 4;
          if (info.distanceToNextPoint != null) {
            nextPointDistance = info.distanceToNextPoint;
          } else {
            nextPointDistance = null;
          }
          if (
            info.nameOfNextPoint != null &&
            info.nameOfNextPoint.length() > 0
          ) {
            nextPointName = info.nameOfNextPoint.substring(1, null);
            turnId = info.nameOfNextPoint.substring(0, 1);
          } else {
            nextPointName = null;
            turnId = null;
          }
          if (info.distanceToDestination != null) {
            distanceToDestination = info.distanceToDestination;
          }
          if (info has :averageSpeed) {
            if (
              info.distanceToDestination != null &&
              info.averageSpeed != null &&
              info.averageSpeed > 0
            ) {
              var ETEsec = Math.round(
                info.distanceToDestination / info.averageSpeed
              ).toNumber();
              var ETEmn = ETEsec / 60;
              eucData.ETE = [ETEmn / 60, ETEmn % 60, ETEsec % 60];

              var now = new Time.Moment(Time.now().value());
              var ETA = now.add(new Time.Duration(ETEsec));
              var ETATime = Time.Gregorian.info(ETA, Time.FORMAT_SHORT);
              eucData.ETA = [ETATime.hour, ETATime.min, ETATime.sec];
            } else {
              eucData.ETE = null;
              eucData.ETA = null;
            }
          }
        } else {
          eucData.engoPageNb = 3;
        }
      }
      //System.println("nextPointName: " + nextPointName);
      //System.println("nextPointDistance: " + nextPointDistance);
      //System.println("turnId: " + turnId);

      //eucData.paired = true;

      if (eucData.paired == true) {
        if (delay < 0) {
          updateFitData(info);
          if (eucData.dataSource != 0) {
            // Phone data source: no BLE frames, so do here what the BLE
            // delegate does on each wheel frame. Alarms are the phone app's
            // (its own thresholds), not the data field's.
            var al = PhoneSource.currentAlarm();
            EUCAlarms.checkAppAlarm(al[0] as Number, al[1] as String);
            processRadar();
          }
          getFieldValues();
          /*
        EUCAlarms.checkAlarms();
        
        if (fakeVariaObj != null) {
          fakeVariaObj = variaMove(fakeVariaObj);
          Varia.processTarget(fakeVariaObj);
          Varia.processTarget(fakeVariaObj);
          Varia.processTarget(fakeVariaObj);
          Varia.processTarget(fakeVariaObj);
        }*/
        }
        // }
        //System.println(info.averageSpeed);

        delay = delay - 1;
      } else {
        if (
          eucData.dataSource != 0 &&
          (EUCAlarms.PWMAlarm || EUCAlarms.tempAlarm || EUCAlarms.speedAlarm)
        ) {
          // phone data lost: end the app alarm still shown (only then, so
          // other messages such as "Fetching EasyConfig cfg" stay)
          EUCAlarms.checkAppAlarm(EUCAlarms.APP_NONE, "");
        }
        processRadar();
        /*
      delay = delay - 1; //to remove
      if (delay == -10) {
        onTimerStart();
      }
      if (delay == -20) {
        onTimerStop();
      }
      if (delay == -30) {
        onTimerReset();
      }*/
      }
      eucData.DFComputeInterval = System.getTimer() - computeStartTime;
    }
  }
  function processRadar() {
    if (
      eucData.useRadar == true &&
      eucData.radar != null &&
      eucData.timerState == 3
    ) {
      try {
        Varia.processTarget(eucData.radar.getRadarInfo()); // surrounding by try because varia may disconnect (unexpected crashes were observed)
      } catch (e instanceof Lang.Exception) {
        // System.println(e.getErrorMessage());
      }
    }
  }
  function getVariaVoltage() {
    var variaVoltage = null;
    var batteryStats = null;
    if (
      eucData.useRadar == true &&
      eucData.radar != null &&
      eucData.timerState == 3
    ) {
      try {
        batteryStats = eucData.radar.getBatteryStatus(null);
        if (batteryStats != null) {
          variaVoltage = batteryStats.batteryVoltage;
        }
      } catch (e instanceof Lang.Exception) {
        // System.println(e.getErrorMessage());
      }
    }
    return variaVoltage;
  }

  function engoUpdate() {
    //engo related code
    if (
      eucData.useEngo == true &&
      eucData.engoPaired == true &&
      bleDelegate.engoDisplayInit == true
    ) {
      engoBattReq = engoBattReq + 1;
      if (engoBattReq > 60) {
        engoBattReq = 0;
        bleDelegate.getEngoBattery();
      }
      var textArray = new [0];

      var currentTime = System.getClockTime();
      if (eucData.engoBattery != null) {
        textArray.add(getHexText(eucData.engoBattery + " %", 0, 0));
      } else {
        textArray.add(getHexText(" ", 0, 0));
      }

      textArray.add(
        getHexText(
          currentTime.hour.format("%02d") +
            ":" +
            currentTime.min.format("%02d"),
          0,
          0
        )
      );
      if (eucData.engoPage == 1) {
        prevTurnId = null;
        textArray.add(getHexText(valueRound(eucData.PWM, "%1d") + " %", 0, 1));
        textArray.add(
          getHexText(valueRound(eucData.correctedSpeed, "%1d") + " km/h", 0, 1)
        );
        textArray.add(
          getHexText(
            valueRound(eucData.correctedTemperature, "%1d") + " *C",
            0,
            1
          )
        );
        textArray.add(
          getHexText(valueRound(currentBatteryPerc, "%1d") + " %", 0, 1)
        );
      }
      if (eucData.engoPage == 2) {
        //Chrono page 1
        prevTurnId = null;
        // chrono[0]/[1] are dereferenced unconditionally below, so this must
        // never be null even though activityTimerTime theoretically can be
        // (it's currently always initialized to 0, never null, but that's an
        // invariant owned by eucData.mc, not this function).
        var chrono = [0, 0, 0, 0];
        if (eucData.activityTimerTime != null) {
          var sec = eucData.activityTimerTime / 1000;
          var mn = sec / 60;
          chrono = [
            mn / 60,
            mn % 60,
            sec % 60,
            eucData.activityTimerTime % 1000,
          ];
        }
        textArray.add(
          getHexText(
            chrono[0].format("%02d") + ":" + chrono[1].format("%02d") /*+
            ":" +
            chrono[2].format("%02d")*/,
            0,
            1
          )
        );
        textArray.add(
          getHexText(valueRound(sessionDistance, "%1d") + " km", 0, 1)
        );
        textArray.add(
          getHexText(valueRound(averageMovingSpeed, "%1d") + " km/h", 0, 1)
        );
        textArray.add(getHexText(valueRound(maxSpeed, "%1d") + " km/h", 0, 1));
      }
      if (eucData.engoPage == 4) {
        //Chrono page 1
        if (nextPointDistance != null) {
          textArray.add(
            getHexText(valueRound(nextPointDistance, "%1d") + " m", 0, 0)
          );
        } else {
          textArray.add(getHexText("", 0, 0));
        }
        if (nextPointName != null) {
          //   var multiLineName = multiline(nextPointName);
          //  System.println(multiLineName);
          textArray.add(getHexText(nextPointName, 0, 0));
          //  textArray[4] = getHexText(multiLineName[1], 0, 0);
        } else {
          //System.println("NameNull");
          //implement word wrap
          textArray.add(getHexText("", 0, 0)); // si plus de 20 char word wrap et ligne suivante! -> inutile garmin coupe à 20 caractères
          // textArray[4] = getHexText("", 0, 0);
        }
        if (distanceToDestination != null) {
          textArray.add(
            getHexText(
              "Dist. to dest: " +
                valueRound(distanceToDestination / 1000.0, "%1d") +
                " km",
              0,
              0
            )
          );
        } else {
          textArray.add(getHexText("", 0, 0));
        }

        //  textArray = textArray.slice(0, 5);

        if (turnId != null) {
          if (!turnId.equals(prevTurnId)) {
            prevTurnId = turnId;
            //    System.println("prevId " + prevTurnId);
            //    System.println("Id " + turnId);

            var imgId = directionDict.get(turnId);
            if (imgId != null) {
              // System.println("updating nav img");
              var imgCmd = getImgCmd(imgId, 130, 150);
              //  System.println(imgCmd);

              bleDelegate.sendCommands(
                concatCmd([getClearRectCmd(130, 150, 190, 210, 0), imgCmd])
              );
            }
          }
        }
        // send ETA & ETE for now using img & text command :
        if (eucData.ETA != null) {
          bleDelegate.sendCommands(getImgCmd(38, 210, 170));
          bleDelegate.sendCommands(
            getWriteCmd(
              eucData.ETA[0].format("%02d") +
                ":" +
                eucData.ETA[1].format("%02d") +
                " ",
              250,
              170,
              4,
              1,
              15
            )
          );
        }

        if (eucData.ETE != null) {
          bleDelegate.sendCommands(getImgCmd(39, 58, 170));
          bleDelegate.sendCommands(
            getWriteCmd(
              eucData.ETE[0].format("%02d") +
                ":" +
                eucData.ETE[1].format("%02d") +
                " ",

              100,
              170,
              4,
              1,
              15
            )
          );
        }
      }
      if (eucData.engoPage == 3) {
        prevTurnId = null;
        var PosInfo = Position.getInfo();
        var GPS_speed = null;
        if (PosInfo.accuracy > 1 && PosInfo.speed != null) {
          if (eucData.convertToMiles) {
            GPS_speed = convertKmToMiles(PosInfo.speed * 3.6);
          } else {
            GPS_speed = PosInfo.speed * 3.6;
          }
        }
        var targetSpeed = eucData.variaTargetSpeed;
        if (targetSpeed != null) {
          if (eucData.convertToMiles) {
            targetSpeed = convertKmToMiles(targetSpeed * 3.6);
          } else {
            targetSpeed = targetSpeed * 3.6;
          }
        }

        textArray.add(getHexText(valueRound(GPS_speed, "%1d"), 0, 1));
        textArray.add(getHexText(valueRound(currentBatteryPerc, "%1d"), 0, 1));
        textArray.add(
          getHexText(valueRound(eucData.correctedTemperature, "%1d"), 0, 1)
        );
        textArray.add(getHexText(valueRound(sessionDistance, "%1d"), 0, 1));

        textArray.add(getHexText(valueRound(maxSpeed, "%1d"), 0, 1));
        textArray.add(getHexText(valueRound(averageMovingSpeed, "%1d"), 0, 1));
        textArray.add(
          getHexText(valueRound(eucData.variaTargetDist, "%1d"), 0, 1)
        );
        textArray.add(getHexText(valueRound(targetSpeed, "%1d"), 0, 1));
      }

      var data = pagePayload(textArray);

      // System.println(getPageCmd(data, eucData.engoPage));
      bleDelegate.flushCmdStackingIfSup(200);
      bleDelegate.sendCommands(getPageCmd(data, eucData.engoPage));
      //    bleDelegate.sendCommands(cmdTime);
    }
  }

  // Update the field layout and display the field data
  function onUpdate(dc) {
    // DEBUG SCREEN
    if (eucData.debug) {
      /* var BLEReadInterval = 0;
  var EngoBLEReadInterval = 0;
  var BLEWriteInterval = 0;
  var DFComputeInterval = 0;
  */
      var alignAxe = dc.getWidth() / 5;
      var space = dc.getHeight() / 10;
      var yGap = dc.getHeight() / 8;
      var xGap = dc.getWidth() / 12;
      dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
      dc.clear();
      dc.drawText(
        alignAxe,
        yGap,
        Graphics.FONT_TINY,
        "BLERI: " + eucData.BLEReadInterval,
        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
      );
      dc.drawText(
        alignAxe - xGap,
        space + yGap,
        Graphics.FONT_TINY,
        "BLERPT: " + eucData.BLEReadProcTime,
        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
      );
      dc.drawText(
        alignAxe - 2 * xGap,
        2 * space + yGap,
        Graphics.FONT_TINY,
        "BLEWI: " + eucData.BLEWriteInterval,
        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
      );
      dc.drawText(
        alignAxe - xGap,
        3 * space + yGap,
        Graphics.FONT_TINY,
        "BLENR: " + eucData.BLENotifRate,
        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
      );
      dc.drawText(
        alignAxe,
        4 * space + yGap,
        Graphics.FONT_TINY,
        "Paired: " + eucData.paired,
        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
      );

      dc.drawText(
        alignAxe - 2 * xGap,
        5 * space + yGap,
        Graphics.FONT_TINY,
        "DFCI: " + eucData.DFComputeInterval,
        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
      );
      dc.drawText(
        alignAxe - xGap,
        6 * space + yGap,
        Graphics.FONT_TINY,
        "Brand: " + eucData.wheelBrand,
        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
      ); /*
      dc.drawText(
        alignAxe - xGap,
        6 * space + yGap,
        Graphics.FONT_TINY,
        "TmrTme: " + eucData.activityTimerTime,
        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
      );
      dc.drawText(
        alignAxe,
        7 * space + yGap,
        Graphics.FONT_TINY,
        "rstOcc: " + reset,
        Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
      ); // END OF DEBUG SCREEN
      */
    } else {
      // System.println(eucData.isFirst);
      if (eucData.dataSource != 0 && !PhoneSource.hasData) {
        var srcName = "EUC World";
        if (eucData.dataSource == 1) {
          srcName = "WheelLife";
        } else if (eucData.dataSource == 2) {
          srcName = "DarknessBot";
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.drawText(
          dc.getWidth() / 2,
          dc.getHeight() / 2,
          Graphics.FONT_SYSTEM_XTINY,
          "Waiting for " +
            srcName +
            (PhoneSource.lastError != null
              ? "\n" + PhoneSource.lastError
              : ""),
          Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER
        );
      } else if (eucData.isFirst && !eucData.paired) {
        var textToDisplay =
          "Profile " +
          eucData.loadedProfile +
          " 1st connection\nPlease turn on your wheel\n and wait for connection\n\nensure only one wheel is ON!\n\nIf you enjoy this app :\n ko-fi.com/wheeldash";
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        dc.drawText(
          dc.getWidth() / 2,
          dc.getHeight() / 2,
          Graphics.FONT_SYSTEM_XTINY,
          textToDisplay,
          Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER
        );
      } else if (eucData.isFirst && eucData.paired && delay > 0) {
        var textToDisplay =
          "Profile " +
          eucData.loadedProfile +
          " connected.\n\nSaving wheel footprint...";
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        dc.drawText(
          dc.getWidth() / 2,
          dc.getHeight() / 2,
          Graphics.FONT_XTINY,
          textToDisplay,
          Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER
        );
      } else {
        var scr_height = dc.getHeight();
        var scr_width = dc.getWidth();
        if (eucData.fieldNB == 6) {
          var gap;
          var fieldNameFont = Graphics.FONT_XTINY;
          var fieldValueFont = nb_Font;
          var fieldNameFontHeight = Graphics.getFontHeight(fieldNameFont);
          var fieldValueFontHeight = Graphics.getFontHeight(fieldValueFont);
          if (scr_width < 260) {
            gap = dc.getWidth() / 80;
            fieldNameFontHeight = fieldNameFontHeight - 4;
          } else {
            gap = dc.getWidth() / 40;
          }
          dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
          dc.clear();
          drawBackground(dc);
          if (eucData.drawLines) {
            dc.setColor(eucData.linesColor, Graphics.COLOR_BLACK);
            dc.drawLine(gap, scr_height / 2, scr_width - gap, scr_height / 2);
            dc.drawLine(
              scr_width / 2,
              2 * gap + (fieldNameFontHeight + fieldValueFontHeight),
              scr_width / 2,
              scr_height / 2 - 2 * gap
            );
            dc.drawLine(
              scr_width / 2,
              scr_height / 2 + 2 * gap,
              scr_width / 2,
              scr_height -
                2 * gap -
                (fieldNameFontHeight + fieldValueFontHeight)
            );
          }
          if (eucData.paired == true) {
            dc.setColor(eucData.txtColor, Graphics.COLOR_TRANSPARENT);
          } else {
            dc.setColor(eucData.txtColor_unpr, Graphics.COLOR_TRANSPARENT);
          }

          // Every field in this layout draws the same way: name centered at
          // (x, nameY), value centered at (x, nameY + fieldNameFontHeight)
          // directly below it. Only (x, nameY) differ per slot -- extracted
          // from the original per-field drawText calls verbatim, formula for
          // formula, so on-screen positions are unchanged.
          var sixFieldPositions = [
            [scr_width / 2, gap], // field 0: top-center
            [scr_width / 4, scr_height / 4], // field 1: left-upper
            [scr_width - scr_width / 4, scr_height / 4], // field 2: right-upper
            [scr_width / 4, scr_height / 2 + gap], // field 3: left-lower
            [scr_width - scr_width / 4, scr_height / 2 + gap], // field 4: right-lower
            [
              scr_width / 2,
              scr_height - gap - fieldNameFontHeight - fieldValueFontHeight,
            ], // field 5: bottom-center
          ];
          for (var i = 0; i < sixFieldPositions.size(); i++) {
            var x = sixFieldPositions[i][0];
            var nameY = sixFieldPositions[i][1];
            dc.drawText(
              x,
              nameY,
              fieldNameFont,
              fieldNames[i],
              Graphics.TEXT_JUSTIFY_CENTER
            );
            dc.drawText(
              x,
              nameY + fieldNameFontHeight,
              fieldValueFont,
              fieldValues[i],
              Graphics.TEXT_JUSTIFY_CENTER
            );
          }
        }
        // 8 fields layout
        if (eucData.fieldNB == 8) {
          var gap;
          var fieldNameFont = Graphics.FONT_XTINY;
          var fieldValueFont = nb_Font;
          var fieldNameFontHeight = Graphics.getFontHeight(fieldNameFont);
          var fieldValueFontHeight = Graphics.getFontHeight(fieldValueFont);
          if (scr_width < 260) {
            gap = dc.getWidth() / 80;
            fieldNameFontHeight = fieldNameFontHeight - 4;
          } else {
            gap = dc.getWidth() / 80;
          }
          dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
          dc.clear();
          drawBackground(dc);
          if (eucData.drawLines) {
            dc.setColor(eucData.linesColor, Graphics.COLOR_BLACK);
            dc.drawLine(
              gap,
              scr_height / 2.6,
              scr_width - gap,
              scr_height / 2.6
            );
            dc.drawLine(
              scr_width / 2,
              2 * gap + fieldValueFontHeight,
              scr_width / 2,
              scr_height / 2.6 - 2 * gap
            );
            dc.drawLine(
              scr_width / 2,
              scr_height / 2.6 + 2 * gap,
              scr_width / 2,
              scr_height / 1.6 - 2 * gap
            );
            dc.drawLine(
              gap,
              scr_height / 1.6,
              scr_width - gap,
              scr_height / 1.6
            );
            dc.drawLine(
              scr_width / 2,
              scr_height / 1.6 + 2 * gap,
              scr_width / 2,
              scr_height - (2 * gap + fieldValueFontHeight)
            );
          }
          if (eucData.paired == true) {
            dc.setColor(eucData.txtColor, Graphics.COLOR_TRANSPARENT);
          } else {
            dc.setColor(eucData.txtColor_unpr, Graphics.COLOR_TRANSPARENT);
          }

          // Fields 0 and 7 are value-only (no name label, top and bottom
          // center). Fields 1-6 follow the same name-above-value pattern as
          // the 6-field layout: name centered at (x, nameY), value centered
          // at (x, nameY + fieldNameFontHeight). (x, nameY) per slot
          // extracted verbatim from the original per-field drawText calls.
          dc.drawText(
            scr_width / 2,
            gap,
            fieldValueFont,
            fieldValues[0],
            Graphics.TEXT_JUSTIFY_CENTER
          );

          var eightFieldPositions = [
            [scr_width / 3.7, scr_height / 6.4], // field 1: left-upper
            [scr_width - scr_width / 3.7, scr_height / 6.4], // field 2: right-upper
            [scr_width / 4.5, scr_height / 2.6 + gap], // field 3: left-mid
            [scr_width - scr_width / 4.5, scr_height / 2.6 + gap], // field 4: right-mid
            [scr_width / 3.7, scr_height / 1.6 + gap], // field 5: left-lower
            [scr_width - scr_width / 3.7, scr_height / 1.6 + gap], // field 6: right-lower
          ];
          for (var i = 0; i < eightFieldPositions.size(); i++) {
            var x = eightFieldPositions[i][0];
            var nameY = eightFieldPositions[i][1];
            var fieldIdx = i + 1;
            dc.drawText(
              x,
              nameY,
              fieldNameFont,
              fieldNames[fieldIdx],
              Graphics.TEXT_JUSTIFY_CENTER
            );
            dc.drawText(
              x,
              nameY + fieldNameFontHeight,
              fieldValueFont,
              fieldValues[fieldIdx],
              Graphics.TEXT_JUSTIFY_CENTER
            );
          }

          dc.drawText(
            scr_width / 2,
            scr_height - gap - fieldValueFontHeight,
            fieldValueFont,
            fieldValues[7],
            Graphics.TEXT_JUSTIFY_CENTER
          );
        }
        if (!EUCAlarms.textAlert.equals("none")) {
          dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
          dc.fillRectangle(
            0,
            dc.getWidth() / 2 - Graphics.getFontHeight(Graphics.FONT_SMALL) / 2,
            dc.getWidth(),
            Graphics.getFontHeight(Graphics.FONT_SMALL)
          );
          dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
          dc.drawLine(
            0,
            dc.getHeight() / 2 -
              Graphics.getFontHeight(Graphics.FONT_SMALL) / 2 -
              1,
            dc.getWidth(),
            dc.getHeight() / 2 -
              Graphics.getFontHeight(Graphics.FONT_SMALL) / 2 -
              1
          );
          dc.drawLine(
            0,
            dc.getHeight() / 2 +
              Graphics.getFontHeight(Graphics.FONT_SMALL) / 2 +
              1,
            dc.getWidth(),
            dc.getHeight() / 2 +
              Graphics.getFontHeight(Graphics.FONT_SMALL) / 2 +
              1
          );
          dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
          dc.drawText(
            dc.getWidth() / 2,
            dc.getHeight() / 2 -
              Graphics.getFontHeight(Graphics.FONT_SMALL) / 2,
            Graphics.FONT_SMALL,
            EUCAlarms.textAlert,
            Graphics.TEXT_JUSTIFY_CENTER
          );
        }

        if (eucData.displayWind == true || eucData.displayNorth == true) {
          var posInfo = Position.getInfo();
          if (posInfo.accuracy >= 2) {
            if (eucData.displayWind == true) {
              renderWindOnUI(scr_width, dc, posInfo);
            }
            if (eucData.displayNorth == true) {
              renderNorthOnUI(scr_width, dc, posInfo);
            }
          }
        }
      }
    }
  }
  /*
    if (eucData.GUI == true) {
      View.onUpdate(dc);
    }
    
}*/
  function renderNorthOnUI(screenDiam, dc, posInfo) {
    var rawNorth = posInfo.heading;
    if (rawNorth != null) {
      var north = rawNorth * RAD_TO_DEG;
      var ratio = COMPASS_REFERENCE_SCREEN_DIAM / screenDiam;

      var arrow_width = (screenDiam * ratio) / 110;

      var arrow_heigth = screenDiam / 2 - screenDiam / 20;
      var arrow_heigth2 = screenDiam / 2 - screenDiam / 25;

      var x1 = getXY(screenDiam, 0, screenDiam / 2 - 1, north, 1);
      var x2 = getXY(screenDiam, 0, arrow_heigth, north - arrow_width, 1);
      var x3 = getXY(screenDiam, 0, arrow_heigth2, north, 1);
      var x4 = getXY(screenDiam, 0, arrow_heigth, north + arrow_width, 1);
      //var ptsStroke = [x1, x2, x3];
      var ptsFill = [x1, x2, x3, x4];
      dc.setColor(0xd53420, Graphics.COLOR_TRANSPARENT);
      /*  dc.setPenWidth(1);
      dc.drawLine(
        ptsStroke[0][0],
        ptsStroke[0][1],
        ptsStroke[1][0],
        ptsStroke[1][1]
      );
      dc.drawLine(
        ptsStroke[1][0],
        ptsStroke[1][1],
        ptsStroke[2][0],
        ptsStroke[2][1]
      );
      dc.drawLine(
        ptsStroke[2][0],
        ptsStroke[2][1],
        ptsStroke[0][0],
        ptsStroke[0][1]
      );*/
      dc.fillPolygon(ptsFill);
    }
  }

  function renderWindOnUI(screenDiam, dc, posInfo) {
    var wx = Weather.getCurrentConditions();
    if (wx != null) {
      var windBearing = wx.windBearing;
      var rawNorth = posInfo.heading;

      if (rawNorth != null && windBearing != null) {
        var north = rawNorth * RAD_TO_DEG;
        var wind = windBearing + north;

        var ratio = COMPASS_REFERENCE_SCREEN_DIAM / screenDiam;
        var arrow_width = (screenDiam * ratio) / 110;
        var arrow_heigth = screenDiam / 2 - screenDiam / 20;
        var arrow_heigth2 = screenDiam / 2 - screenDiam / 25;

        var x1 = getXY(screenDiam, 0, screenDiam / 2 - 1, wind, 1);
        var x2 = getXY(screenDiam, 0, arrow_heigth, wind - arrow_width, 1);
        var x3 = getXY(screenDiam, 0, arrow_heigth2, wind, 1);
        var x4 = getXY(screenDiam, 0, arrow_heigth, wind + arrow_width, 1);
        //var ptsStroke = [x1, x3, x4];
        var ptsFill = [x1, x2, x3, x4];
        dc.setColor(0x0077b6, Graphics.COLOR_TRANSPARENT);
        /* dc.setPenWidth(1);
      dc.drawLine(
        ptsStroke[0][0],
        ptsStroke[0][1],
        ptsStroke[1][0],
        ptsStroke[1][1]
      );
      dc.drawLine(
        ptsStroke[1][0],
        ptsStroke[1][1],
        ptsStroke[2][0],
        ptsStroke[2][1]
      );
      dc.drawLine(
        ptsStroke[2][0],
        ptsStroke[2][1],
        ptsStroke[0][0],
        ptsStroke[0][1]
      );*/
        dc.fillPolygon(ptsFill);
      }
    }
  }
  function drawBackground(dc) {
    if (fill_logo != null) {
      //dc.setColor(eucData.logoColor, Graphics.COLOR_TRANSPARENT);
      dc.setColor(eucData.logoColor, Graphics.COLOR_TRANSPARENT);

      for (var i = 0; i < fill_logo.size(); i++) {
        dc.fillPolygon(fill_logo[i]);
      }
    }
    if (empty_logo != null) {
      dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
      for (var i = 0; i < empty_logo.size(); i++) {
        dc.fillPolygon(empty_logo[i]);
      }
    }
  }
  function loadStoredValues() {
    if (Storage.getValue("maxTemp") != null) {
      maxTemp = Storage.getValue("maxTemp");
    }
    if (Storage.getValue("minTemp") != null) {
      minTemp = Storage.getValue("minTemp");
    }
    if (Storage.getValue("maxVoltage") != null) {
      maxVoltage = Storage.getValue("maxVoltage");
    }
    if (Storage.getValue("minVoltage") != null) {
      minVoltage = Storage.getValue("minVoltage");
    }
    if (Storage.getValue("maxBatteryPerc") != null) {
      maxBatteryPerc = Storage.getValue("maxBatteryPerc");
    }
    if (Storage.getValue("minBatteryPerc") != null) {
      minBatteryPerc = Storage.getValue("minBatteryPerc");
    }
    if (Storage.getValue("sessionDistance") != null) {
      sessionDistance = Storage.getValue("sessionDistance");
    }
    if (Storage.getValue("avgSpeed") != null) {
      avgSpeed = Storage.getValue("avgSpeed");
    }
    if (Storage.getValue("maxPWM") != null) {
      maxPWM = Storage.getValue("maxPWM");
    }
    if (Storage.getValue("movingmsec") != null) {
      movingmsec = Storage.getValue("movingmsec");
    }
    if (Storage.getValue("avgCurrent") != null) {
      avgCurrent = Storage.getValue("avgCurrent");
    }
    if (Storage.getValue("avgPower") != null) {
      avgPower = Storage.getValue("avgPower");
    }
    if (Storage.getValue("maxSpeed") != null) {
      maxSpeed = Storage.getValue("maxSpeed");
    }
    if (Storage.getValue("maxPower") != null) {
      maxPower = Storage.getValue("maxPower");
    }
    if (Storage.getValue("maxCurrent") != null) {
      maxCurrent = Storage.getValue("maxCurrent");
    }
    if (Storage.getValue("sumCurrent") != null) {
      sumCurrent = Storage.getValue("sumCurrent");
    }
    if (Storage.getValue("sumPower") != null) {
      sumPower = Storage.getValue("sumPower");
    }
    if (Storage.getValue("callNb") != null) {
      callNb = Storage.getValue("callNb");
    }
    if (Storage.getValue("startingEUCTripDistance") != null) {
      startingEUCTripDistance = Storage.getValue("startingEUCTripDistance");
    }
    if (Storage.getValue("EUCBatteryPercStart") != null) {
      EUCBatteryPercStart = Storage.getValue("EUCBatteryPercStart");
    }

    if (eucData.useRadar == true) {
      if (Storage.getValue("totalVehCount") == null) {
        eucData.totalVehCount = 0;
      } else {
        eucData.totalVehCount = Storage.getValue("totalVehCount");
      }
    }

    if (movingmsec > 0) {
      averageMovingSpeed = sessionDistance / (movingmsec / 3600000.0);
    }
    updatePreviousMinMaxAvgValues();

    // should only be required for max values
    mMaxSpeedField.setData(maxSpeed);
    mMaxPWMField.setData(maxPWM);
    mMaxTempField.setData(maxTemp);
    //mMinVoltageField.setData(minVoltage);
    //mMaxVoltageField.setData(maxVoltage);
    mMinBatteryField.setData(minBatteryPerc);
  }

  function onTimerReset() {
    //System.println("reset");
    clearStoredValues();
  }
  function onTimerStop() {
    // System.println("stop");
    Storage.setValue("maxTemp", maxTemp);
    Storage.setValue("minTemp", minTemp);
    Storage.setValue("maxVoltage", maxVoltage);
    Storage.setValue("minVoltage", minVoltage);
    Storage.setValue("maxBatteryPerc", maxBatteryPerc);
    Storage.setValue("minBatteryPerc", minBatteryPerc);
    Storage.setValue("sessionDistance", sessionDistance);
    Storage.setValue("avgSpeed", avgSpeed);
    Storage.setValue("avgCurrent", avgCurrent);
    Storage.setValue("avgPower", avgPower);
    Storage.setValue("maxSpeed", maxSpeed);
    Storage.setValue("maxPWM", maxPWM);
    Storage.setValue("maxCurrent", maxCurrent);
    Storage.setValue("maxPower", maxPower);
    Storage.setValue("sumCurrent", sumCurrent);
    Storage.setValue("sumPower", sumPower);
    Storage.setValue("callNb", callNb);
    Storage.setValue("movingmsec", movingmsec);
    Storage.setValue("startingEUCTripDistance", startingEUCTripDistance);
    Storage.setValue("EUCBatteryPercStart", EUCBatteryPercStart);
    Storage.setValue(
      "statsWheelName",
      Properties.getValue("wheelName_p" + eucData.loadedProfile)
    );
    Storage.setValue("statsTimerTime", eucData.activityTimerTime);
    if (eucData.useRadar == true) {
      Storage.setValue("totalVehCount", eucData.totalVehCount);
    }
  }
}
