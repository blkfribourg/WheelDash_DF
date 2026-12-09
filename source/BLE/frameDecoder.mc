import Toybox.Lang;
using Toybox.BluetoothLowEnergy as Ble;
using Toybox.System;
using Toybox.Application.Storage;
module frameDecoder {
  function init() {
    if (eucData.wheelBrand == 0) {
      return new GwDecoder();
    }
    if (eucData.wheelBrand == 1) {
      return new VeteranDecoder();
    }
    if (eucData.wheelBrand == 2 || eucData.wheelBrand == 3) {
      return new KingsongDecoder();
    }
    if (eucData.wheelBrand == 4 || eucData.wheelBrand == 5) {
      return new IMV2Decoder();
    } else {
      return null;
    }
  }
}

class GwDecoder {
  function frameBuffer(transmittedFrame) {
    for (var i = 0; i < transmittedFrame.size(); i++) {
      if (checkChar(transmittedFrame[i]) == true) {
        // process frame and guess type
        if (frame[18].toNumber() == 0) {
          // Frame A
          processFrameA(frame);
        } else if (frame[18].toNumber() == 4) {
          // Frame B
          processFrameB(frame);
        }
      }
    }
  }

  // adapted from wheellog
  const STATE_UNKNOWN = 0;
  const STATE_COLLECTING = 1;
  const STATE_DONE = 2;
  var oldc;
  var frame as ByteArray?;
  var state = STATE_UNKNOWN;
  function checkChar(c) {
    if (state == STATE_COLLECTING && frame != null) {
      frame.add(c);
      oldc = c;

      var size = frame.size();

      if (
        (size == 20 && c.toNumber() != 24) ||
        (size > 20 && size <= 24 && c.toNumber() != 90)
      ) {
        state = STATE_UNKNOWN;
        return false;
      }

      if (size == 24) {
        state = STATE_DONE;
        return true;
      }

      // Begode firmware emits short garbage packets "55 AA 5A" and
      // "55 AA 5A 5A" between real frames: resync on the embedded header,
      // otherwise the frame that follows is swallowed. (WheelLog does the same.)
      if (
        (size == 5 && frame[2] == 0x5a && frame[3] == 0x55 && frame[4] == 0xaa) ||
        (size == 6 &&
          frame[2] == 0x5a &&
          frame[3] == 0x5a &&
          frame[4] == 0x55 &&
          frame[5] == 0xaa)
      ) {
        frame = [0x55, 0xaa]b;
        return false;
      }
    } else {
      if (oldc != null && oldc.toNumber() == 85 && c.toNumber() == 170) {
        // beguining of a frame
        frame = new [0]b;
        frame.add(85);
        frame.add(170);
        state = STATE_COLLECTING;
      }
      oldc = c;
    }
    return false;
  }

  function processFrameB(value) {
    eucData.totalDistance = UInt32FromBytesBE(value, 2) / 1000.0; // in km
  }
  function processFrameA(value) {
    eucData.voltage = shortFromBytesBE(value, 2) / 100.0;
    eucData.speed = (signedShortFromBytesBE(value, 4).abs() * 3.6) / 100.0;
    eucData.tripDistance = shortFromBytesBE(value, 8) / 1000.0; //in km
    eucData.Phcurrent = signedShortFromBytesBE(value, 10) / 100.0;
    eucData.temperature = signedShortFromBytesBE(value, 12) / 340.0 + 36.53;
    eucData.hPWM = signedShortFromBytesBE(value, 14).abs() / 100.0;
  }
}

class VeteranDecoder {
  function calculateCRC32(rawData, offset, crcLastIndex) {
    var crc = 0xffffffffl;
    for (var i = 0; i < crcLastIndex; i++) {
      crc =
        (crc >> 8) ^
        (crc32Table[((crc & 0xff) ^ rawData[i + offset]).toNumber()] &
          0xffffffffl);
    }
    crc ^= 0xffffffff;
    return crc.toNumber();
  }

