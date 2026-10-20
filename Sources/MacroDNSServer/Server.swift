//
//  Server.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import Synchronization // Mutex
import Logging         // Logger
import MacroCore       // ErrorEmitter, EventListenerSet
import MacroDNS        // DNSModule
import NIOCore         // EventLoopPromise, SocketAddress
import NIODNS          // DNSMessage
import NIODNSServer    // DNSServer

extension DNSModule {

  /**
   * Creates a DNS server.
   *
   * Note: It is made for tests and development, do not use in PROD!
   *
   * ```swift
   * dns.createServer { req, send, rinfo in
   *   var res = Packet.createResponseFromRequest(req)
   *   for question in req.questions {
   *     switch question.kind {
   *       case .a  : res.answer(question, .a("127.0.0.1"))
   *       case .mx : res.answer(question, .mx(10, "mail.zeezide.de"))
   *       default  : break // no answer for other types
   *     }
   *   }
   *   send(res)
   * }
   * .listen(5333)
   * ```
   *
   * - Parameters:
   *   - options: The options of the server.
   *   - handler: Called for each request, see ``Server/onRequest(execute:)``.
   * - Returns:   The server, not started yet.
   */
  @discardableResult
  @inlinable
  public func createServer(_ options : Server.Options  = .init(),
                           handler   : Server.Handler? = nil) -> Server
  {
    let server = Server(options)
    if let handler { server.onRequest(execute: handler) }
    return server
  }
  
  public enum ListenError: Swift.Error {
    case alreadyListening
  }

  /**
   * A DNS server, similar to the `Server` of the Node `dns2` package.
   *
   * Note: It is made for tests and development, do not use in PROD!
   *
   * Created using ``DNSModule/createServer(_:handler:)``:
   * ```swift
   * dns.createServer { req, send, rinfo in
   *   var res = Packet.createResponseFromRequest(req)
   *   for question in req.questions where question.kind == .a {
   *     res.answer(question, .a("127.0.0.1"))
   *   }
   *   send(res)
   * }
   * .listen(5333)
   * ```
   *
   * It listens on UDP and TCP on the same port.
   *
   * Supported events:
   * - ``Server/onRequest(execute:)``
   * - ``Server/onListening(execute:)``
   * - ``Server/onClose(execute:)``
   * - `onError`
   */
  public class Server: ErrorEmitter, @unchecked Sendable {

    /// This is passed to the ``Handler``, to send the response ``Packet``.
    /// Only call once, only first response is used.
    public typealias Send = @Sendable ( Packet ) -> Void

    /// The request handler closure (for ``onRequest(execute:)``).
    public typealias Handler = ( _    request : Packet,
                                 _ replyUsing : @escaping Send,
                                 _     client : DNSModule.AddressInfo ) -> Void

    /// Configuration options for the DNS server.
    public struct Options: Sendable {

      /// Drop the request if no handler called `send` within this many
      /// milliseconds. The client then runs into its own timeout.
      public var responseTimeout : Int

      /// The logger of the server.
      public var log             : Logger

      @inlinable
      public init(responseTimeout : Int    = 10_000,
                  log             : Logger = Logger(label: "μ.dns"))
      {
        self.responseTimeout = responseTimeout
        self.log             = log
      }
    }

    public let options : Options

    public override var errorLog : Logger { options.log }

    private struct State: @unchecked Sendable {

      var server    : DNSServer?
      var didRetain = false

      // Note: `once` listeners are not supported.
      var requestListeners   = EventListenerSet<( Packet, Send, AddressInfo )>()
      var listeningListeners = EventListenerSet<Server>()
      var closeListeners     = EventListenerSet<Void>()
    }
    private let state = Mutex(State())

    @usableFromInline
    init(_ options: Options = Options()) {
      self.options = options
      super.init()
    }
    deinit {
      if state.withLock({ $0.didRetain }) { core.release() }
    }


    // MARK: - Listening

    /**
     * Starts to listen on UDP and TCP.
     *
     * - Parameters:
     *   - port:        The port for UDP and TCP (def: auto).
     *   - host:        The address to listen on (def: 127.0.0.1)
     *   - onListening: Called when the server is listening.
     * - Returns:       The server.
     */
    @discardableResult
    open func listen(_ port      : Int? = nil, _ host: String = "127.0.0.1",
                     onListening : (( Server ) -> Void)? = nil) -> Self
    {
      // Yes, port before host, as in Node.
      let isFirst = state.withLock { state -> Bool in
        guard !state.didRetain else { return false }
        if let onListening { state.listeningListeners.once(onListening) }
        core.retain(); state.didRetain = true
        return true
      }
      guard isFirst else {
        emit(error: ListenError.alreadyListening)
        return self
      }

      let log = options.log
      DNSServer.bind(host: host, port: port ?? 0) { query in
        self.respond(to: query)
      }
      .whenComplete { result in
        switch result {
          case .success(let server):
            var listeners = self.state.withLock {
              $0.server = server
              return $0.listeningListeners
            }
            log.debug("DNS server listening on \(server.localAddress)")
            listeners.emit(self)

          case .failure(let error):
            log.error("DNS listen failed on \(host):\(port ?? 0): \(error)")
            self.releaseCore()
            self.emit(error: error)
        }
      }
      return self
    }

