//
//  Resolver.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import NIOCore
import NIODNS
import NIODNSClient
import class MacroCore.MacroCore
import Synchronization

/**
 * This is the main client running the lower level queries.
 *
 * It has a static list of options and a configurable list of nameservers, if
 * unset, this loads `/etc/resolv.conf` synchronously on first access.
 *
 * It doesn't cache and directly talks to the servers using the DNS protocols.
 * Use ``DNSModule/lookup(on:_:_:yield:)-(_,_,AddressFamily,_)`` for
 * the OS resolver.
 *
 * ```swift
 * let resolver = dns.Resolver(options: .init(timeout: 5000, tries: 2))
 * try resolver.setServers([ "9.9.9.9", "[2620:fe::fe]:53" ]) // set own list
 *
 * resolver.resolveTXT("zeezide.de") { error, records in
 *   console.log("TXT:", records ?? []) // [ [ "v=spf1 mx -all" ] ]
 * }
 * ```
 */
public final class Resolver: Sendable {

  public struct Options: Sendable {

    /// The timeout of the first try in milliseconds (doubles, def: -1 == 2secs)
    public var timeout : Int

    /// Number of attempts (def: 4).
    public var tries   : Int

    @inlinable public init(timeout: Int = -1, tries: Int = 4) {
      self.timeout = timeout
      self.tries   = tries
    }
  }

  public let options : Options

  static let defaultTimeout = TimeAmount.seconds(2)

  private struct State: Sendable {
    var servers : [ NameServer ]? // nil: system servers, not loaded yet
    var client  : DNSClient?      // for `servers`, reset by setServers
    var active  = [ ObjectIdentifier : DNSClient.Query ]()
  }
  private let state = Mutex(State())

  public init(options: Options = Options()) {
    self.options = options
  }


  // MARK: - Servers

  /// The nameservers to query (e.g. `192.0.2.53:5353`)
  public func getServers() -> [ String ] {
    servers.map { $0.description }
  }

  /**
   * Set the nameservers to query.
   *
   * Ordered, next is asked on fail, not in parallel.
   *
   * - Parameters:
   *   - servers: IP addresses, optionally w/ a port.
   * - Throws:    ``DNSError``
   */
  public func setServers(_ servers: [ String ]) throws {
    let parsed = try servers.map { entry -> NameServer in
      guard let server = NameServer(entry) else {
        throw DNSError(code: .INVALIDIP, operation: .setServers,
                       hostname: entry)
      }
      return server
    }
    state.withLock {
      $0.servers = parsed
      $0.client  = nil // rebuilt on the next query
    }
  }

  /// The nameservers. If unset, loaded from `resolv.conf` (synchronously!).
  private var servers : [ NameServer ] {
    if let servers = state.withLock({ $0.servers }) { return servers }

    let loaded = NameServer.load() // sync load!
    return state.withLock {
      if let servers = $0.servers { return servers } // load race
      $0.servers = loaded
      return loaded
    }
  }

  private var client : DNSClient {
    if let client = state.withLock({ $0.client }) { return client }

    let loaded  = self.servers
    let timeout = options.timeout > 0
                ? TimeAmount.milliseconds(Int64(options.timeout))
                : Self.defaultTimeout

    return state.withLock {
      if let client = $0.client { return client } // race

      let current = $0.servers ?? loaded
      $0.servers = current
      let built = DNSClient(options: .init(
        servers: current.map { $0.address }, timeout: timeout,
        retries: max(0, options.tries - 1)
      ))
      $0.client = built
      return built
    }
  }


  // MARK: - Queries

  /// Cancels running queries.
  public func cancel() {
    // Note: Do NOT reset state.active in the lock, the OID might be reused and
    //       the future might remove a valid instance. Let the future remove it.
    let queries = state.withLock { $0.active.values }
    for query in queries { query.cancel() } // this will remove the query
  }