  var crc32Table = [
    0x00000000, 0x77073096, 0xee0e612c, 0x990951ba, 0x076dc419, 0x706af48f,
    0xe963a535, 0x9e6495a3, 0x0edb8832, 0x79dcb8a4, 0xe0d5e91e, 0x97d2d988,
    0x09b64c2b, 0x7eb17cbd, 0xe7b82d07, 0x90bf1d91, 0x1db71064, 0x6ab020f2,
    0xf3b97148, 0x84be41de, 0x1adad47d, 0x6ddde4eb, 0xf4d4b551, 0x83d385c7,
    0x136c9856, 0x646ba8c0, 0xfd62f97a, 0x8a65c9ec, 0x14015c4f, 0x63066cd9,
    0xfa0f3d63, 0x8d080df5, 0x3b6e20c8, 0x4c69105e, 0xd56041e4, 0xa2677172,
    0x3c03e4d1, 0x4b04d447, 0xd20d85fd, 0xa50ab56b, 0x35b5a8fa, 0x42b2986c,
    0xdbbbc9d6, 0xacbcf940, 0x32d86ce3, 0x45df5c75, 0xdcd60dcf, 0xabd13d59,
    0x26d930ac, 0x51de003a, 0xc8d75180, 0xbfd06116, 0x21b4f4b5, 0x56b3c423,
    0xcfba9599, 0xb8bda50f, 0x2802b89e, 0x5f058808, 0xc60cd9b2, 0xb10be924,
    0x2f6f7c87, 0x58684c11, 0xc1611dab, 0xb6662d3d, 0x76dc4190, 0x01db7106,
    0x98d220bc, 0xefd5102a, 0x71b18589, 0x06b6b51f, 0x9fbfe4a5, 0xe8b8d433,
    0x7807c9a2, 0x0f00f934, 0x9609a88e, 0xe10e9818, 0x7f6a0dbb, 0x086d3d2d,
    0x91646c97, 0xe6635c01, 0x6b6b51f4, 0x1c6c6162, 0x856530d8, 0xf262004e,
    0x6c0695ed, 0x1b01a57b, 0x8208f4c1, 0xf50fc457, 0x65b0d9c6, 0x12b7e950,
    0x8bbeb8ea, 0xfcb9887c, 0x62dd1ddf, 0x15da2d49, 0x8cd37cf3, 0xfbd44c65,
    0x4db26158, 0x3ab551ce, 0xa3bc0074, 0xd4bb30e2, 0x4adfa541, 0x3dd895d7,
    0xa4d1c46d, 0xd3d6f4fb, 0x4369e96a, 0x346ed9fc, 0xad678846, 0xda60b8d0,
    0x44042d73, 0x33031de5, 0xaa0a4c5f, 0xdd0d7cc9, 0x5005713c, 0x270241aa,
    0xbe0b1010, 0xc90c2086, 0x5768b525, 0x206f85b3, 0xb966d409, 0xce61e49f,
    0x5edef90e, 0x29d9c998, 0xb0d09822, 0xc7d7a8b4, 0x59b33d17, 0x2eb40d81,
    0xb7bd5c3b, 0xc0ba6cad, 0xedb88320, 0x9abfb3b6, 0x03b6e20c, 0x74b1d29a,
    0xead54739, 0x9dd277af, 0x04db2615, 0x73dc1683, 0xe3630b12, 0x94643b84,
    0x0d6d6a3e, 0x7a6a5aa8, 0xe40ecf0b, 0x9309ff9d, 0x0a00ae27, 0x7d079eb1,
    0xf00f9344, 0x8708a3d2, 0x1e01f268, 0x6906c2fe, 0xf762575d, 0x806567cb,
    0x196c3671, 0x6e6b06e7, 0xfed41b76, 0x89d32be0, 0x10da7a5a, 0x67dd4acc,
    0xf9b9df6f, 0x8ebeeff9, 0x17b7be43, 0x60b08ed5, 0xd6d6a3e8, 0xa1d1937e,
    0x38d8c2c4, 0x4fdff252, 0xd1bb67f1, 0xa6bc5767, 0x3fb506dd, 0x48b2364b,
    0xd80d2bda, 0xaf0a1b4c, 0x36034af6, 0x41047a60, 0xdf60efc3, 0xa867df55,
    0x316e8eef, 0x4669be79, 0xcb61b38c, 0xbc66831a, 0x256fd2a0, 0x5268e236,
    0xcc0c7795, 0xbb0b4703, 0x220216b9, 0x5505262f, 0xc5ba3bbe, 0xb2bd0b28,
    0x2bb45a92, 0x5cb36a04, 0xc2d7ffa7, 0xb5d0cf31, 0x2cd99e8b, 0x5bdeae1d,
    0x9b64c2b0, 0xec63f226, 0x756aa39c, 0x026d930a, 0x9c0906a9, 0xeb0e363f,
    0x72076785, 0x05005713, 0x95bf4a82, 0xe2b87a14, 0x7bb12bae, 0x0cb61b38,
    0x92d28e9b, 0xe5d5be0d, 0x7cdcefb7, 0x0bdbdf21, 0x86d3d2d4, 0xf1d4e242,
    0x68ddb3f8, 0x1fda836e, 0x81be16cd, 0xf6b9265b, 0x6fb077e1, 0x18b74777,
    0x88085ae6, 0xff0f6a70, 0x66063bca, 0x11010b5c, 0x8f659eff, 0xf862ae69,
    0x616bffd3, 0x166ccf45, 0xa00ae278, 0xd70dd2ee, 0x4e048354, 0x3903b3c2,
    0xa7672661, 0xd06016f7, 0x4969474d, 0x3e6e77db, 0xaed16a4a, 0xd9d65adc,
    0x40df0b66, 0x37d83bf0, 0xa9bcae53, 0xdebb9ec5, 0x47b2cf7f, 0x30b5ffe9,
    0xbdbdf21c, 0xcabac28a, 0x53b39330, 0x24b4a3a6, 0xbad03605, 0xcdd70693,
    0x54de5729, 0x23d967bf, 0xb3667a2e, 0xc4614ab8, 0x5d681b02, 0x2a6f2b94,
    0xb40bbe37, 0xc30c8ea1, 0x5a05df1b, 0x2d02ef8d,
  ];

