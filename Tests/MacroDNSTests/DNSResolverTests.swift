import XCTest
import Foundation
import NIOCore
import Synchronization
import NIODNS
import NIODNSClient
import NIODNSServer
import MacroCore
@testable import MacroDNS

final class DNSResolverTests: XCTestCase {

  override class func setUp() {
    disableAtExitHandler()
    super.setUp()
  }

  private var servers = [ DNSServer ]()

  override func tearDown() {
    for server in servers { try? server.close().wait() }
    servers.removeAll()
    super.tearDown()
  }


  // MARK: - Answers

  func testResolveMX() async throws {
    let server = try makeServer(answering(
      .mx(preference: 10, exchange: "mail.zeezide.de"),
      .mx(preference: 20, exchange: "backup.zeezide.de")
    ))

    let records = try await makeResolver(server)
      .resolveMX("zeezide.de")

    XCTAssertEqual(records, [
      DNSModule.MXRecord(priority: 10, exchange: "mail.zeezide.de"),
      DNSModule.MXRecord(priority: 20, exchange: "backup.zeezide.de")
    ])
  }

  func testResolveTXTKeepsChunks() async throws {
    let server = try makeServer(answering(
      .txt([ "v=spf1 mx ", "~all" ]),
      .txt([ "other" ])
    ))

    let records = try await makeResolver(server).resolveTXT("zeezide.de")

    XCTAssertEqual(records, [ [ "v=spf1 mx ", "~all" ], [ "other" ] ])
    XCTAssertEqual(records.map { $0.joined() }, [ "v=spf1 mx ~all", "other" ])
  }

  func testResolve4LeavesOutTheCnames() async throws {
    let server = try makeServer(answering(
      .cname("host.zeezide.de"),
      .a("192.0.2.1"), .a("192.0.2.2"),
      ttl: 42
    ))

    let resolver = try makeResolver(server)

    let addresses = try await resolver.resolve4("www.zeezide.de")
    XCTAssertEqual(addresses, [ "192.0.2.1", "192.0.2.2" ])

    let records = try await resolver.resolve("www.zeezide.de", .a)
    XCTAssertEqual(records, [
      DNSRecord(name: "www.zeezide.de", ttl: 42, data: .a("192.0.2.1")),
      DNSRecord(name: "www.zeezide.de", ttl: 42, data: .a("192.0.2.2"))
    ])
    XCTAssertEqual(records.map { $0.address }, [ "192.0.2.1", "192.0.2.2" ])

    let all = try await resolver.resolve("www.zeezide.de", .a)
    XCTAssertEqual(all.map { $0.kind }, [ .a, .a ])
  }

  func testReverse() async throws {
    let asked  = Mutex("")
    let answer = answering(.ptr("mail.zeezide.de"))
    let server = try makeServer { query in
      asked.withLock { $0 = query.question?.name ?? "" }
      return answer(query)
    }

    let resolver = try makeResolver(server)

    let names = try await resolver.reverse("192.0.2.25")
    XCTAssertEqual(names, [ "mail.zeezide.de" ])
    XCTAssertEqual(asked.withLock { $0 }, "25.2.0.192.in-addr.arpa")

    let error = await dnsError { try await resolver.reverse("zeezide.de") }
    XCTAssertEqual(error, DNSError(code: .INVAL, operation: .reverse,
                                   hostname: "zeezide.de"))
    XCTAssertEqual(server.queryCounts.udp, 1)
  }

  func testCallbackDeliversOnEventLoop() throws {
    let server = try makeServer(answering(
      .mx(preference: 10, exchange: "mail.zeezide.de")
    ))
    let resolver = try makeResolver(server)
    let loop     = MacroCore.shared.eventLoopGroup.next()
    let done     = expectation(description: "yield")

    resolver.resolveMX(on: loop, "zeezide.de") { error, records in
      XCTAssertTrue (loop.inEventLoop)
      XCTAssertNil  (error)
      XCTAssertEqual(records?.first?.exchange, "mail.zeezide.de")
      done.fulfill()
    }
    wait(for: [ done ], timeout: 5)
  }


