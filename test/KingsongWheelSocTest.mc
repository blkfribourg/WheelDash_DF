import Toybox.Lang;
import Toybox.Test;

// The wheel's own battery % from 0xf6 (byte 4 = % + 1) comes before the
// voltage curve, as in the Amazfit build; the rider's own curve (minimum cell
// voltage) still comes first. 0 or > 101 means the wheel reports none.
(:test)
function ksWheelSocFromF6(logger as Logger) as Boolean {
  VectorTest.reset();
  eucData.dataSource = 0;
  eucData.minCellVolt = 0;
  eucData.wheelBrand = 2;
  eucData.model = "KS-S22";
  eucData.voltage = 110.0;
  var curve = eucData.getBatteryPercentage();
  var f6 = [
    0xaa, 0x55, 0x00, 0x00, 72, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0xf6, 0x14, 0x5a, 0x5a,
  ]b;
  var ks = new KingsongDecoder();
  ks.processFrame(f6);
  lkAssertNear(eucData.getBatteryPercentage(), 71.0);
  eucData.minCellVolt = 3.0; // the rider's curve wins
  var rider = eucData.getBatteryPercentage();
  Test.assertMessage((rider - 71.0).abs() > 0.5, "rider curve ignored: " + rider);
  eucData.minCellVolt = 0;
  f6[4] = 0; // the wheel stops reporting one
  ks.processFrame(f6);
  lkAssertNear(eucData.getBatteryPercentage(), curve);
  return true;
}
