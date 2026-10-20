//
//  DNSModule+Server.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

@_exported import MacroDNS
@_exported import struct NIODNS.DNSMessage
import NIODNS

public extension DNSModule {

  /**
   * A DNS message, the request a ``Server`` receives and the response it sends.
   *
   * ```swift
   * var res = Packet.createResponseFromRequest(req) // create reply
   * res.answers // add answer
   *   .append(.init(name: "zeezide.de", ttl: 300,
   *                 data: .mx(preference: 10, exchange: "mail.zeezide.de")))
   * ```
   */
  typealias Packet = DNSMessage
}

/// Global, otherwise this becomes harder:
///   `Packet.createResponseFromRequest(request)`
public typealias Packet = DNSModule.Packet

public extension DNSModule.Packet { // aka DNSMessage, Node aliases

  /// The record types, e.g. `Packet.TYPE.mx`.
  typealias TYPE  = DNSRecord.Kind

  /// The record classes, almost always `Packet.CLASS.in`.
  typealias CLASS = DNSRecord.Class

  /// The response codes, e.g. `Packet.RCODE.nameError` (`NXDOMAIN`).
  typealias RCODE = DNSMessage.ResponseCode

  /// Returns an empty response to a request: same ID and questions.
  @inlinable
  static func createResponseFromRequest(_ request: DNSMessage) -> DNSMessage {
    DNSMessage(responseTo: request)
  }

  /**
   * Appends an answer for a question.
   *
   * ```swift
   * res.answer(question, .mx(10, "mail.zeezide.de"))
   * ```
   *
   * - Parameters:
   *   - question: The question.
   *   - data:     The record data (and type).
   *   - ttl:      Seconds the record may be cached (def: 300)
   */
  @inlinable
  mutating func answer(_ question: Question, _ data: DNSRecord.Data,
                       ttl: UInt32 = 300)
  {
    answers.append(DNSRecord(name: question.name, class: question.class,
                             ttl: ttl, data: data))
  }

  /**
   * Appends an answer for a name other than the one asked for.
   *
   * E.g. when a question for `www.zeezide.de` is answered w/ a `CNAME`, the
   * `A` record of the target is owned by `zeezide.de`. Adding it w/
   * ``answer(_:_:ttl:)-(Question,_,_)`` would attach the address to
   * `www.zeezide.de`, the name of the question, which is wrong:
   * ```swift
   * res.answer(question,     .cname("zeezide.de")) // www.zeezide.de
   * res.answer("zeezide.de", .a("192.0.2.1"))      // the target
   * ```
   *
   * - Parameters:
   *   - name: The name the record is for.
   *   - data: The record data (and type).
   *   - ttl:  Seconds the record may be cached, 300 by default.
   */
  @inlinable
  mutating func answer(_ name: String, _ data: DNSRecord.Data,
                       ttl: UInt32 = 300)
  {
    answers.append(DNSRecord(name: name, ttl: ttl, data: data))
  }
}
