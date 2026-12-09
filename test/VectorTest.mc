import Toybox.Lang;
import Toybox.Test;

// Support for the generated decoder vector tests (test/generated/).
(:test)
module VectorTest {
  // Put every field a decoder writes back to "not decoded", so a field the
  // decoder never sets fails its check instead of passing on a leftover value
  // from the previous test. Settings that change decoding are pinned to the
  // neutral defaults the vectors were built with (metric, Celsius, no scale).
  function reset() as Void {
    eucData.ksWheelSoc = null;
    eucData.voltage = null;
    eucData.speed = null;
    eucData.tripDistance = null;
    eucData.totalDistance = null;
    eucData.Phcurrent = null;
    eucData.current = null;
    eucData.temperature = null;
    eucData.hPWM = null;
    eucData.version = null;
    eucData.model = "";
    eucData.KS18L_scale_toggle = false;
  }

  // Float32 on the watch: allow 1e-3 absolute, or 1e-5 relative for large values.
  function checkNumber(logger as Logger, field as String, got, want as Float) as Boolean {
    if (got == null) {
      logger.error(field + ": not decoded, want " + want);
      return false;
    }
    if (!(got instanceof Number || got instanceof Float || got instanceof Double || got instanceof Long)) {
      logger.error(field + ": got non-number " + got + ", want " + want);
      return false;
    }
    var tol = want.abs() * 0.00001;
    if (tol < 0.001) {
      tol = 0.001;
    }
    if ((got.toFloat() - want).abs() > tol) {
      logger.error(field + ": got " + got + ", want " + want);
      return false;
    }
    return true;
  }

  function checkString(logger as Logger, field as String, got, want as String) as Boolean {
    if (got == null || !(got instanceof String) || !got.equals(want)) {
      logger.error(field + ": got \"" + got + "\", want \"" + want + "\"");
      return false;
    }
    return true;
  }

  function checkNull(logger as Logger, field as String, got) as Boolean {
    if (got != null) {
      logger.error(field + ": got " + got + ", want nothing");
      return false;
    }
    return true;
  }
}

// The generated InMotion tests set the watch app's request type before each
// notification (its decoder reads queue.lastPacketType). The data field's
// IMV2Decoder tells replies apart by their command byte and ignores it.
(:test)
class VectorTestBle {
  var queue = new VectorTestQueue();
}

(:test)
class VectorTestQueue {
  var lastPacketType = "live";
}

