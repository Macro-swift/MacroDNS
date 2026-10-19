//
//  SRVRecord.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import struct NIODNS.DNSRecord

extension DNSModule {

  /**
   * A service record as returned by ``DNSModule/resolveSRV(on:_:yield:)``.
   *
   * Things like `_imaps._tcp.zeezide.de` or `_sip._udp.zeezide.de`.
   */
  public struct SRVRecord: Hashable, Sendable {

    /// Lower values are tried first, e.g. `10` for the main and `20` for the
    /// fallback server.
    public var priority : Int

    /// Distributes the load among records of the same ``priority``, e.g.
    /// `60` and `40` for a 60/40 split, `0` if there is just one.
    public var weight   : Int

    /// The port of the service, e.g. `993` for `_imaps._tcp`.
    public var port     : Int

    /// The host providing the service (the `target`), e.g. `imap.zeezide.de`.
    /// Single `.` => service is not available.
    public var name     : String

    @inlinable
    public init(priority: Int, weight: Int, port: Int, name: String) {
      self.priority = priority
      self.weight   = weight
      self.port     = port
      self.name     = name
    }

    init?(_ data: DNSRecord.Data) {
      guard case .srv(let priority, let weight, let port, let target) = data
      else { return nil }
      self.init(priority: Int(priority), weight: Int(weight),
                port: Int(port), name: target)
    }
  }
}