    /**
     * Stops listening.
     *
     * - Parameters:
     *   - callback: Called when the sockets are closed.
     */
    open func close(_ callback: (() -> Void)? = nil) {
      nonisolated(unsafe) let callback = callback

      let server = state.withLock { state -> DNSServer? in
        defer { state.server = nil }
        return state.server
      }
      guard let server else { callback?(); return }

      let log = options.log
      server.close().whenComplete { _ in
        var listeners = self.state.withLock { $0.closeListeners }
        log.debug("DNS server closed")
        listeners.emit(())
        callback?()
        self.releaseCore()
      }
    }

    /// Returns true if the server is listening.
    public var listening : Bool { state.withLock { $0.server != nil } }

    /// The address the server listens on (both UDP and TCP).
    public var address : DNSModule.AddressInfo? {
      guard let server = state.withLock({ $0.server }) else { return nil }
      return DNSModule.AddressInfo(server.localAddress)
    }

    private func releaseCore() {
      let release = state.withLock { state -> Bool in
        defer { state.didRetain = false }
        return state.didRetain
      }
      if release { core.release() }
    }


    // MARK: - Events

    /// Adds a handler for requests. Usually only one, first responder wins.
    @discardableResult
    public func onRequest(execute: @escaping Handler) -> Self {
      state.withLock { _ = $0.requestListeners.add(execute) }
      return self
    }

    /// Called when the server is listening.
    @discardableResult
    public func onListening(execute: @escaping ( Server ) -> Void) -> Self {
      let isListening = state.withLock { state -> Bool in
        state.listeningListeners.add(execute)
        return state.server != nil
      }
      if isListening { execute(self) }
      return self
    }

    /// Called when the server stopped listening.
    @discardableResult
    public func onClose(execute: @escaping () -> Void) -> Self {
      state.withLock { _ = $0.closeListeners.add(execute) }
      return self
    }

    /// Removes all handlers. Call to break cycles.
    @discardableResult
    public func removeAllListeners() -> Self {
      state.withLock {
        $0.requestListeners  .removeAll()
        $0.listeningListeners.removeAll()
        $0.closeListeners    .removeAll()
      }
      errorListeners.removeAll()
      return self
    }


    // MARK: - Handle Requests

    private func respond(to query: DNSServer.Query) -> DNSServer.Response {
      let log = options.log
      var questionList : String { // for logging
        query.message.questions
          .map { "\($0.kind) \($0.name)" }
          .joined(separator: ", ")
      }

      let rinfo = DNSModule.AddressInfo(query.remoteAddress)
      log.trace("\(rinfo) asks: \(questionList)")

      var listeners = state.withLock { $0.requestListeners }
      guard !listeners.isEmpty else {
        log.warning("No request handler, refusing: \(questionList)")
        return .message(
          DNSMessage(responseTo: query.message, responseCode: .refused))
      }

      let promise = query.eventLoop.makePromise(of: DNSServer.Response.self)
      let done    = Mutex(false)
      @Sendable func complete(_ response: DNSServer.Response) {
        let isFirst = done.withLock { done in
          defer { done = true }; return !done
        }
        if isFirst { promise.succeed(response) }
      }

      // We need the timer because we have to protect against the query not
      // calling `send`. That would leak a future.
      let timeout = TimeAmount.milliseconds(Int64(options.responseTimeout))
      let timer   = query.eventLoop.scheduleTask(in: timeout) {
        log.warning("No response in \(timeout), dropping: \(questionList)")
        complete(.drop)
      }
      promise.futureResult.whenComplete { result in
        timer.cancel()
        if case .success(.message(let response)) = result {
          log.trace("\(rinfo) gets: \(response.responseCode)")
        }
      }

      let send : Send = { response in complete(.message(response)) }
      listeners.emit( ( query.message, send, rinfo ))

      return .deferred(promise.futureResult)
    }
  }
}

extension DNSModule.Server: CustomStringConvertible {

  public var description : String {
    "<dns.Server \(address?.description ?? "not-listening")>"
  }
}