  /**
   * Sends a query.
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  The name to ask for.
   *   - type:      The record type.
   *   - operation: The ``DNSError/Operation`` to report in an error.
   *   - yield:     Called w/ either an error or a non-empty set of records.
   */
  func query(on eventLoop: EventLoop?, _  hostname : String,
             _ type : DNSRecord.Kind,  _ operation : DNSError.Operation? = nil,
             yield  : @escaping ( DNSError?, [ DNSRecord ]? ) -> Void)
  {
    nonisolated(unsafe) let yield = yield // This is fine (:fire:)
    let op     = operation ?? .query(type)
    let module = MacroCore.shared.retain()
    let loop   = module.fallbackEventLoop(eventLoop)

    // Start the query
    let query  = client.query(hostname, kind: type, on: loop)
    let key    = ObjectIdentifier(query)
    state.withLock { $0.active[key] = query }

    // Completion handler
    query.result.whenComplete { result in
      defer { module.release() }

      self.state.withLock { _ = $0.active.removeValue(forKey: key) }

      let error   : DNSError.Code?
      var records = [ DNSRecord ]()
      switch result {
        case .success(let message):
          if message.responseCode == .nameError { error = .NOTFOUND }
          else {
            records = message.answers.filter { // filter out CNAME's
              type == .any || $0.kind == type
            }
            error = records.isEmpty ? .NODATA : nil
          }
        case .failure(let failure):
          error = DNSError.Code(failure as? DNSClient.QueryError)
      }
      
      if let error {
        yield(DNSError(code: error, operation: op, hostname: hostname), nil)
      }
      else {
        yield(nil, records)
      }
    }
  }

  /**
   * Sends a query, extract he values
   *
   * - Parameters:
   *   - eventLoop: EventLoop
   *   - hostname:  The name to ask for.
   *   - type:      Record type
   *   - operation: The ``DNSError/Operation`` to report in an error.
   *   - yield:     Called w/ either an error or a non-empty set of records.
   *   - extract:   Closure used to grab the value out of the `DNSRecord`.
   */
  func query<T>(on eventLoop: EventLoop?, _ hostname: String,
                _ type : DNSRecord.Kind, _ operation: DNSError.Operation? = nil,
                yield   : @escaping ( DNSError?, [ T ]? ) -> Void,
                extract : @escaping ( DNSRecord ) -> T?)
  {
    let op = operation ?? .query(type)
    query(on: eventLoop, hostname, type, op) { error, records in
      guard let records else { return yield(error, nil) }

      let values = records.compactMap(extract)
      if values.isEmpty {
        yield(DNSError(code: .NODATA, operation: op, hostname: hostname), nil)
      }
      else {
        yield(nil, values)
      }
    }
  }
}


// MARK: - Node-like API

public extension Resolver {

  /**
   * Resolves the IPv4 addresses (`A` records) of a host name.
   *
   * ```swift
   * resolver.resolve4("zeezide.de") { error, addresses in
   *   console.log("IPv4:", addresses ?? []) // [ "192.0.2.1", "192.0.2.2" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Hostname (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the addresses.
   */
  func resolve4(on eventLoop : EventLoop? = nil, _ hostname: String,
                yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    query(on: eventLoop, hostname, .a, yield: yield) {
      if case .a(let address) = $0.data { address } else { nil }
    }
  }

  /**
   * Resolves the IPv6 addresses (`AAAA` records) of a host name.
   *
   * ```swift
   * resolver.resolve6("zeezide.de") { error, addresses in
   *   console.log("IPv6:", addresses ?? []) // [ "2001:db8::1" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Hostname (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the addresses.
   */
  func resolve6(on eventLoop : EventLoop? = nil, _ hostname: String,
                yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    query(on: eventLoop, hostname, .aaaa, yield: yield) {
      if case .aaaa(let address) = $0.data { address } else { nil }
    }
  }

  /**
   * Resolves the canonical name (`CNAME` records) of a host name, i.e. the
   * name an alias points to.
   *
   * ```swift
   * resolver.resolveCNAME("www.zeezide.de") { error, names in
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
  func resolveCNAME(on eventLoop : EventLoop? = nil, _ hostname: String,
                    yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    query(on: eventLoop, hostname, .cname, yield: yield) {
      if case .cname(let name) = $0.data { name } else { nil }
    }
  }

  /**
   * Resolves the name servers (`NS` records) of a domain.
   *
   * ```swift
   * resolver.resolveNS("zeezide.de") { error, servers in
   *   console.log("NS:", servers ?? []) // [ "ns1.zeezide.de", "ns2..." ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Domain (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the hostnames of the name servers.
   */
  func resolveNS(on eventLoop : EventLoop? = nil, _ hostname: String,
                 yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    query(on: eventLoop, hostname, .ns, yield: yield) {
      if case .ns(let name) = $0.data { name } else { nil }
    }
  }

