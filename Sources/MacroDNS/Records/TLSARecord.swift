//
//  TLSARecord.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import struct MacroCore.Buffer
import struct NIODNS.DNSRecord

extension DNSModule {

  /**
   * A TLS certificate association (DANE) as returned by
   * ``DNSModule/resolveTLSA(on:_:yield:)``.
   *
   * The records live under a port and protocol prefix. Cert for SMTP sample:
   * ```
   * _25._tcp.mail.zeezide.de. TLSA 3 1 1
   *   8a6c1f0e9b2d4c7e5f3a1b0d2e4f6a8c9b7d5e3f1a2c4e6b8d0f2a4c6e8b0d1f
   * ```
   * `dns.resolveTLSA("_25._tcp.mail.zeezide.de")` returns it as:
   * ```
   * certUsage 3                    (DANE-EE: trust this certificate itself)
   * selector  1                    (identified by its public key)
   * match     1                    (which is hashed w/ SHA-256)
   * data      8a6c1f0e...6e8b0d1f  (the 32 hash bytes, as a Buffer)
   * ```
   * A client checks the record against the certificate the server presents,
   * `data.hexEncodedString()` gives the hash in the zone file form.
   */
  public struct TLSARecord: Hashable, Sendable {

    /// How the certificate is to be matched: `0` (PKIX-TA, a CA constraint),
    /// `1` (PKIX-EE, service certificate constraint), `2` (DANE-TA, a trust
    /// anchor assertion) or `3` (DANE-EE, the certificate itself, the common
    /// case).
    public var certUsage : Int

    /// Which part of the certificate is matched: `0` the full certificate,
    /// `1` just the public key (`SubjectPublicKeyInfo`, the common case).
    public var selector  : Int

    /// How ``data`` is compared: `0` it is the full selected content,
    /// `1` its SHA-256 (the common case), `2` its SHA-512.
    public var match     : Int

    /// The certificate association data, e.g. 32 bytes for a SHA-256 hash
    /// (``match`` `1`), 64 for SHA-512.
    public var data      : Buffer

    @inlinable
    public init(certUsage: Int, selector: Int, match: Int, data: Buffer) {
      self.certUsage = certUsage
      self.selector  = selector
      self.match     = match
      self.data      = data
    }

    init?(_ data: DNSRecord.Data) {
      guard case .tlsa(let u, let s, let mt, let b) = data else { return nil }
      self.init(certUsage : Int(u), selector: Int(s), match: Int(mt),
                data      : Buffer(b))
    }
  }
}
