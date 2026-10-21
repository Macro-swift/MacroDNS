//
//  DNSModule.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import protocol NIOCore.EventLoop
import struct   NIODNS.DNSRecord
import let      MacroCore.console


/// The Macro `dns` module.
public let dns = DNSModule()

/**
 * A Macro `dns` module.
 *
 * ```swift
 * dns.resolveMX("zeezide.de") { error, records in
 *   console.log("MX:", records ?? [])
 * }
 * ```
 *
 * The `resolve*` functions and ``reverse(on:_:yield:)`` are DNS queries sent by
 * Macro's own resolver (see ``Resolver``).
 * ``lookup(on:_:_:yield:)-(_,_,AddressFamily,_)`` asks the OS.
 */
public struct DNSModule: Sendable {

  public static let defaultResolver = MacroDNS.Resolver()

  @inlinable public init() {}

  @inlinable
  public var defaultResolver : MacroDNS.Resolver { Self.defaultResolver }

  /**
   * Creates a new resolver.
   *
   * ```swift
   * let resolver = dns.Resolver(options: .init(timeout: 5000, tries: 2))
   * try resolver.setServers([ "9.9.9.9" ]) // set the list to use.
   * resolver.resolve4("zeezide.de") { error, addresses in
   *   console.log("IPv4:", addresses ?? []) // [ "192.0.2.1" ]
   * }
   * ```
   *
   * - Parameters:
   *   - options: ``Resolver/Options`` (timeout, tries).
   * - Returns:   A resolver based on resolv.conf by default.
   */
  @inlinable
  public func Resolver(options: MacroDNS.Resolver.Options = .init())
              -> MacroDNS.Resolver
  {
    MacroDNS.Resolver(options: options)
  }
}

public extension DNSModule { // MARK: - Servers

  /**
   * The module-global name servers (default to `/etc/resolv.conf`).
   *
   * ```swift
   * console.log(dns.getServers()) // [ "192.168.1.1", "[fd00::1]:5353" ]
   * ```
   *
   * - Returns: The ips/ports of the servers.
   */
  @inlinable func getServers() -> [ String ] { defaultResolver.getServers() }

  /**
   * Sets a new list of name servers.
   *
   * ```swift
   * try dns.setServers([ "9.9.9.9", "[2620:fe::fe]:53" ])
   * ```
   *
   * - Parameters:
   *   - servers: IP addresses, optionally w/ a port (e.g. `1.1.1.1:5353`,
   *              `[2606:4700::1111]:5353`). No hostnames.
   * - Throws:    ``DNSError``
   */
  @inlinable func setServers(_ servers: [ String ]) throws {
    try defaultResolver.setServers(servers)
  }

  /**
   * Convenience property to access ``getServers()`` and ``setServers(_:)``.
   *
   * Just logs invalid input instead of raising.
   *
   * ```swift
   * dns.servers = [ "127.0.0.1:5333" ]
   * ```
   */
  @inlinable var servers : [ String ] {
    set {
      do    { try setServers(newValue) }
      catch { console.error("Failed to set DNS servers:", error) }
    }
    get { getServers() }
  }
}

public extension DNSModule { // MARK: - Queries