  var frameNb = 0;
  function frameBuffer(transmittedFrame) {
    for (var i = 0; i < transmittedFrame.size(); i++) {
      if (checkChar(transmittedFrame[i]) == true) {
        processFrame(frame);
      }
    }
  }

  // adapted from wheellog
  const STATE_UNKNOWN = 0;
  const STATE_COLLECTING = 1;
  const STATE_DONE = 2;
  const STATE_LENSEARCH = 3;
  // Safety cap mirroring the Amazfit-port LKDecoder's MAX_FRAME_SIZE: an
  // unrecognized protocol variant (e.g. a newer Leaperkim model) can desync
  // this state machine so it never hits a checkpoint mismatch or len+3,
  // otherwise growing frame without bound for the rest of the connection.
  const MAX_FRAME_SIZE = 256;
  var old1 = 0;
  var old2 = 0;
  var len = 0;
  var usingCrc = false;
  var frame as ByteArray?;
  var state = STATE_UNKNOWN;
  function checkChar(c) {
    if (state == STATE_COLLECTING && frame != null) {
      var size = frame.size();

      if (size >= MAX_FRAME_SIZE) {
        reset();
        return false;
      }

      // WheelLog's garbage check for the old checksum-less frames only: on CRC
      // frames byte 22 is a live field, and the check dropped valid frames.
      if (
        !(len > 38 || usingCrc) &&
        ((size == 22 && c != 0x00) ||
          (size == 30 && !(c == 0x00 || c == 0x07)) ||
          (size == 23 && (c & 0xfe) != 0x00))
      ) {
        state = STATE_DONE;
        reset();
        return false;
      }
      frame.add(c);
      if (size == len + 3) {
        state = STATE_DONE;
        reset();
        if (len > 38 || usingCrc) {
          // new format with crc32
          var calc_crc = calculateCRC32(frame, 0, len);
          var provided_crc = UInt32FromBytesBE(frame, len);
          if (calc_crc == provided_crc) {
            usingCrc = true;
            return true;
          } else {
            return false;
          }
        }
        return true;
      }
      // break;
    } else if (state == STATE_LENSEARCH) {
      frame.add(c);
      len = c & 0xff;
      if (len > MAX_FRAME_SIZE - 4) {
        // Implausible length byte -- refuse rather than collect toward a
        // frame size that will never legitimately occur.
        reset();
        return false;
      }
      state = STATE_COLLECTING;
      old2 = old1;
      old1 = c;
      //break;
    } else {
      if (
        c.toNumber() == 92 &&
        old1.toNumber() == 90 &&
        old2.toNumber() == 220
      ) {
        frame = new [0]b;
        frame.add(220);
        frame.add(90);
        frame.add(92);
        state = STATE_LENSEARCH;
      } else if (c.toNumber() == 90 && old1.toNumber() == 220) {
        old2 = old1;
      } else {
        old2 = 0;
      }
      old1 = c;
    }
    return false;
  }
  function reset() {
    old1 = 0;
    old2 = 0;
    state = STATE_UNKNOWN;
  }

