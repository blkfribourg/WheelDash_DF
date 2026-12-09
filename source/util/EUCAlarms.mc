import Toybox.Attention;
import Toybox.Lang;
import Toybox.Time;
using Toybox.System;

module EUCAlarms {
  var alarmDelay = 0;
  var alarmType = "none";
  var PWMAlarm = false;
  var speedAlarm = false;
  var tempAlarm = false;
  var nextTrigger as Moment?;
  var triggerDelay = new Time.Duration(1);
  var triggerAlarm = false;
  //  var displayingAlert = false;
  var PWM1_thr = 0;
  var PWM2_thr = 0;
  var vibeKilled = true;
  var toneKilled = true;
  var textAlert = "none";
  var PWMVibe, PWMDangerVibe, speedVibe, tempVibe, killVibe;
  var PWMTone, PWMDangerTone, speedTone, tempTone, killTone;

  function alarmsInit() {
    initVibes(eucData.vibeIntensity);
    initTones();
    if (eucData.alarmThreshold_PWM != 0 && eucData.alarmThreshold2_PWM != 0) {
      if (eucData.alarmThreshold_PWM < eucData.alarmThreshold2_PWM) {
        PWM1_thr = eucData.alarmThreshold_PWM;
        PWM2_thr = eucData.alarmThreshold2_PWM;
      } else {
        PWM2_thr = eucData.alarmThreshold_PWM;
        PWM1_thr = eucData.alarmThreshold2_PWM;
      }
    }
    if (eucData.alarmThreshold_PWM != 0 && eucData.alarmThreshold2_PWM == 0) {
      PWM1_thr = eucData.alarmThreshold_PWM;
      PWM2_thr = 0;
    }
    if (eucData.alarmThreshold_PWM == 0 && eucData.alarmThreshold2_PWM != 0) {
      PWM1_thr = eucData.alarmThreshold2_PWM;
      PWM2_thr = 0;
    }
  }
  function initVibes(intensity) {
    if (Attention has :vibrate) {
      PWMVibe = [
        new Attention.VibeProfile(intensity, 250),
        new Attention.VibeProfile(0, 250),
        new Attention.VibeProfile(intensity, 250),
        new Attention.VibeProfile(0, 250),
      ];
      PWMDangerVibe = [
        new Attention.VibeProfile(intensity, 125),
        new Attention.VibeProfile(0, 125),
        new Attention.VibeProfile(intensity, 125),
        new Attention.VibeProfile(0, 125),
        new Attention.VibeProfile(intensity, 125),
        new Attention.VibeProfile(0, 125),
        new Attention.VibeProfile(intensity, 125),
        new Attention.VibeProfile(0, 125),
      ];
      speedVibe = [
        new Attention.VibeProfile(intensity, 350),
        new Attention.VibeProfile(0, 150),
        new Attention.VibeProfile(intensity, 100),
        new Attention.VibeProfile(0, 150),
        new Attention.VibeProfile(intensity, 100),
        new Attention.VibeProfile(0, 150),
      ];
      tempVibe = [
        new Attention.VibeProfile(intensity, 500),
        new Attention.VibeProfile(0, 200),
        new Attention.VibeProfile(intensity, 100),
        new Attention.VibeProfile(0, 200),
      ];
      killVibe = [new Attention.VibeProfile(0, 1)];
    }
  }

  function initTones() {
    if (Attention has :ToneProfile) {
      if (eucData.motorbikeHeadset == true) {
        PWMTone = Attention.TONE_INTERVAL_ALERT;

        PWMDangerTone = Attention.TONE_TIME_ALERT;

        speedTone = Attention.TONE_CANARY;

        tempTone = Attention.TONE_ALERT_HI;
      } else {
        PWMTone = [
          new Attention.ToneProfile(435, 250),
          new Attention.ToneProfile(0, 250),
          new Attention.ToneProfile(435, 250),
          new Attention.ToneProfile(0, 250),
        ];
        PWMDangerTone = [
          new Attention.ToneProfile(535, 125),
          new Attention.ToneProfile(0, 125),
          new Attention.ToneProfile(535, 125),
          new Attention.ToneProfile(0, 125),
          new Attention.ToneProfile(535, 125),
          new Attention.ToneProfile(0, 125),
          new Attention.ToneProfile(535, 125),
          new Attention.ToneProfile(0, 125),
        ];
        speedTone = [
          new Attention.ToneProfile(420, 350),
          new Attention.ToneProfile(0, 150),
          new Attention.ToneProfile(516, 100),
          new Attention.ToneProfile(0, 150),
          new Attention.ToneProfile(420, 100),
          new Attention.ToneProfile(0, 150),
        ];
        tempTone = [
          new Attention.ToneProfile(435, 500),
          new Attention.ToneProfile(0, 200),
          new Attention.ToneProfile(488, 100),
          new Attention.ToneProfile(0, 200),
        ];
        killTone = [new Attention.ToneProfile(10000, 1)];
      }
    }
  }

