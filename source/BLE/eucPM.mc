using Toybox.BluetoothLowEnergy as Ble;
using Toybox.System as Sys;

module eucPM {
  var EUC_SERVICE = Ble.longToUuid(0x0000ffe000001000l, 0x800000805f9b34fbl);
  var EUC_CHAR = Ble.longToUuid(0x0000ffe100001000l, 0x800000805f9b34fbl);
  // Write characteristic, InMotion only (the others write to EUC_CHAR).
  var EUC_CHAR_W = null;
  // Only used to identify Kingsong wheels that advertise FFF0 instead of FFE0 (S18 Pro, older KS).
  var KS_ADV_SERVICE = Ble.longToUuid(0x0000fff000001000l, 0x800000805f9b34fbl);

  function isInmotion() {
    return eucData.wheelBrand == 4 || eucData.wheelBrand == 5;
  }

  // Called once the wheel brand is known. InMotion V2 wheels use the Nordic
  // UART service: notifications on 6e400003, requests written to 6e400002.
  function registerProfiles() {
    var profile;
    if (isInmotion()) {
      EUC_SERVICE = Ble.longToUuid(0x6e400001b5a3f393l, 0xe0a9e50e24dcca9el);
      EUC_CHAR = Ble.longToUuid(0x6e400003b5a3f393l, 0xe0a9e50e24dcca9el);
      EUC_CHAR_W = Ble.longToUuid(0x6e400002b5a3f393l, 0xe0a9e50e24dcca9el);
      profile = {
        :uuid => EUC_SERVICE,
        :characteristics => [
          { :uuid => EUC_CHAR, :descriptors => [Ble.cccdUuid()] },
          { :uuid => EUC_CHAR_W },
        ],
      };
    } else {
      profile = {
        :uuid => EUC_SERVICE,
        :characteristics => [
          { :uuid => EUC_CHAR, :descriptors => [Ble.cccdUuid()] },
        ],
      };
    }
    try {
      Ble.registerProfile(profile);
    } catch (e) {
      Sys.println("e=" + e.getErrorMessage());
    }
  }
}