  func testNotFound() async throws {
    let server   = try makeServer(answering(responseCode: .nameError))
    let resolver = try makeResolver(server)

    let error = await dnsError {
      try await resolver.resolveMX("nope.zeezide.de")
    }
    XCTAssertEqual(error, DNSError(code: .NOTFOUND, operation: .query(.mx),
                                   hostname: "nope.zeezide.de"))
    XCTAssertEqual(error?.code,        .NOTFOUND)
    XCTAssertEqual(error?.description, "queryMX ENOTFOUND nope.zeezide.de")
  }

  func testNoData() async throws {
    // The name exists, but has only an alias, no TXT record.
    let server   = try makeServer(answering(.cname("other.zeezide.de")))
    let resolver = try makeResolver(server)

    let error = await dnsError { try await resolver.resolveTXT("zeezide.de") }
    XCTAssertEqual(error?.code, .NODATA)
    XCTAssertEqual(error?.operation, .query(.txt))
  }

  func testTransportFailures() async throws {
    let silent   = try makeServer { _ in .drop }
    let refusing = try makeServer(answering(responseCode: .refused))

    let slow     = try makeResolver(silent, timeout: 50)
    let timeout  = await dnsError { try await slow.resolve4("zeezide.de") }
    XCTAssertEqual(timeout?.code, .TIMEOUT)

    let refuser  = try makeResolver(refusing)
    let refused  = await dnsError { try await refuser.resolve4("zeezide.de") }
    XCTAssertEqual(refused?.code, .REFUSED)

    let badName  = await dnsError { try await slow.resolve4("a..b") }
    XCTAssertEqual(badName?.code, .BADNAME)
  }

  func testInvalidNames() async throws {
    let server    = try makeServer(answering(.a("192.0.2.1")))
    let resolver  = try makeResolver(server)

    let label63   = String(repeating: "a", count: 63)
    let longLabel = label63 + "a.org"
    let longName  = Array(repeating: label63, count: 4).joined(separator: ".")

    for name in [ "a..b", ".a", longLabel, longName ] {
      let error = await dnsError { try await resolver.resolve4(name) }
      XCTAssertEqual(error?.code, .BADNAME, name)
    }
    XCTAssertEqual(server.queryCounts.udp, 0) // none of them was sent

    let addresses = try await resolver.resolve4(label63 + ".org.")
    XCTAssertEqual(addresses, [ "192.0.2.1" ])
  }

  func testErrorCodeMapping() {
    typealias QueryError = DNSClient.QueryError
    XCTAssertEqual(DNSError.Code(QueryError.serverFailure(.serverFailure)),
                   .SERVFAIL)
    XCTAssertEqual(DNSError.Code(QueryError.serverFailure(.formatError)),
                   .FORMERR)
    XCTAssertEqual(DNSError.Code(QueryError.serverFailure(.notImplemented)),
                   .NOTIMP)
    XCTAssertEqual(DNSError.Code(QueryError.connectionFailed), .CONNREFUSED)
    XCTAssertEqual(DNSError.Code(QueryError.connectionClosed), .EOF)
    XCTAssertEqual(DNSError.Code(QueryError.noServers),        .CONNREFUSED)
    XCTAssertEqual(DNSError.Code(nil),                         .BADRESP)
  }

  func testCancel() throws {
    let silent   = try makeServer { _ in .drop }
    let resolver = try makeResolver(silent, timeout: 30_000)

    let done = expectation(description: "cancelled")
    done.expectedFulfillmentCount = 2

    for name in [ "a.zeezide.de", "b.zeezide.de" ] {
      resolver.resolve4(name) { error, addresses in
        XCTAssertNil  (addresses)
        XCTAssertEqual(error?.code, .CANCELLED)
        XCTAssertEqual(error?.hostname, name)
        done.fulfill()
      }
    }
    resolver.cancel()
    wait(for: [ done ], timeout: 5)
  }


