//
//  Resolver+Async.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import struct NIODNS.DNSRecord

public extension Resolver {

  /**
   * Resolves the IPv4 addresses (`A` records) of a host name.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let addresses = try await resolver.resolve4("zeezide.de")
   * // [ "192.0.2.1", "192.0.2.2" ]
   * ```
   *
   * - Parameters:
   *   - hostname: Hostname (e.g. `zeezide.de`).
   * - Returns:    The addresses.
   * - Throws:     ``DNSError``.
   */
  @inlinable func resolve4(_ hostname: String) async throws -> [ String ] {
    try await asyncValue { resolve4(hostname, yield: $0) }
  }

  /**
   * Resolves the IPv6 addresses (`AAAA` records) of a host name.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let addresses = try await resolver.resolve6("zeezide.de")
   * // [ "2001:db8::1" ]
   * ```
   *
   * - Parameters:
   *   - hostname: Hostname (e.g. `zeezide.de`).
   * - Returns:    The addresses.
   * - Throws:     ``DNSError``.
   */
  @inlinable func resolve6(_ hostname: String) async throws -> [ String ] {
    try await asyncValue { resolve6(hostname, yield: $0) }
  }

  /**
   * Resolves the canonical name (`CNAME` records) of a host name, i.e. the
   * name an alias points to.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let names = try await resolver.resolveCNAME("www.zeezide.de")
   * // [ "zeezide.de" ]
   * ```
   *
   * - Parameters:
   *   - hostname: Alias (e.g. `www.zeezide.de`).
   * - Returns:    The canonical names.
   * - Throws:     ``DNSError``.
   */
  @inlinable func resolveCNAME(_ hostname: String) async throws -> [ String ] {
    try await asyncValue { resolveCNAME(hostname, yield: $0) }
  }

  /**
   * Resolves the name servers (`NS` records) of a domain.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let servers = try await resolver.resolveNS("zeezide.de")
   * // [ "ns1.zeezide.de", "ns2.zeezide.de" ]
   * ```
   *
   * - Parameters:
   *   - hostname: Domain (e.g. `zeezide.de`).
   * - Returns:    The host names of the name servers.
   * - Throws:     ``DNSError``.
   */
  @inlinable func resolveNS(_ hostname: String) async throws -> [ String ] {
    try await asyncValue { resolveNS(hostname, yield: $0) }
  }

  /**
   * Resolves the pointer records (`PTR`) of a name in the reverse form, see
   * ``reverse(_:)`` to start from an IP address.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let names = try await resolver.resolvePTR("1.2.0.192.in-addr.arpa")
   * // [ "mail.zeezide.de" ]
   * ```
   *
   * - Parameters:
   *   - hostname: Name (e.g. `1.2.0.192.in-addr.arpa`).
   * - Returns:    The names the pointers point to.
   * - Throws:     ``DNSError``.
   */
  @inlinable func resolvePTR(_ hostname: String) async throws -> [ String ] {
    try await asyncValue { resolvePTR(hostname, yield: $0) }
  }