  /**
   * Resolves the IPv4 addresses (`A` records) of a host name.
   *
   * ```swift
   * dns.resolve4("zeezide.de") { error, addresses in
   *   console.log("IPv4:", addresses ?? []) // [ "192.0.2.1", "192.0.2.2" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Hostname (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the addresses.
   */
  @inlinable
  func resolve4(on eventLoop : EventLoop? = nil, _ hostname: String,
                yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    defaultResolver.resolve4(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the IPv6 addresses (`AAAA` records) of a host name.
   *
   * ```swift
   * dns.resolve6("zeezide.de") { error, addresses in
   *   console.log("IPv6:", addresses ?? []) // [ "2001:db8::1" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Hostname (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the addresses.
   */
  @inlinable
  func resolve6(on eventLoop : EventLoop? = nil, _ hostname: String,
                yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    defaultResolver.resolve6(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the canonical name (`CNAME` records) of a host name, i.e. the
   * name an alias points to.
   *
   * ```swift
   * dns.resolveCNAME("www.zeezide.de") { error, names in
   *   console.log("alias of:", names ?? []) // [ "zeezide.de" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Alias (e.g. `www.zeezide.de`).
   *   - yield:     ``DNSError`` (``DNSError/Code/NODATA`` if not an alias) or
   *                the canonical names.
   */
  @inlinable
  func resolveCNAME(on eventLoop : EventLoop? = nil, _ hostname: String,
                    yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    defaultResolver.resolveCNAME(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the name servers (`NS` records) of a domain.
   *
   * ```swift
   * dns.resolveNS("zeezide.de") { error, servers in
   *   console.log("NS:", servers ?? []) // [ "ns1.zeezide.de", "ns2..." ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Domain (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the hostnames of the name servers.
   */
  @inlinable
  func resolveNS(on eventLoop : EventLoop? = nil, _ hostname: String,
                 yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    defaultResolver.resolveNS(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the pointer records (`PTR`) of a name. The name has to be in
   * the reverse form already, ``reverse(on:_:yield:)`` builds it from an IP
   * address.
   *
   * ```swift
   * dns.resolvePTR("1.2.0.192.in-addr.arpa") { error, names in
   *   console.log("host:", names ?? []) // [ "mail.zeezide.de" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Name (e.g. `1.2.0.192.in-addr.arpa`).
   *   - yield:     ``DNSError`` or the names pointed to.
   */
  @inlinable
  func resolvePTR(on eventLoop : EventLoop? = nil, _ hostname: String,
                  yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    defaultResolver.resolvePTR(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the mail exchange records (`MX`) of a domain, i.e. the servers
   * accepting mail for it.
   *
   * ```swift
   * dns.resolveMX("zeezide.de") { error, records in
   *   // Deliver to the exchange w/ the lowest priority first.
   *   let sorted = (records ?? []).sorted { $0.priority < $1.priority }
   *   console.log("MX:", sorted.map { $0.exchange }) // [ "mail.zeezide.de" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Domain (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the ``MXRecord``s (in server order).
   */
  @inlinable
  func resolveMX(on eventLoop : EventLoop? = nil, _ hostname: String,
                 yield        : @escaping ( DNSError?, [ MXRecord ]? ) -> Void)
  {
    defaultResolver.resolveMX(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the text records (`TXT`) of a name.
   *
   * This is delivered as an array of strings (255 bytes max). This array is
   * meaningful for some entries, while for others (DKIM/SPF etc) it is used
   * to assemble a larger string. In the latter case, just `.joined()` them.
   *
   * ```swift
   * dns.resolveTXT("zeezide.de") { error, records in
   *   let values = (records ?? []).map { $0.joined() }
   *   if let spf = values.first(where: { $0.hasPrefix("v=spf1") }) {
   *     console.log("SPF:", spf) // v=spf1 mx -all
   *   }
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Name (e.g. `zeezide.de` or `_dmarc.zeezide.de`).
   *   - yield:     ``DNSError`` or the records (each as its chunks).
   */
  @inlinable
  func resolveTXT(on eventLoop: EventLoop? = nil, _ hostname: String,
                  yield: @escaping ( DNSError?, [ [ String ] ]? ) -> Void)
  {
    defaultResolver.resolveTXT(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the start of authority record (`SOA`) of a domain, which names
   * the primary name server and the zone administrator and carries the zone
   * serial.
   *
   * ```swift
   * dns.resolveSOA("zeezide.de") { error, soa in
   *   guard let soa else { return }
   *   console.log("primary:", soa.nsname, "serial:", soa.serial)
   *   // primary: ns1.zeezide.de serial: 2026101701
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Domain (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the ``SOARecord``.
   */
  @inlinable
  func resolveSOA(on eventLoop: EventLoop? = nil, _ hostname: String,
                  yield       : @escaping ( DNSError?, SOARecord? ) -> Void)
  {
    defaultResolver.resolveSOA(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the service records (`SRV`) of a name, which say which host
   * and port provide a service.
   *
   * ```swift
   * dns.resolveSRV("_imaps._tcp.zeezide.de") { error, records in
   *   if let srv = records?.min(by: { $0.priority < $1.priority }) {
   *     console.log("connect to", srv.name, "port", srv.port)
   *     // connect to imap.zeezide.de port 993
   *   }
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  `_service._proto.domain` (e.g. `_imaps._tcp.zeezide.de`).
   *   - yield:     ``DNSError`` or the ``SRVRecord``s.
   */
  @inlinable
  func resolveSRV(on eventLoop: EventLoop? = nil, _ hostname: String,
                  yield       : @escaping ( DNSError?, [ SRVRecord ]? ) -> Void)
  {
    defaultResolver.resolveSRV(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the certification authority authorization records (`CAA`) of a
   * domain, which list the CAs allowed to issue certificates for it.
   *
   * ```swift
   * dns.resolveCAA("zeezide.de") { error, records in
   *   let issuers = (records ?? []).filter { $0.tag == "issue" }
   *   console.log("CAs:", issuers.map { $0.value }) // [ "letsencrypt.org" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Domain (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` (``DNSError/Code/NODATA`` if there are none,
   *                which allows any CA) or the ``CAARecord``s.
   */
  @inlinable
  func resolveCAA(on eventLoop: EventLoop? = nil, _ hostname: String,
                  yield: @escaping ( DNSError?, [ CAARecord ]? ) -> Void)
  {
    defaultResolver.resolveCAA(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the naming authority pointer records (`NAPTR`) of a name, used
   * by SIP and ENUM to find the name or URI to try.
   *
   * ```swift
   * dns.resolveNAPTR("zeezide.de") { error, records in
   *   let sip = (records ?? []).filter { $0.service.hasPrefix("SIP") }
   *   console.log("SIP via:", sip.map { $0.replacement })
   *   // SIP via: [ "_sip._udp.zeezide.de" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Domain or ENUM name (e.g. `zeezide.de`)
   *   - yield:     ``DNSError`` or the ``NAPTRRecord``s.
   */
  @inlinable
  func resolveNAPTR(on eventLoop: EventLoop? = nil, _ hostname: String,
                    yield: @escaping ( DNSError?, [ NAPTRRecord ]? ) -> Void)
  {
    defaultResolver.resolveNAPTR(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Resolves the TLS certificate associations (`TLSA` records, DANE) of a
   * service, which pin the certificate the service has to present.
   *
   * ```swift
   * dns.resolveTLSA("_25._tcp.mail.zeezide.de") { error, records in
   *   for tlsa in records ?? [] {
   *     console.log(tlsa.certUsage, tlsa.selector, tlsa.match,
   *                 tlsa.data.hexEncodedString()) // 3 1 1 8a6c1f0e...
   *   }
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  `_port._proto.host` (e.g. `_25._tcp.mail.zeezide.de`).
   *   - yield:     ``DNSError`` or the ``TLSARecord``s.
   */
  @inlinable
  func resolveTLSA(on eventLoop: EventLoop? = nil, _ hostname: String,
                   yield: @escaping ( DNSError?, [ TLSARecord ]? ) -> Void)
  {
    defaultResolver.resolveTLSA(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Asks for all records of a name (an `ANY` query). Many public servers
   * answer this w/ a minimal reply only, so limited usefulness.
   *
   * ```swift
   * dns.resolveAny("zeezide.de") { error, records in
   *   for record in records ?? [] {
   *     console.log(record.kind, record.ttl, record.data)
   *   }
   *   // a 300 a("192.0.2.1")
   *   // mx 300 mx(preference: 10, exchange: "mail.zeezide.de")
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Name (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the records.
   */
  @inlinable
  func resolveAny(on eventLoop: EventLoop? = nil, _ hostname: String,
                  yield       : @escaping ( DNSError?, [ DNSRecord ]? ) -> Void)
  {
    defaultResolver.resolveAny(on: eventLoop, hostname, yield: yield)
  }

  /**
   * Returns the full records of the given type.
   *
   * The ``resolve4(on:_:yield:)`` etc only return the value, no ttl etc.
   *
   * ```swift
   * dns.resolve("zeezide.de", .a) { error, records in
   *   for record in records ?? [] {
   *     console.log(record.address ?? "-", "valid for \(record.ttl)s")
   *     // 192.0.2.1 valid for 300s
   *   }
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop:  EventLoop.
   *   - hostname:   Name (e.g. `zeezide.de`).
   *   - recordType: Record type (e.g. `.mx`), defaults to `.a`.
   *   - yield:      ``DNSError`` or the records of the type.
   */
  @inlinable
  func resolve(on eventLoop : EventLoop?     = nil, _ hostname: String,
               _ recordType : DNSRecord.Kind = .a,
               yield        : @escaping ( DNSError?, [ DNSRecord ]? ) -> Void)
  {
    defaultResolver.resolve(on: eventLoop, hostname, recordType, yield: yield)
  }

  /**
   * Finds the host names of an IPv4 or IPv6 address (a reverse lookup, the
   * `PTR` records under `in-addr.arpa` or `ip6.arpa`).
   *
   * ```swift
   * dns.reverse("192.0.2.1") { error, names in
   *   console.log("host:", names ?? []) // [ "mail.zeezide.de" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - ip:        IP address (e.g. `192.0.2.1` or `2001:db8::1`).
   *   - yield:     ``DNSError`` (``DNSError/Code/INVALIDIP`` if `ip` is no IP
   *                address) or the hostnames.
   */
  @inlinable
  func reverse(on eventLoop : EventLoop? = nil, _ ip: String,
               yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    defaultResolver.reverse(on: eventLoop, ip, yield: yield)
  }
}