  func testQueryOnTheWire() async throws {
    let asked  = Mutex([ DNSMessage ]())
    let answer = answering(.mx(preference: 10, exchange: "mail.zeezide.de"))
    let server = try makeServer { query in
      asked.withLock { $0.append(query.message) }
      return answer(query)
    }

    _ = try await makeResolver(server).resolveMX("zeezide.de.")

    let query = asked.withLock { $0.first }
    XCTAssertEqual(query?.flags,     .recursionDesired)
    XCTAssertEqual(query?.questions, [ .init(name: "zeezide.de", kind: .mx) ])
    XCTAssertEqual(query?.ednsPayloadSize, 1232)
  }

  func testMoreRecordTypes() async throws {
    let soa = DNSRecord.Data.SOA(
      mname: "ns1.zeezide.de", rname: "hostmaster.zeezide.de",
      serial: 2026100401, refresh: 7200, retry: 3600, expire: 1209600,
      minimum: 300
    )
    let naptr = DNSRecord.Data.NAPTR(
      order: 100, preference: 50, flags: "s", services: "SIP+D2U", regexp: "",
      replacement: "_sip._udp.zeezide.de"
    )
    let data : [ DNSRecord.Data ] = [
      .soa (soa),
      .srv (priority: 5, weight: 10,   port: 993, target: "imap.zeezide.de"),
      .caa (flags: 128,  tag: "issue", value: "letsencrypt.org"),
      .tlsa(usage: 3,    selector: 1,  matchingType: 1,
            data: ByteBuffer(bytes: [ 0xDE, 0xAD, 0xBE, 0xEF ])),
      .naptr(naptr),
      .mx(preference: 20, exchange: "mail.zeezide.de"),
      .other(type: DNSRecord.Kind(rawValue: 99),
             rdata: ByteBuffer(bytes: [ 1, 2 ]))
    ]
    let server  = try makeServer(answering(data))
    let records = try await makeResolver(server).resolveAny("zeezide.de")


    XCTAssertEqual(records.map { $0.data }, data)
    XCTAssertEqual(records.map { $0.ttl  }, Array(repeating: 300, count: 7))
    XCTAssertEqual(Set(records.map { $0.name }), [ "zeezide.de" ])
  }

  func testCompressionLoopIsRejected() async throws {
    let server = try makeServer { query in
      let loop = DNSRecord(
        name: "zeezide.de", ttl: 60,
        data: .other(type: .mx, rdata: ByteBuffer(bytes: [ 0, 20, 0xC0, 43 ]))
      )
      return .message(DNSMessage(responseTo: query.message, answers: [ loop ]))
    }
    let resolver = try makeResolver(server, timeout: 50)
    let error = await dnsError { try await resolver.resolveMX("zeezide.de") }
    XCTAssertEqual(error?.code, .TIMEOUT)
  }


  func testTruncatedAnswerIsRetriedOverTCP() async throws {
    let key    = String(repeating: "A", count: 255)
    let answer = answering(.txt([ "v=DKIM1; k=rsa; p=", key, key, key ]))
    let server = try makeServer { query in
      guard query.tcp else {
        var truncated = DNSMessage(responseTo: query.message)
        truncated.flags.insert(.truncated)
        return .message(truncated)
      }
      return answer(query)
    }

    let records = try await makeResolver(server)
      .resolveTXT("mail._domainkey.zeezide.de")

    XCTAssertEqual(records.first?.joined(),
                   "v=DKIM1; k=rsa; p=" + key + key + key)
    XCTAssertEqual(server.queryCounts.udp, 1)
    XCTAssertEqual(server.queryCounts.tcp, 1)
  }

  func testFailingServerFallsThroughToTheNext() async throws {
    let broken    = try makeServer(answering(responseCode: .serverFailure))
    let silent    = try makeServer { _ in .drop }
    let working   = try makeServer(answering(.a("192.0.2.7")))
    let resolver  = try makeResolver(broken, silent, working, timeout: 50)
    let addresses = try await resolver.resolve4("zeezide.de")
    XCTAssertEqual(addresses, [ "192.0.2.7" ])
    XCTAssertEqual(broken .queryCounts.udp, 1)
    XCTAssertEqual(silent .queryCounts.udp, 1)
    XCTAssertEqual(working.queryCounts.udp, 1)
  }

