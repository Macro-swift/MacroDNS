//
//  SOARecord.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import struct NIODNS.DNSRecord

public extension DNSModule {

  /**
   * A start of authority record as returned by
   * ``DNSModule/resolveSOA(on:_:yield:)``.
   *
   * A typical record:
   * ```
   * nsname     ns1.zeezide.de
   * hostmaster hostmaster.zeezide.de  (the mailbox hostmaster@zeezide.de)
   * serial     2026101701             (often a date plus a counter)
   * refresh    7200                   (secs)
   * retry      3600                   (secs)
   * expire     1209600                (secs)
   * minttl     300                    (secs)
   * ```
   */
  typealias SOARecord = DNSRecord.Data.SOA
}

public extension DNSModule.SOARecord {

  /// The primary name server of the zone (`mname`), e.g. `ns1.zeezide.de`.
  @inlinable var nsname     : String { mname }

  /// The mailbox of the zone administrator (`rname`), w/ the `@` replaced
  /// by a `.`: `hostmaster.zeezide.de` stands for `hostmaster@zeezide.de`.
  @inlinable var hostmaster : String { rname }

  /// How long negative answers (`NXDOMAIN`) may be cached, in seconds
  /// (`minimum`), e.g. `300`.
  @inlinable var minttl     : Int    { Int(minimum) }

  internal init?(_ data: DNSRecord.Data) {
    guard case .soa(let soa) = data else { return nil }
    self = soa
  }
}