  /**
   * Resolves the pointer records (`PTR`) of a name. The name has to be in
   * the reverse form already, ``reverse(on:_:yield:)`` builds it from an IP
   * address.
   *
   * ```swift
   * resolver.resolvePTR("1.2.0.192.in-addr.arpa") { error, names in
   *   console.log("host:", names ?? []) // [ "mail.zeezide.de" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Name (e.g. `1.2.0.192.in-addr.arpa`).
   *   - yield:     ``DNSError`` or the names pointed to.
   */
  func resolvePTR(on eventLoop : EventLoop? = nil, _ hostname: String,
                  yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    query(on: eventLoop, hostname, .ptr, yield: yield) {
      if case .ptr(let name) = $0.data { name } else { nil }
    }
  }

  /**
   * Resolves the mail exchange records (`MX`) of a domain, i.e. the servers
   * accepting mail for it.
   *
   * ```swift
   * resolver.resolveMX("zeezide.de") { error, records in
   *   // Deliver to the exchange w/ the lowest priority first.
   *   let sorted = (records ?? []).sorted { $0.priority < $1.priority }
   *   console.log("MX:", sorted.map { $0.exchange }) // [ "mail.zeezide.de" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Domain (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the ``DNSModule/MXRecord``s.
   */
  func resolveMX(on eventLoop: EventLoop? = nil, _ hostname: String,
                 yield: @escaping ( DNSError?, [ DNSModule.MXRecord ]? )
                        -> Void)
  {
    query(on: eventLoop, hostname, .mx, yield: yield) {
      DNSModule.MXRecord($0.data)
    }
  }

  /**
   * Resolves the text records (`TXT`) of a name.
   *
   * This is delivered as an array of strings (255 bytes max). This array is
   * meaningful for some entries, while for others (DKIM/SPF etc) it is used
   * to assemble a larger string. In the latter case, just `.joined()` them.
   *
   * ```swift
   * resolver.resolveTXT("zeezide.de") { error, records in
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
  func resolveTXT(on eventLoop : EventLoop? = nil, _ hostname: String,
                  yield: @escaping ( DNSError?, [ [ String ] ]? ) -> Void)
  {
    query(on: eventLoop, hostname, .txt, yield: yield) {
      if case .txt(let chunks) = $0.data { chunks } else { nil }
    }
  }

  /**
   * Resolves the start of authority record (`SOA`) of a domain, which names
   * the primary name server and the zone administrator and carries the zone
   * serial.
   *
   * ```swift
   * resolver.resolveSOA("zeezide.de") { error, soa in
   *   guard let soa else { return }
   *   console.log("primary:", soa.nsname, "serial:", soa.serial)
   *   // primary: ns1.zeezide.de serial: 2026101701
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Domain (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` or the ``DNSModule/SOARecord``.
   */
  func resolveSOA(on eventLoop: EventLoop? = nil, _ hostname: String,
                  yield: @escaping ( DNSError?, DNSModule.SOARecord? ) -> Void)
  {
    query(on: eventLoop, hostname, .soa,
          yield: { error, records in yield(error, records?.first) },
          extract: { DNSModule.SOARecord($0.data) })
  }

  /**
   * Resolves the service records (`SRV`) of a name, which say which host
   * and port provide a service.
   *
   * ```swift
   * resolver.resolveSRV("_imaps._tcp.zeezide.de") { error, records in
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
   *   - yield:     ``DNSError`` or the ``DNSModule/SRVRecord``s.
   */
  func resolveSRV(on eventLoop: EventLoop? = nil, _ hostname: String,
                  yield: @escaping ( DNSError?, [ DNSModule.SRVRecord ]? )
                         -> Void)
  {
    query(on: eventLoop, hostname, .srv, yield: yield) {
      DNSModule.SRVRecord($0.data)
    }
  }

  /**
   * Resolves the certification authority authorization records (`CAA`) of a
   * domain, which list the CAs allowed to issue certificates for it.
   *
   * ```swift
   * resolver.resolveCAA("zeezide.de") { error, records in
   *   let issuers = (records ?? []).filter { $0.tag == "issue" }
   *   console.log("CAs:", issuers.map { $0.value }) // [ "letsencrypt.org" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Domain (e.g. `zeezide.de`).
   *   - yield:     ``DNSError`` (``DNSError/Code/NODATA`` if there are none,
   *                which allows any CA) or the ``DNSModule/CAARecord``s.
   */
  func resolveCAA(on eventLoop: EventLoop? = nil, _ hostname: String,
                  yield: @escaping ( DNSError?, [ DNSModule.CAARecord ]? )
                         -> Void)
  {
    query(on: eventLoop, hostname, .caa, yield: yield) {
      DNSModule.CAARecord($0.data)
    }
  }

