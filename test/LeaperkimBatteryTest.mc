import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

// Leaperkim battery %: the curve follows the pack size, picked from the protocol
// version. The Sherman P (version 10, 42S) had no case and read 1 %, whatever
// the voltage. It now reads like the Oryx, the other 42S model, both with the
// built-in curve and with the rider's minimum cell voltage.

function lkAssertNear(got, want) as Void {
  Test.assertMessage(got != null && (got - want).abs() < 0.01, "got " + got + ", want " + want);
}

(:test)
function lkShermanPReadsLikeTheOryx(logger as Logger) as Boolean {
  eucData.dataSource = 0;
  eucData.wheelBrand = 1;
  var cellVolts = [0, 3.0]; // built-in curve, then the rider's own
  var volts = [176.4, 165.0, 150.0, 141.0, 135.0];
  for (var c = 0; c < cellVolts.size(); c++) {
    eucData.minCellVolt = cellVolts[c];
    for (var i = 0; i < volts.size(); i++) {
      eucData.voltage = volts[i];
      eucData.version = 8;
      var oryx = eucData.getBatteryPercentage();
      eucData.version = 10;
      lkAssertNear(eucData.getBatteryPercentage(), oryx);
    }
  }
  eucData.minCellVolt = 0;
  eucData.voltage = 160.0;
  lkAssertNear(eucData.getBatteryPercentage(), (160.0 - 141.23) / 0.34125);
  return true;
}
