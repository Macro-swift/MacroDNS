//
//  DNSRecord+Shortcuts.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import struct NIODNS.DNSRecord

public extension DNSRecord.Data {

  /// E.g. `.mx(10, "mail.zeezide.de")`.
  @inlinable static func mx(_ preference: UInt16, _ exchange: String) -> Self {
    .mx(preference: preference, exchange: exchange)
  }

  /// E.g. `.mx("mail.zeezide.de")`, w/ the usual preference of 10.
  @inlinable static func mx(_ exchange: String) -> Self { .mx(10, exchange) }

  /// E.g. `.srv(10, 5, 5060, "sip.zeezide.de")`.
  @inlinable
  static func srv(_ priority : UInt16, _ weight: UInt16, _ port: UInt16,
                  _   target : String) -> Self
  {
    .srv(priority: priority, weight: weight, port: port, target: target)
  }

  /// E.g. `.caa(0, "issue", "letsencrypt.org")`.
  @inlinable
  static func caa(_ flags: UInt8, _ tag: String, _ value: String) -> Self {
    .caa(flags: flags, tag: tag, value: value)
  }

  /// E.g. `.caa("issue", "letsencrypt.org")`, w/ the usual flags of 0.
  @inlinable static func caa(_ tag: String, _ value: String) -> Self {
    .caa(0, tag, value)
  }

  /// E.g. `.txt("v=spf1 mx -all")`.
  @inlinable static func txt(_ strings: String...) -> Self { .txt(strings) }
}