  function processFrame(value) {
    // System.println("procFrame: " + value);
    if (value.size() > 35) {
      eucData.voltage =
        value.decodeNumber(Lang.NUMBER_FORMAT_SINT16, {
          :offset => 4,
          :endianness => Lang.ENDIAN_BIG,
        }) / 100.0;
      eucData.speed =
        value
          .decodeNumber(Lang.NUMBER_FORMAT_SINT16, {
            :offset => 6,
            :endianness => Lang.ENDIAN_BIG,
          })
          .abs() / 10.0;
      eucData.Phcurrent =
        value.decodeNumber(Lang.NUMBER_FORMAT_SINT16, {
          :offset => 16,
          :endianness => Lang.ENDIAN_BIG,
        }) / 10.0;
      eucData.tripDistance =
        (((value[8 + 2] & 0xff) << 24) |
          ((value[8 + 3] & 0xff) << 16) |
          ((value[8] & 0xff) << 8) |
          (value[8 + 1] & 0xff)) /
        1000.0;
      eucData.totalDistance =
        (((value[12 + 2] & 0xff) << 24) |
          ((value[12 + 3] & 0xff) << 16) |
          ((value[12] & 0xff) << 8) |
          (value[12 + 1] & 0xff)) /
        1000.0;

      eucData.temperature =
        value.decodeNumber(Lang.NUMBER_FORMAT_SINT16, {
          :offset => 18,
          :endianness => Lang.ENDIAN_BIG,
        }) / 100.0;
      // implement chargeMode/speedAlert/speedTiltback later
      var previousVersion = eucData.version;
      eucData.version = Math.floor(
        value.decodeNumber(Lang.NUMBER_FORMAT_UINT16, {
          :offset => 28,
          :endianness => Lang.ENDIAN_BIG,
        }) / 1000.0
      ).toFloat();
      if (previousVersion != eucData.version && eucData.version > 0) {
        Storage.setValue("profile" + eucData.loadedProfile + "LKVersion", eucData.version);
      }
      // A magnitude, like the other brands (the sign follows travel direction).
      eucData.hPWM =
        value
          .decodeNumber(Lang.NUMBER_FORMAT_SINT16, {
            :offset => 34,
            :endianness => Lang.ENDIAN_BIG,
          })
          .abs() / 100.0;
    }
  }
}

class KingsongDecoder {
  var char;
  var bleDelegate;
  var queue;

  function setBleDelegate(_bleDelegate) {
    bleDelegate = _bleDelegate;
  }

  function getEmptyRequest() {
    return [
      0xaa, 0x55, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      0x00, 0x00, 0x00, 0x00, 0x00, 0x14, 0x5a, 0x5a,
    ]b;
  }

  function isKnownModel(model) {
    return (
      eucData.KSwheels84v.indexOf(model) != -1 ||
      eucData.KSwheels100v.indexOf(model) != -1 ||
      eucData.KSwheels126v.indexOf(model) != -1
    );
  }

