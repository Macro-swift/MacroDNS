//
//  NAPTRRecord.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import struct NIODNS.DNSRecord

public extension DNSModule {

  /**
   * A naming authority pointer record as returned by
   * ``DNSModule/resolveNAPTR(on:_:yield:)``. Mostly used for SIP and ENUM.
   *
   * A typical SIP record:
   * ```
   * order       100                    (lower first)
   * preference  10                     (lower first, among the same order)
   * flags       "s"                    (next step is an SRV lookup)
   * service     "SIP+D2U"              (SIP over UDP)
   * regexp      ""                     (no rewrite)
   * replacement "_sip._udp.zeezide.de" (the name to look up next)
   * ```
   * An ENUM record rewrites the number instead:
   * `flags "u"`, `service "E2U+sip"`,
   * `regexp "!^.*$!sip:info@zeezide.de!"`, empty `replacement`.
   */
  typealias NAPTRRecord = DNSRecord.Data.NAPTR
}

public extension DNSModule.NAPTRRecord {

  /// The service parameters (`services`), e.g. `SIP+D2U` (SIP over UDP),
  /// `SIP+D2T` (TCP), `SIPS+D2T` (TLS) or `E2U+sip` for ENUM.
  @inlinable var service : String { services }
  
  internal init?(_ data: DNSRecord.Data) {
    guard case .naptr(let naptr) = data else { return nil }
    self = naptr
  }
}