  /**
   * Resolves the naming authority pointer records (`NAPTR`) of a name, used
   * by SIP and ENUM to find the name or URI to try.
   *
   * ```swift
   * resolver.resolveNAPTR("zeezide.de") { error, records in
   *   let sip = (records ?? []).filter { $0.service.hasPrefix("SIP") }
   *   console.log("SIP via:", sip.map { $0.replacement })
   *   // SIP via: [ "_sip._udp.zeezide.de" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - hostname:  Domain or ENUM name (e.g. `zeezide.de`)
   *   - yield:     ``DNSError`` or the ``DNSModule/NAPTRRecord``s.
   */
  func resolveNAPTR(on eventLoop: EventLoop? = nil, _ hostname: String,
                    yield: @escaping ( DNSError?, [ DNSModule.NAPTRRecord ]? )
                           -> Void)
  {
    query(on: eventLoop, hostname, .naptr, yield: yield) {
      DNSModule.NAPTRRecord($0.data)
    }
  }

  /**
   * Resolves the TLS certificate associations (`TLSA` records, DANE) of a
   * service, which pin the certificate the service has to present.
   *
   * ```swift
   * resolver.resolveTLSA("_25._tcp.mail.zeezide.de") { error, records in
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
   *   - yield:     ``DNSError`` or the ``DNSModule/TLSARecord``s.
   */
  func resolveTLSA(on eventLoop: EventLoop? = nil, _ hostname: String,
                   yield: @escaping ( DNSError?, [ DNSModule.TLSARecord ]? )
                          -> Void)
  {
    query(on: eventLoop, hostname, .tlsa, yield: yield) {
      DNSModule.TLSARecord($0.data)
    }
  }

  /**
   * Asks for all records of a name (an `ANY` query).
   *
   * Many public servers answer this w/ a minimal reply only, so limited use.
   *
   * ```swift
   * resolver.resolveAny("zeezide.de") { error, records in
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
  func resolveAny(on eventLoop : EventLoop? = nil, _ hostname: String,
                  yield: @escaping ( DNSError?, [ DNSRecord ]? ) -> Void)
  {
    query(on: eventLoop, hostname, .any, yield: yield)
  }

  /**
   * Returns the full `DNSRecord`'s of the given type.
   *
   * The ``resolve4(on:_:yield:)`` etc only return the value, no ttl etc.
   *
   * ```swift
   * resolver.resolve("zeezide.de", .a) { error, records in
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
  func resolve(on eventLoop : EventLoop? = nil, _ hostname: String,
               _ recordType : DNSRecord.Kind = .a,
               yield        : @escaping ( DNSError?, [ DNSRecord ]? ) -> Void)
  {
    query(on: eventLoop, hostname, recordType, yield: yield)
  }

  /**
   * Finds the host names of an IPv4 or IPv6 address (a reverse lookup, the
   * `PTR` records under `in-addr.arpa` or `ip6.arpa`).
   *
   * ```swift
   * resolver.reverse("192.0.2.1") { error, names in
   *   console.log("host:", names ?? []) // [ "mail.zeezide.de" ]
   * }
   * ```
   *
   * - Parameters:
   *   - eventLoop: EventLoop.
   *   - ip:        IP address (e.g. `192.0.2.1` or `2001:db8::1`).
   *   - yield:     ``DNSError`` or the hostnames.
   */
  func reverse(on eventLoop : EventLoop? = nil, _ ip: String,
               yield        : @escaping ( DNSError?, [ String ]? ) -> Void)
  {
    nonisolated(unsafe) let yield = yield // this is fine ;-)

    guard let address = try? SocketAddress(ipAddress: ip, port: 0),
          let name    = address.dnsReverseName else
    {
      let module = MacroCore.shared.retain()
      return module.fallbackEventLoop(eventLoop).execute {
        yield(DNSError(code: .INVAL, operation: .reverse, hostname: ip), nil)
        module.release()
      }
    }

    query(on: eventLoop, name, .ptr, .reverse) { error, records in
      if let error {
        return yield(DNSError(code: error.code, operation: .reverse,
                              hostname: ip), nil)
      }

      let names = (records ?? []).compactMap {
        if case .ptr(let name) = $0.data { name } else { nil }
      }
      if names.isEmpty {
        yield(error ?? DNSError(code: .NODATA, operation:.reverse, hostname:ip),
              nil)
      }
      else {
        yield(nil, names)
      }
    }
  }
}
