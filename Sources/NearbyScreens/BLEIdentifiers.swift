//
//  BLEIdentifiers.swift
//  AsyncCoreBluetoothExample
//
//  Created by Sam Meech-Ward on 2025-03-09.
//

import AsyncCoreBluetooth
import CoreBluetooth

enum BLEIdentifiers {
  static let name = "NimBLE_GATT"
  /// Service UUIDs
  enum Service {
    /// Heart Rate Service (0x180D)
    static let heartRate = BluetoothUUID(assignedNumber: 0x180D)

    /// Automation IO Service (0x1815)
    static let automationIO = BluetoothUUID(assignedNumber: 0x1815)
  }

  /// Characteristic UUIDs
  enum Characteristic {
    /// Heart Rate Measurement Characteristic (0x2A37)
    static let heartRateMeasurement = BluetoothUUID(assignedNumber: 0x2A37)

    /// LED Control Characteristic
    static let ledControl = BluetoothUUID(CBUUID(string: "00001525-1212-EFDE-1523-785FEABCD123"))
  }
}