  func testAllServersAreTriedPerRound() async throws {
    let refusing = try makeServer(answering(responseCode: .refused))
    let resolver = try makeResolver(refusing, tries: 3)
    let error    = await dnsError { try await resolver.resolve4("zeezide.de") }
    XCTAssertEqual(error?.code, .REFUSED)
    XCTAssertEqual(refusing.queryCounts.udp, 3)
  }

  func testForeignResponsesAreIgnored() async throws {
    let answer  = answering(.a("203.0.113.66"))
    let wrongID = try makeServer { query in
      guard case .message(var response) = answer(query) else { return .drop }
      response.id &+= 1
      return .message(response)
    }
    let wrongQuestion = try makeServer { query in
      guard case .message(var response) = answer(query) else { return .drop }
      response.questions = [ .init(name: "other.org", kind: .a) ]
      return .message(response)
    }
    for server in [ wrongID, wrongQuestion ] {
      let resolver = try makeResolver(server, timeout: 50)
      let error = await dnsError { try await resolver.resolve4("zeezide.de") }
      XCTAssertEqual(error?.code, .TIMEOUT)
    }
  }


  func testSetServers() throws {
    let resolver = Resolver()
    try resolver.setServers([ "192.0.2.53", "192.0.2.54:5353",
                              "[2001:db8::53]:53" ])
    XCTAssertEqual(resolver.getServers(),
                   [ "192.0.2.53", "192.0.2.54:5353", "2001:db8::53" ])

    XCTAssertThrowsError(try resolver.setServers([ "9.9.9.9", "ns.test" ])) {
      XCTAssertEqual($0 as? DNSError,
                     DNSError(code: .INVALIDIP, operation: .setServers,
                              hostname: "ns.test"))
    }
    // The list is unchanged after a failed call.
    XCTAssertEqual(resolver.getServers().count, 3)
  }

  func testDefaultServersComeFromTheSystem() {
    XCTAssertFalse(Resolver().getServers().isEmpty)
    XCTAssertFalse(dns.getServers().isEmpty)
  }

  func testNameServerParsing() {
    XCTAssertEqual(NameServer("192.0.2.53")?     .description, "192.0.2.53")
    XCTAssertEqual(NameServer("192.0.2.53:53")?  .description, "192.0.2.53")
    XCTAssertEqual(NameServer("192.0.2.53:5353")?.description,
                   "192.0.2.53:5353")
    XCTAssertEqual(NameServer("2001:db8::53")?  .description, "2001:db8::53")
    XCTAssertEqual(NameServer("[2001:db8::53]")?.description, "2001:db8::53")
    XCTAssertEqual(NameServer("[2001:db8::53]:5353")?.description,
                   "[2001:db8::53]:5353")
    XCTAssertEqual(NameServer("192.0.2.53:5353")? .address.port, 5353)
    XCTAssertEqual(NameServer("2001:db8::53")?    .isIPv6, true)
    XCTAssertEqual(NameServer("[fe80::1%1]:5353")?.description,
                   "[fe80::1%1]:5353")

    XCTAssertNil(NameServer("dns.zeezide.de"))
    XCTAssertNil(NameServer("192.0.2.53:0"))
    XCTAssertNil(NameServer("192.0.2.53:x"))
    XCTAssertNil(NameServer("[2001:db8::53"))
    XCTAssertNil(NameServer(""))
  }

