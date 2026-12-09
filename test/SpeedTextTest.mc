import Toybox.Lang;
import Toybox.Test;

// Speeds of 100 and up drop the decimal so they fit where "99.9" did.
(:test)
function speedTextDropsTheDecimalFrom100(logger as Logger) as Boolean {
  Test.assertEqual(speedText(0.0), "0.0");
  Test.assertEqual(speedText(42.36), "42.4");
  Test.assertEqual(speedText(99.94), "99.9");
  Test.assertEqual(speedText(99.96), "100"); // not "100.0"
  Test.assertEqual(speedText(136.23), "136");
  Test.assertEqual(speedText(327.67), "328");
  Test.assertEqual(speedText(null), "--");
  return true;
}

// InMotion: a V13 free spin at 136.23 km/h is kept, not dropped.
(:test)
function inmotionSpeedAbove100IsKept(logger as Logger) as Boolean {
  VectorTest.reset();
  eucData.wheelBrand = 5;
  eucData.model = "V13";
  var d = new IMV2Decoder();
  // AA AA 14 len 84, payload: voltage 0, current 2, 4, 6, speed 8 = 13623 (0x3537).
  d.frameBuffer(null, [
    0xaa, 0xaa, 0x14, 0x57, 0x84, 0x10, 0x2c, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x37, 0x35, 0x00, 0x00, 0x00, 0x00, 0x00,
  ]b);
  return (eucData.speed - 136.23).abs() < 0.001;
}
