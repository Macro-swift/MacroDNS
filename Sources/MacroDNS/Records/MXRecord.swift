//
//  MXRecord.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import struct NIODNS.DNSRecord

extension DNSModule {

  /// A mail exchange record as provided by ``DNSModule/resolveMX(on:_:yield:)``
  public struct MXRecord: Hashable, Sendable {

    /// The preference, lower values are tried first, e.g. `10` for the
    /// primary and `20` for the backup server.
    public var priority : Int

    /// The host name of the mail server, e.g. `mail.zeezide.de`.
    public var exchange : String

    @inlinable public init(priority: Int, exchange: String) {
      self.priority = priority
      self.exchange = exchange
    }

    init?(_ data: DNSRecord.Data) {
      guard case .mx(let preference, let exchange) = data else { return nil }
      self.init(priority: Int(preference), exchange: exchange)
    }
  }
}