  func testResolvConfLoading() throws {
    let path = FileManager.default.temporaryDirectory
      .appendingPathComponent("resolv-\(UUID().uuidString).conf").path
    defer { try? FileManager.default.removeItem(atPath: path) }

    let conf =
      """
      # generated
      domain zeezide.de
      search zeezide.de lan
      nameserver 192.0.2.53
      nameserver\t2001:db8::53   # second
      nameserver fe80::1%1
      nameserver not-an-address
      nameserver 192.0.2.53
      ; nameserver 198.51.100.1
      nameserver
      options timeout:1
      """

    try conf.write(toFile: path, atomically: true, encoding: .utf8)
    XCTAssertEqual(NameServer.load(path).map { $0.description },
                   [ "192.0.2.53", "2001:db8::53", "fe80::1%1" ])

    try "# empty\n".write(toFile: path, atomically: true, encoding: .utf8)
    XCTAssertEqual(NameServer.load(path).map { $0.description },
                   [ "127.0.0.1" ])
    XCTAssertEqual(NameServer.load("/nonexistent/resolv.conf")
                     .map { $0.description }, [ "127.0.0.1" ])
  }


  func testLookupLocalhost() async throws {
    let addresses = try await dns.lookupAll("localhost")
    XCTAssertTrue(addresses.contains { $0.address == "127.0.0.1" }
               || addresses.contains { $0.address == "::1" })

    let ipv4 = try await dns.lookup("localhost", 4) // Node style number
    XCTAssertEqual(ipv4.family, .ipV4)
    let badFamily = await dnsError { try await dns.lookup("localhost", 5) }
    XCTAssertEqual(badFamily?.code, .BADFAMILY)
    XCTAssertEqual(ipv4,
                   DNSModule.LookupAddress(address: "127.0.0.1", family: .ipV4))

    let numeric = try await dns.lookup("192.0.2.99")
    XCTAssertEqual(numeric,
                   DNSModule.LookupAddress(address: "192.0.2.99",family: .ipV4))
  }

  func testLookupErrors() async {
    // `.invalid` is reserved, it never resolves.
    let missing = await dnsError {
      try await dns.lookup("no-such-host.invalid")
    }
    XCTAssertEqual(missing?.code, .NOTFOUND)
  }


  // MARK: - Helpers

  private func makeServer(_ responder: @escaping DNSServer.Responder)
                 throws -> DNSServer
  {
    let server = try DNSServer.bind(responder: responder).wait()
    servers.append(server)
    return server
  }

  /// A responder answering every query w/ records of the name asked for.
  private func answering(_ data: DNSRecord.Data..., ttl: UInt32 = 300,
                         responseCode: DNSMessage.ResponseCode = .noError)
               -> DNSServer.Responder
  {
    answering(data, ttl: ttl, responseCode: responseCode)
  }
  private func answering(_ data: [ DNSRecord.Data ], ttl: UInt32 = 300,
                         responseCode: DNSMessage.ResponseCode = .noError)
               -> DNSServer.Responder
  {
    { query in
      let answers = data.map {
        DNSRecord(name: query.question?.name ?? "", ttl: ttl, data: $0)
      }
      return .message(DNSMessage(responseTo: query.message,
                                 responseCode: responseCode,
                                 answers: answers))
    }
  }

  private func makeResolver(_ servers : DNSServer..., timeout: Int = 2000,
                            tries     : Int = 1) throws -> Resolver
  {
    let resolver = Resolver(options: .init(timeout: timeout, tries: tries))
    try resolver.setServers(servers.map { $0.hostAndPort })
    return resolver
  }

  /// Runs an async call that is expected to fail w/ a `DNSError`.
  private func dnsError<T>(_ body : () async throws -> T,
                           file   : StaticString = #filePath,
                           line   : UInt         = #line) async -> DNSError?
  {
    do {
      _ = try await body()
      XCTFail("expected a DNSError", file: file, line: line)
      return nil
    }
    catch let error as DNSError {
      return error
    }
    catch {
      XCTFail("unexpected error: \(error)", file: file, line: line)
      return nil
    }
  }
}

extension DNSServer {

  /// The address as `host:port`, the format `setServers` takes.
  var hostAndPort : String { "127.0.0.1:\(localAddress.port ?? 0)" }
}
