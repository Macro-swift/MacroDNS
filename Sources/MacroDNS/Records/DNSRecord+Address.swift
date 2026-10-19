//
//  DNSRecord+Address.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

@_exported import struct NIODNS.DNSRecord

public extension DNSRecord {

  /// The address of an `A` or `AAAA` record in presentation format, e.g.
  /// `192.0.2.1` or `2001:db8::1`, `nil` for other types.
  @inlinable var address : String? {
    switch data {
      case .a(let address), .aaaa(let address) : address
      default                                  : nil
    }
  }
}
