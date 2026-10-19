//
//  CAARecord.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import struct NIODNS.DNSRecord

extension DNSModule {

  /**
   * A certification authority authorization record as returned by
   * ``DNSModule/resolveCAA(on:_:yield:)``.
   *
   * Zone file line: `zeezide.de. CAA 0 issue "letsencrypt.org"`
   * => `CAARecord(critical: 0, tag: "issue", value: "letsencrypt.org")`.
   */
  public struct CAARecord: Hashable, Sendable {

    /// The flags byte, usually `0`. `128` when the issuer critical bit is
    /// set: a CA that does not understand the ``tag`` must then refuse to
    /// issue.
    public var critical : Int

    /// The property: `issue` (which CA may issue certificates), `issuewild`
    /// (same for wildcard certificates) or `iodef` (where to report
    /// violations).
    public var tag      : String

    /// The value of the property, e.g. `letsencrypt.org`, `;` (no CA at
    /// all) or `mailto:security@zeezide.de` for `iodef`.
    public var value    : String

    @inlinable
    public init(critical: Int, tag: String, value: String) {
      self.critical = critical
      self.tag      = tag
      self.value    = value
    }

    init?(_ data: DNSRecord.Data) {
      guard case .caa(let flags, let tag, let value) = data else { return nil }
      self.init(critical: Int(flags), tag: tag, value: value)
    }
  }
}
