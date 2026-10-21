import XCTest
import Foundation
import MacroCore
import Synchronization
import Logging
import MacroDNS
import MacroDNSServer

final class DNSServerTests: XCTestCase {

  override class func setUp() {
    disableAtExitHandler()
    super.setUp()
  }

  func testAnswersRequests() async throws {
    let clients = Mutex([ DNSModule.AddressInfo ]())

    let server = dns.createServer { request, send, rinfo in
      clients.withLock { $0.append(rinfo) }
      var response = Packet.createResponseFromRequest(request)
      for question in request.questions where question.kind == .a {
        response.answer(question, .a("127.0.0.1"))
      }
      send(response)
    }

    let address = try await listen(server)
    defer { server.close() }

    XCTAssertTrue (server.listening)
    XCTAssertEqual(address.family, "IPv4")
    XCTAssertEqual(server.address, address)

    // client

    let resolver  = try makeResolver(for: address)
    let addresses = try await resolver.resolve4("zeezide.de")
    let clientAddresses = clients.withLock { $0.map { $0.address } }
    XCTAssertEqual(addresses,       [ "127.0.0.1" ])
    XCTAssertEqual(clientAddresses, [ "127.0.0.1" ])

    let records = try await resolver.resolve("zeezide.de", .a)
    XCTAssertEqual(records.map { $0.ttl }, [ 300 ])
  }

  func testResponseCode() async throws {
    let server = dns.createServer { request, send, _ in
      var response = Packet.createResponseFromRequest(request)
      response.responseCode = Packet.RCODE.nameError
      send(response)
    }
    let address = try await listen(server)
    defer { server.close() }

    let error = await dnsError {
      try await self.makeResolver(for: address).resolveMX("nowhere.example")
    }
    XCTAssertEqual(error?.code, .NOTFOUND)
  }

  func testWithoutHandlerRefuses() async throws {
    let server  = dns.createServer()
    let address = try await listen(server)
    defer { server.close() }

    let error = await dnsError {
      try await self.makeResolver(for: address).resolve4("zeezide.de")
    }
    XCTAssertEqual(error?.code, .REFUSED)
  }

  func testRemoveAllListeners() async throws {
    let server = dns.createServer { req, send, _ in
      var res = Packet.createResponseFromRequest(req)
      res.responseCode = .nameError
      send(res)
    }
    .onClose { XCTFail("close handler was not removed") }
    server.removeAllListeners()

    let address = try await listen(server)
    let error = await dnsError {
      try await self.makeResolver(for: address).resolve4("zeezide.de")
    }
    XCTAssertEqual(error?.code, .REFUSED) // no handler anymore

    await withCheckedContinuation { continuation in
      server.close { continuation.resume() }
    }
    XCTAssertFalse(server.listening)
  }

  func testFirstResponseWinsAndSendFromOtherThread() async throws {
    let server = dns.createServer()
      .onRequest { request, send, _ in
        DispatchQueue.global().async {
          var response = Packet.createResponseFromRequest(request)
          response.answer("zeezide.de", .a("192.0.2.1"), ttl: 60)
          send(response)
        }
      }
      .onRequest { request, send, _ in
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
          var response = Packet.createResponseFromRequest(request)
          response.responseCode = .serverFailure
          send(response) // ignored, the first response went out already
        }
      }

    let address = try await listen(server)
    defer { server.close() }

    let addresses = try await makeResolver(for: address).resolve4("zeezide.de")
    XCTAssertEqual(addresses, [ "192.0.2.1" ])
  }

  func testUnansweredRequestIsDropped() async throws {
    let logs   = LogRecorder()
    let server = dns.createServer(.init(responseTimeout: 50, log: logs.logger)){
      _, _, _ in // noop
    }

    let address = try await listen(server)
    defer { server.close() }

    let resolver = dns.Resolver(options: .init(timeout: 300, tries: 1))
    try resolver.setServers([ address.description ])
    let error = await dnsError { try await resolver.resolve4("zeezide.de") }
    XCTAssertEqual(error?.code, .TIMEOUT)

    let warnings = logs.entries.filter { $0.level == .warning }
    XCTAssertEqual(warnings.count, 1)
    XCTAssertTrue(warnings.first?.message.contains("A zeezide.de") ?? false)
  }

  func testCloseEmitsEvent() async throws {
    let server = dns.createServer()
    _ = try await listen(server)

    let closed = Mutex(false)
    server.onClose { closed.withLock { $0 = true } }
    await withCheckedContinuation { continuation in
      server.close { continuation.resume() }
    }
    XCTAssertTrue (closed.withLock { $0 })
    XCTAssertFalse(server.listening)
    XCTAssertNil  (server.address)
  }

  func testListenTwiceEmitsError() async throws {
    let server = dns.createServer()
    defer { server.close() }

    // The second call is refused right away, while the first is still binding.
    let error : Error? = await withCheckedContinuation { continuation in
      server.onceError { continuation.resume(returning: $0) }
      server.listen(0)
      server.listen(0) { _ in continuation.resume(returning: nil) }
    }
    XCTAssertTrue(error is DNSModule.ListenError)

    await withCheckedContinuation { continuation in
      server.onListening { _ in continuation.resume() }
    }
    XCTAssertTrue(server.listening)
  }

  func testListenFailureEmitsError() async throws {
    let first   = dns.createServer()
    let address = try await listen(first)
    defer { first.close() }

    let second = dns.createServer()
    let error : Error? = await withCheckedContinuation { continuation in
      second.onceError { continuation.resume(returning: $0) }
      second.listen(address.port) { _ in continuation.resume(returning: nil) }
    }
    XCTAssertNotNil(error)
    XCTAssertFalse (second.listening)
  }


  // MARK: - Helpers

  private func listen(_ server: DNSModule.Server)
                 async throws -> DNSModule.AddressInfo
  {
    try await withCheckedThrowingContinuation { continuation in
      server.onceError { continuation.resume(throwing: $0) }
      server.listen(0) { server in
        guard let address = server.address else {
          return continuation.resume(throwing: DNSTestError.notListening)
        }
        continuation.resume(returning: address)
      }
    }
  }

  private func makeResolver(for address: DNSModule.AddressInfo)
                 throws -> Resolver
  {
    let resolver = dns.Resolver(options: .init(timeout: 1000, tries: 1))
    try resolver.setServers([ address.description ])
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
    catch let error as DNSError { return error }
    catch {
      XCTFail("unexpected error: \(error)", file: file, line: line)
      return nil
    }
  }

  private final class LogRecorder: Sendable {

    struct Entry: Sendable {
      let level   : Logger.Level
      let message : String
    }

    private let storage = Mutex([ Entry ]())

    var entries : [ Entry ] { storage.withLock { $0 } }
    var logger  : Logger {
      Logger(label: "test") { _ in Handler(recorder: self) }
    }

    struct Handler: LogHandler {

      let recorder : LogRecorder
      var metadata = Logger.Metadata()
      var logLevel = Logger.Level.trace

      subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        get { metadata[key] }
        set { metadata[key] = newValue }
      }

      func log(event: LogEvent) {
        recorder.storage.withLock {
          $0.append(Entry(level:event.level, message:event.message.description))
        }
      }
    }
  }
  private enum DNSTestError: Error {
    case notListening
  }
}