  function processFrame(value) {
    if (value.size() >= 20) {
      var a1 = value[0] & 255;
      var a2 = value[1] & 255;
      if (a1 != 170 || a2 != 85) {
        return false;
      }
      if ((value[16] & 255) == 0xa9) {
        // Live data
        var voltage = decode2bytes(value[2], value[3]) / 100.0;
        eucData.voltage = voltage; //wd.setVoltage(voltage);

        eucData.speed = decode2bytes(value[4], value[5]) / 100.0;

        if (
          eucData.model.equals("KS-18L") &&
          eucData.KS18L_scale_toggle == true
        ) {
          eucData.totalDistance =
            (0.83 * decode4bytes(value[6], value[7], value[8], value[9])) /
            1000.0;
        } else {
          eucData.totalDistance =
            decode4bytes(value[6], value[7], value[8], value[9]) / 1000.0;
        }
        //eucData.current = decode2bytes(value[10], value[11]);
        var KScurrent = ((value[11] & 0xff) << 8) | (value[10] & 0xff);
        if (32767 < KScurrent) {
          KScurrent = KScurrent - 65536;
        }
        eucData.current = KScurrent / 100.0;
        // Signed: read unsigned, a board at -5 C (0xFE0C) decoded as 650.36 C.
        var KStemp = decode2bytes(value[12], value[13]);
        if (32767 < KStemp) {
          KStemp = KStemp - 65536;
        }
        eucData.temperature = KStemp / 100.0;

        if ((value[15] & 255) == 224) {
          var mMode = value[14]; // don't know what it is
        }
        return true;
      } else if ((value[16] & 255) == 0xb9) {
        // Distance/Time/Fan Data
        eucData.tripDistance =
          decode4bytes(value[2], value[3], value[4], value[5]) / 1000.0;
        //      eucData.temperature2 = decode2bytes(value[14], value[15]) / 100.0;
      } else if ((value[16] & 255) == 187) {
        // Name and Type data : Don't get why it's so "twisted" but OK ...
        var end;
        var i = 0;
        var advName = "";
        while (i < 14 && value[i + 2] != 0) {
          i++;
        }
        end = i + 2;
        for (i = 2; i < end; i++) {
          advName = advName + value[i].toChar().toString();
        }
        //System.println(advName);
        var model = "";
        var ss = splitstr(advName, "-");
        for (i = 0; i < ss.size() - 1; i++) {
          if (i != 0) {
            model = model + "-";
          }
          model = model + ss[i];
          //System.println("." + model + ".");
        }

        // A noisy reconnect can deliver a truncated name that parses to "KS"
        // or "": keep an already identified model rather than lose its
        // battery curve. An unknown model is still taken the first time.
        if (isKnownModel(model) || !isKnownModel(eucData.model)) {
          eucData.model = model;
        }
      } else if ((value[16] & 255) == 0xf5) {
        //cpu load
        //       eucData.cpuLoad = value[14];
        eucData.hPWM = value[15];
        return false;
      } else if ((value[16] & 255) == 0xf6) {
        // Byte 4 is the battery % + 1, as the official app reads it. Anything
        // outside 1..101 means the wheel isn't reporting one.
        var soc = value[4] & 255;
        eucData.ksWheelSoc = soc >= 1 && soc <= 101 ? soc - 1 : null;
        return false;
      }
    }
    return false;
  }
}

// InMotion V2: wheelBrand 4 (V11 fw1.4, V12 HS/HT/PRO) and 5 (V9, V11Y, V12S,
// V13, V14, P6), the two layouts of the WheelDash watch app, whose decoder this
// follows.
//
// The wheel only sends what it is asked for. A data field has no timer, so the
// requests are paced by the replies: each reply sends the next request, and
// watchdog(), called from compute() about once a second, sends one again when a
// reply was lost.
//
// Garmin delivers only the first 20 bytes of each frame: the BLE MTU is 23 and
// InMotion wheels refuse a larger one (watch app). The checksum is never there,
// and only the first payload bytes are: voltage, current and speed; PWM on the
// V11/V12 layout; total distance in the statistics frame. Temperatures and the
// wheel's battery % are past the cut. That is also why the requests use the
// legacy (WheelLog) frames, flags 0x14, and not the official app's flags 0x16
// ones: their routing pair makes the header 2 bytes longer, which leaves 13
// payload bytes instead of 15. The wheels answer both.
class IMV2Decoder {
  var bleDelegate = null;
  // In the official app's framing, as the Amazfit build and the watch app send
  // them: flags 0x16, the routing pair 02 21 (app to main board), the command,
  // the XOR checksum. Live data (reply 0x84) and statistics (reply 0x91).
  var reqLive = [0xaa, 0xaa, 0x16, 0x03, 0x02, 0x21, 0x04, 0x32]b;
  var reqStats = [0xaa, 0xaa, 0x16, 0x03, 0x02, 0x21, 0x11, 0x27]b;
  // One request in STATS_EVERY asks for the statistics (total distance).
  const STATS_EVERY = 48;
  const REPLY_TIMEOUT_MS = 1000;
  // Header before the payload: AA AA, flags, length, command (0x14 frames),
  // with the routing pair before the command in 0x16 frames: 5 or 7. Set per
  // frame in frameBuffer.
  var payload = 5;
  var requests = 0;
  var awaitingReply = false;
  var requestTime = 0;
  var startDistance = null;