  /**
   * Resolves the mail exchange records (`MX`) of a domain, i.e. the servers
   * accepting mail for it.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let records  = try await resolver.resolveMX("zeezide.de")
   * let exchange = records.min { $0.priority < $1.priority }?.exchange
   * // "mail.zeezide.de"
   * ```
   *
   * - Parameters:
   *   - hostname: Domain (e.g. `zeezide.de`).
   * - Returns:    The ``DNSModule/MXRecord``s.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func resolveMX(_ hostname: String) async throws -> [ DNSModule.MXRecord ] {
    try await asyncValue { resolveMX(hostname, yield: $0) }
  }

  /**
   * Resolves the text records (`TXT`) of a name.
   *
   * This is delivered as an array of strings (255 bytes max). This array is
   * meaningful for some entries, while for others (DKIM/SPF etc) it is used
   * to assemble a larger string. In the latter case, just `.joined()` them.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let records = try await resolver.resolveTXT("_dmarc.zeezide.de")
   * let dmarc   = records.map { $0.joined() }.first
   * // "v=DMARC1; p=reject; rua=mailto:dmarc@zeezide.de"
   * ```
   *
   * - Parameters:
   *   - hostname: Name (e.g. `zeezide.de` or `_dmarc.zeezide.de`).
   * - Returns:    The records, each as its chunks.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func resolveTXT(_ hostname: String) async throws -> [ [ String ] ] {
    try await asyncValue { resolveTXT(hostname, yield: $0) }
  }

  /**
   * Resolves the start of authority record (`SOA`) of a domain.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let soa = try await resolver.resolveSOA("zeezide.de")
   * console.log(soa.nsname, soa.serial) // ns1.zeezide.de 2026101701
   * ```
   *
   * - Parameters:
   *   - hostname: Domain (e.g. `zeezide.de`).
   * - Returns:    The ``DNSModule/SOARecord``.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func resolveSOA(_ hostname: String) async throws -> DNSModule.SOARecord {
    try await asyncValue { resolveSOA(hostname, yield: $0) }
  }

  /**
   * Resolves the service records (`SRV`) of a name, which say which host
   * and port provide a service.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let records = try await resolver.resolveSRV("_imaps._tcp.zeezide.de")
   * if let srv = records.min(by: { $0.priority < $1.priority }) {
   *   connect(to: srv.name, port: srv.port) // imap.zeezide.de, 993
   * }
   * ```
   *
   * - Parameters:
   *   - hostname: `_service._proto.domain` (e.g. `_imaps._tcp.zeezide.de`).
   * - Returns:    The ``DNSModule/SRVRecord``s.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func resolveSRV(_ hostname: String) async throws -> [ DNSModule.SRVRecord ] {
    try await asyncValue { resolveSRV(hostname, yield: $0) }
  }

  /**
   * Resolves the certification authority authorization records (`CAA`) of a
   * domain, which list the CAs allowed to issue certificates for it.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let records = try await resolver.resolveCAA("zeezide.de")
   * let issuers = records.filter { $0.tag == "issue" }.map { $0.value }
   * // [ "letsencrypt.org" ]
   * ```
   *
   * - Parameters:
   *   - hostname: Domain (e.g. `zeezide.de`).
   * - Returns:    The ``DNSModule/CAARecord``s.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func resolveCAA(_ hostname: String) async throws -> [ DNSModule.CAARecord ] {
    try await asyncValue { resolveCAA(hostname, yield: $0) }
  }

  /**
   * Resolves the naming authority pointer records (`NAPTR`) of a name, used
   * by SIP and ENUM to find the name or URI to try.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let records = try await resolver.resolveNAPTR("zeezide.de")
   * let sip     = records.first { $0.service == "SIP+D2U" }?.replacement
   * // "_sip._udp.zeezide.de"
   * ```
   *
   * - Parameters:
   *   - hostname: Domain or ENUM name (e.g. `zeezide.de`,
   *               `7.6.5.4.3.2.1.0.3.9.4.e164.arpa`).
   * - Returns:    The ``DNSModule/NAPTRRecord``s.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func resolveNAPTR(_ hostname:String) async throws -> [DNSModule.NAPTRRecord] {
    try await asyncValue { resolveNAPTR(hostname, yield: $0) }
  }

  /**
   * Resolves the TLS certificate associations (`TLSA` records, DANE) of a
   * service, which pin the certificate the service has to present.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let records = try await resolver.resolveTLSA("_25._tcp.mail.zeezide.de")
   * let pins    = records.map { $0.data.hexEncodedString() }
   * // [ "8a6c1f0e9b2d...6e8b0d1f" ]
   * ```
   *
   * - Parameters:
   *   - hostname: `_port._proto.host` (e.g. `_25._tcp.mail.zeezide.de`).
   * - Returns:    The ``DNSModule/TLSARecord``s.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func resolveTLSA(_ hostname: String) async throws -> [DNSModule.TLSARecord] {
    try await asyncValue { resolveTLSA(hostname, yield: $0) }
  }

  /**
   * Asks for all records of a name (an `ANY` query). Many public servers
   * answer this w/ a minimal reply only, so limited usefulness.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let records = try await resolver.resolveAny("zeezide.de")
   * let byKind  = Dictionary(grouping: records) { $0.kind }
   * console.log("has MX:", byKind[.mx] != nil)
   * ```
   *
   * - Parameters:
   *   - hostname: Name (e.g. `zeezide.de`).
   * - Returns:    The records.
   * - Throws:     ``DNSError``.
   */
  @inlinable func resolveAny(_ hostname: String) async throws -> [ DNSRecord ] {
    try await asyncValue { resolveAny(hostname, yield: $0) }
  }

  /**
   * Returns the full records of the given type.
   *
   * The ``resolve4(_:)`` etc only return the value, no ttl etc.
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let records = try await resolver.resolve("zeezide.de", .a)
   * let expiry  = records.map { $0.ttl }.min() ?? 0 // 300 seconds
   * ```
   *
   * - Parameters:
   *   - hostname:   Name (e.g. `zeezide.de`).
   *   - recordType: Record type (e.g. `.mx`), defaults to `.a`.
   * - Returns:      The records of the type.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func resolve(_ hostname: String, _ recordType: DNSRecord.Kind = .a)
         async throws -> [ DNSRecord ]
  {
    try await asyncValue { resolve(hostname, recordType, yield: $0) }
  }

  /**
   * Finds the host names of an IPv4 or IPv6 address (a reverse lookup).
   *
   * Note: Hops threads (query on eventloop, result on the async pool).
   *
   * ```swift
   * let names = try await resolver.reverse("192.0.2.1")
   * // [ "mail.zeezide.de" ]
   * ```
   *
   * - Parameters:
   *   - ip:    IP address (e.g. `192.0.2.1` or `2001:db8::1`).
   * - Returns: The host names.
   * - Throws:  ``DNSError``.
   */
  @inlinable
  func reverse(_ ip: String) async throws -> [ String ] {
    try await asyncValue { reverse(ip, yield: $0) }
  }
}
