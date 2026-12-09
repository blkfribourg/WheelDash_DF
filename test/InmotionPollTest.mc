import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// InMotion V2 request loop (IMV2Decoder): a data field has no timer, so each
// reply sends the next request and compute() runs a watchdog for lost replies.

// Stands in for eucBLEDelegate: records what the decoder writes.
(:test)
class InmotionTestBle {
  var sent = [];
  function sendInmotionRequest(request) {
    sent.add(request);
  }
}

(:test)
module InmotionPollTest {
  // AA AA 14 len 84 + 15 payload bytes: the first 20 bytes of a live frame.
  const LIVE_REPLY = [
    0xaa, 0xaa, 0x14, 0x57, 0x84, 0x0d, 0x59, 0xf6, 0xff, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  ]b;

  // Requests in the official app's framing: AA AA 16 03 02 21 <cmd> <xor>.
  function isLive(request) {
    return request.size() == 8 && request[2] == 0x16 && request[6] == 0x04 && request[7] == 0x32;
  }

  function isStats(request) {
    return request.size() == 8 && request[2] == 0x16 && request[6] == 0x11 && request[7] == 0x27;
  }

  function newDecoder(ble) {
    VectorTest.reset();
    eucData.wheelBrand = 5;
    eucData.model = "P6";
    eucData.paired = true;
    var d = new IMV2Decoder();
    d.setBleDelegate(ble);
    return d;
  }
}

(:test)
function inmotionFirstRequestIsLiveData(logger as Logger) as Boolean {
  var ble = new InmotionTestBle();
  var d = InmotionPollTest.newDecoder(ble);
  d.sendRequest();
  return ble.sent.size() == 1 && InmotionPollTest.isLive(ble.sent[0]);
}

(:test)
function inmotionEachReplySendsOneRequest(logger as Logger) as Boolean {
  var ble = new InmotionTestBle();
  var d = InmotionPollTest.newDecoder(ble);
  d.sendRequest();
  d.frameBuffer(null, InmotionPollTest.LIVE_REPLY);
  d.frameBuffer(null, InmotionPollTest.LIVE_REPLY);
  if (ble.sent.size() != 3) {
    logger.error("sent " + ble.sent.size() + " requests, want 3");
    return false;
  }
  // The reply was decoded on the way (P6 voltage 227.97 V).
  return (eucData.voltage - 227.97).abs() < 0.001;
}

(:test)
function inmotionUnsolicitedFrameSendsNothing(logger as Logger) as Boolean {
  var ble = new InmotionTestBle();
  var d = InmotionPollTest.newDecoder(ble);
  d.sendRequest();
  d.frameBuffer(null, InmotionPollTest.LIVE_REPLY); // reply: next request
  d.frameBuffer(null, InmotionPollTest.LIVE_REPLY); // reply: next request
  // The rest of a frame some wheels send as a second notification.
  d.frameBuffer(null, [0x00, 0x00, 0xb7, 0xe6, 0xdc, 0x03]b);
  return ble.sent.size() == 3;
}

(:test)
function inmotionStatisticsEvery48Requests(logger as Logger) as Boolean {
  var ble = new InmotionTestBle();
  var d = InmotionPollTest.newDecoder(ble);
  d.sendRequest();
  for (var i = 0; i < 47; i++) {
    d.frameBuffer(null, InmotionPollTest.LIVE_REPLY);
  }
  var last = ble.sent[ble.sent.size() - 1];
  if (ble.sent.size() != 48 || !InmotionPollTest.isStats(last)) {
    logger.error("request 48 is not the statistics request");
    return false;
  }
  return InmotionPollTest.isLive(ble.sent[46]);
}

(:test)
function inmotionWatchdogResendsALostRequest(logger as Logger) as Boolean {
  var ble = new InmotionTestBle();
  var d = InmotionPollTest.newDecoder(ble);
  d.sendRequest();
  d.watchdog(); // reply not due yet
  if (ble.sent.size() != 1) {
    logger.error("watchdog resent before the timeout");
    return false;
  }
  d.requestTime = System.getTimer() - 2000; // no reply for 2 s
  d.watchdog();
  return ble.sent.size() == 2;
}

(:test)
function inmotionWatchdogIdleBeforeTheFirstRequest(logger as Logger) as Boolean {
  var ble = new InmotionTestBle();
  var d = InmotionPollTest.newDecoder(ble);
  d.watchdog();
  return ble.sent.size() == 0;
}

// The cell-scaled curve is the 126 V KingSong one at 30 cells.
(:test)
function inmotionBatteryMatchesThe30CellCurve(logger as Logger) as Boolean {
  var got = eucData.inmotionBattery(117.0, 30);
  var want = (117.0 - 99.75) / 0.255;
  if ((got - want).abs() > 0.001) {
    logger.error("got " + got + ", want " + want);
    return false;
  }
  return eucData.inmotionBattery(126.0, 30) == 100.0 &&
    eucData.inmotionBattery(90.0, 30) == 0.0 &&
    eucData.inmotionBattery(117.0, 0) == 0.0;
}

// Replies in the official app's framing carry the routing pair (21 02 = main
// board to app) before the command: every field is 2 bytes later. A battery
// pack's reply (another address) is not decoded.
(:test)
function inmotionOfficialFramingReplies(logger as Logger) as Boolean {
  VectorTest.reset();
  eucData.wheelBrand = 5;
  eucData.model = "V13";
  var d = new IMV2Decoder();
  // voltage 112.80, current 2.00, speed at payload 8 = 30.00
  var live = [
    0xaa, 0xaa, 0x16, 0x59, 0x24, 0x02, 0x84, 0x10, 0x2c, 0xc8, 0x00, 0x00,
    0x00, 0x00, 0x00, 0xb8, 0x0b, 0x00, 0x00, 0x00,
  ]b;
  d.frameBuffer(null, live);
  if (eucData.speed != null) {
    logger.debug("battery pack reply decoded");
    return false;
  }
  live[4] = 0x21;
  d.frameBuffer(null, live);
  var ok =
    (eucData.voltage - 112.8).abs() < 0.001 &&
    (eucData.current - 2.0).abs() < 0.001 &&
    (eucData.speed - 30.0).abs() < 0.001;
  // Statistics (0x91): odometer u32 at payload 0 = 1000.00 km.
  d.frameBuffer(null, [
    0xaa, 0xaa, 0x16, 0x59, 0x21, 0x02, 0x91, 0xa0, 0x86, 0x01, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  ]b);
  return ok && (eucData.totalDistance - 1000.0).abs() < 0.001;
}