  function setBleDelegate(_bleDelegate) {
    bleDelegate = _bleDelegate;
  }

  // Called once notifications are on (onDescriptorWrite), then on each reply.
  function sendRequest() {
    if (bleDelegate == null) {
      return;
    }
    requests++;
    // Set before the write: if it throws, the watchdog sends it again.
    awaitingReply = true;
    requestTime = System.getTimer();
    bleDelegate.sendInmotionRequest(
      requests % STATS_EVERY == 0 ? reqStats : reqLive
    );
  }

  // Called from compute().
  function watchdog() {
    if (requests == 0 || !awaitingReply || !eucData.paired) {
      return;
    }
    var elapsed = System.getTimer() - requestTime;
    if (elapsed > REPLY_TIMEOUT_MS || elapsed < 0) {
      sendRequest();
    }
  }

  function reset() {
    requests = 0;
    awaitingReply = false;
  }

  // The wheel escapes 0xAA and 0xA5 in the frame body as A5 AA / A5 A5. Left
  // in, an escaped byte shifts every later field one byte along.
  function unescape(frame) {
    var out = new [0]b;
    var size = frame.size();
    for (var i = 0; i < size; i++) {
      if (
        i >= 2 &&
        frame[i] == 0xa5 &&
        i + 1 < size &&
        (frame[i + 1] == 0xaa || frame[i + 1] == 0xa5)
      ) {
        i++;
      }
      out.add(frame[i]);
    }
    return out;
  }

  function s16(frame, offset) {
    return frame.decodeNumber(Lang.NUMBER_FORMAT_SINT16, {
      :offset => payload + offset,
      :endianness => Lang.ENDIAN_LITTLE,
    });
  }

  // V9/V11Y/V12S/V13/V14/P6 layout. eucData.model is the advertised name
  // before its "-" (a V12S calls itself "V12S-..." but is set to wheelBrand 4
  // by riders following the V12 label, as in the watch app).
  function isNarrowLayout() {
    return eucData.wheelBrand == 5 || eucData.model.equals("V12S");
  }

  // _bleDelegate is unused (requests go through the one set by setBleDelegate):
  // it keeps the watch app's signature, which the shared vector tests call.
  function frameBuffer(_bleDelegate, value) {
    var frame = unescape(value);
    var size = frame.size();
    // A frame starts with AA AA, then 14 (legacy) or 16 (official app: the
    // routing pair, then the command; only the main board's replies, 21 02,
    // carry these layouts). Anything else (the rest of a frame some wheels
    // send in more notifications, a battery pack's reply) is not decoded.
    if (size < 7 || frame[0] != 0xaa || frame[1] != 0xaa) {
      return;
    }
    if (frame[2] == 0x14) {
      payload = 5;
    } else if (frame[2] == 0x16 && frame[4] == 0x21 && frame[5] == 0x02) {
      payload = 7;
    } else {
      return;
    }
    var command = frame[payload - 1];
    if (command == 0x84 && size >= payload + 10) {
      eucData.voltage =
        frame
          .decodeNumber(Lang.NUMBER_FORMAT_UINT16, {
            :offset => payload,
            :endianness => Lang.ENDIAN_LITTLE,
          })
          .toFloat() / 100.0;
      eucData.current = s16(frame, 2) / 100.0;
      // 0.01 km/h in a signed 16-bit value: up to 327.67 km/h. No cap, a
      // V13/V14 goes past 100 km/h (the header and command are checked above).
      eucData.speed = s16(frame, isNarrowLayout() ? 8 : 4).abs() / 100.0;
      // V11/V12: PWM at payload 8. Past the cut on the narrow layout (14).
      if (!isNarrowLayout()) {
        var pwm = s16(frame, 8).abs() / 100.0;
        if (pwm < 100.0) {
          eucData.hPWM = pwm;
        }
      }
    } else if (command == 0x91 && size >= payload + 4) {
      eucData.totalDistance =
        frame.decodeNumber(Lang.NUMBER_FORMAT_UINT32, {
          :offset => payload,
          :endianness => Lang.ENDIAN_LITTLE,
        }) / 100.0;
      if (startDistance == null) {
        startDistance = eucData.totalDistance;
      }
      eucData.tripDistance = eucData.totalDistance - startDistance;
    }
    if (awaitingReply) {
      awaitingReply = false;
      sendRequest();
    }
  }
}