  function setAlarmType() {
    if (PWMAlarm == true) {
      textAlert = "!! PWM Alarm !!";
      //  displayingAlert = true;
    } else {
      if (tempAlarm == true) {
        textAlert = "!! Temperature Alarm !!";
        //  displayingAlert = true;
      } else if (speedAlarm == true) {
        textAlert = "!! Speed Alarm !!";
        //   displayingAlert = true;
      }
    }

    if (PWMAlarm == false && tempAlarm == false && speedAlarm == false) {
      // displayingAlert = false;
      textAlert = "none";
      if (
        killVibe != null &&
        eucData.vibeIntensity != 0 &&
        triggerAlarm == false &&
        vibeKilled == false
      ) {
        Attention.vibrate(killVibe);
        vibeKilled = true;
      }
      if (killTone != null && triggerAlarm == false && toneKilled == false) {
        playSound(killTone);
        toneKilled = true;
      }
    }
  }
  function checkAlarms() {
    // System.println("alarmCheck");
    triggerAlarm = true;
    var now = Time.now();

    if (nextTrigger != null && nextTrigger.compare(now) >= 0) {
      triggerAlarm = false;
    }

    if (PWM1_thr != 0) {
      if (PWM2_thr != 0) {
        if (
          eucData.PWM > PWM1_thr &&
          eucData.PWM < PWM2_thr &&
          triggerAlarm == true
        ) {
          nextTrigger = now.add(triggerDelay);
          if (PWMVibe != null && eucData.vibeIntensity != 0) {
            Attention.vibrate(PWMVibe);
            vibeKilled = false;
          }
          if (PWMTone != null) {
            playSound(PWMTone);
            toneKilled = false;
          }
          PWMAlarm = true;
        }
        if (eucData.PWM > PWM2_thr && triggerAlarm == true && PWM2_thr != 0) {
          if (PWMDangerVibe != null && eucData.vibeIntensity != 0) {
            Attention.vibrate(PWMDangerVibe);
            vibeKilled = false;
          }
          if (PWMDangerTone != null) {
            playSound(PWMDangerTone);
            toneKilled = false;
          }
          nextTrigger = now.add(triggerDelay);
          PWMAlarm = true;
        }
      } else {
        if (eucData.PWM > PWM1_thr && triggerAlarm == true) {
          nextTrigger = now.add(triggerDelay);
          if (PWMVibe != null && eucData.vibeIntensity != 0) {
            Attention.vibrate(PWMVibe);
            vibeKilled = false;
          }
          if (PWMTone != null) {
            playSound(PWMTone);
            toneKilled = false;
          }
          PWMAlarm = true;
        }
      }
      if (eucData.PWM < PWM1_thr) {
        PWMAlarm = false;
      }
    }
    //Temperature alarm
    if (eucData.alarmThreshold_temp != 0) {
      if (
        eucData.correctedTemperature > eucData.alarmThreshold_temp &&
        triggerAlarm == true &&
        PWMAlarm == false
      ) {
        // PWM alarm have priority over temperature alarm
        nextTrigger = now.add(triggerDelay);
        if (tempVibe != null && eucData.vibeIntensity != 0) {
          Attention.vibrate(tempVibe);
          vibeKilled = false;
        }
        if (tempTone != null) {
          playSound(tempTone);
          toneKilled = false;
        }
        tempAlarm = true;
      }
      if (eucData.correctedTemperature < eucData.alarmThreshold_temp) {
        tempAlarm = false;
      }
    }
    //Speed alarm
    if (eucData.alarmThreshold_speed != 0) {
      //   System.println("speedCheck");
      //   System.println(eucData.correctedSpeed);
      //   System.println(PWMAlarm);
      //   System.println(tempAlarm);
      if (
        eucData.correctedSpeed > eucData.alarmThreshold_speed &&
        triggerAlarm == true &&
        PWMAlarm == false &&
        tempAlarm == false
      ) {
        nextTrigger = now.add(triggerDelay);

        // PWM alarm and temperature alarm have priority over speed alarm
        if (speedVibe != null && eucData.vibeIntensity != 0) {
          Attention.vibrate(speedVibe);
          vibeKilled = false;
        }
        if (speedTone != null) {
          playSound(speedTone);
          toneKilled = false;
        }
        speedAlarm = true;
      }
      if (eucData.correctedSpeed < eucData.alarmThreshold_speed) {
        speedAlarm = false;
      }
    }
    setAlarmType();
  }

  // Alarm raised by a phone app (WheelLife, EUC World): with a phone data
  // source the app's alarms are used instead of the thresholds above.
  // Kinds, by priority (PWM first, as in checkAlarms).
  const APP_NONE = 0;
  const APP_SPEED = 1;
  const APP_TEMP = 2;
  const APP_PWM = 3;

  //! Play the app alarm of the given kind (APP_*), at most once per
  //! triggerDelay, and show "!! <text> Alarm !!" while it is active.
  function checkAppAlarm(kind as Number, text as String) as Void {
    triggerAlarm = true;
    var now = Time.now();
    if (nextTrigger != null && nextTrigger.compare(now) >= 0) {
      triggerAlarm = false;
    }
    PWMAlarm = kind == APP_PWM;
    tempAlarm = kind == APP_TEMP;
    speedAlarm = kind == APP_SPEED;
    if (kind != APP_NONE && triggerAlarm == true) {
      nextTrigger = now.add(triggerDelay);
      var vibe = PWMAlarm ? PWMVibe : tempAlarm ? tempVibe : speedVibe;
      var tone = PWMAlarm ? PWMTone : tempAlarm ? tempTone : speedTone;
      if (vibe != null && eucData.vibeIntensity != 0) {
        Attention.vibrate(vibe);
        vibeKilled = false;
      }
      if (tone != null) {
        playSound(tone);
        toneKilled = false;
      }
    }
    setAlarmType();
    if (kind != APP_NONE) {
      textAlert = "!! " + text + " Alarm !!";
    }
  }

  function playSound(tone) {
    if (tone instanceof Lang.Number) {
      Attention.playTone(tone as Attention.Tone);
    }
    if (tone instanceof Lang.Array) {
      Attention.playTone({ :toneProfile => tone as Lang.Array });
    }
  }
}
