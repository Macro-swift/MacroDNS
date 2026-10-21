//
//  DNSError.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import struct NIODNS.DNSRecord
import class NIODNSClient.DNSClient

public struct DNSError: Swift.Error, Hashable, CustomStringConvertible {

  /// Error codes, using Node naming.
  public struct Code: RawRepresentable, Hashable, CustomStringConvertible,
                      Sendable
  {
    public let rawValue : String
    @inlinable public init(rawValue: String) { self.rawValue = rawValue }

    @inlinable public var description : String { rawValue }

    /// The DNS server returned an answer with no data.
    public static let NODATA       = Code(rawValue: "ENODATA")

    /// The DNS server claims the query was misformatted.
    public static let FORMERR      = Code(rawValue: "EFORMERR")

    /// The DNS server returned a general failure.
    public static let SERVFAIL     = Code(rawValue: "ESERVFAIL")

    /// The domain name was not found.
    public static let NOTFOUND     = Code(rawValue: "ENOTFOUND")

    /// The DNS server does not implement the requested operation.
    public static let NOTIMP       = Code(rawValue: "ENOTIMP")

    /// The DNS server refused the query.
    public static let REFUSED      = Code(rawValue: "EREFUSED")

    /// A misformatted host name.
    public static let BADNAME      = Code(rawValue: "EBADNAME")

    /// An unknown address family, only `0`, `4` and `6` are valid.
    public static let BADFAMILY    = Code(rawValue: "EBADFAMILY")

    /// A misformatted DNS reply.
    public static let BADRESP      = Code(rawValue: "EBADRESP")

    /// Could not contact the DNS servers.
    public static let CONNREFUSED  = Code(rawValue: "ECONNREFUSED")

    /// Timeout while contacting the DNS servers.
    public static let TIMEOUT      = Code(rawValue: "ETIMEOUT")

    /// The connection ended before the reply was complete.
    public static let EOF          = Code(rawValue: "EOF")

    /// The DNS query was cancelled, see ``Resolver/cancel()``.
    public static let CANCELLED    = Code(rawValue: "ECANCELLED")

    /// An invalid argument, e.g. `dns.reverse` with something not an IP.
    public static let INVAL        = Code(rawValue: "EINVAL")

    /// A name server passed to `setServers` is not an IP address.
    public static let INVALIDIP    = Code(rawValue: "ERR_INVALID_IP_ADDRESS")

    /// `getaddrinfo` reports a temporary failure, try again later.
    public static let EAI_AGAIN    = Code(rawValue: "EAI_AGAIN")
    
    /// `getaddrinfo` reports a failure that is not recoverable.
    public static let EAI_FAIL     = Code(rawValue: "EAI_FAIL")
  }

  /// The operation that failed.
  public enum Operation: Hashable, CustomStringConvertible, Sendable {

    case query(DNSRecord.Kind)
    case reverse
    case lookup
    case setServers

    @inlinable public var description : String {
      switch self {
        case .query(let type) : "query\(type.stringValue)"
        case .reverse         : "getHostByAddr"
        case .lookup          : "getaddrinfo"
        case .setServers      : "setServers"
      }
    }
  }

  /// Error, e.g. ``Code/NOTFOUND``.
  public let code      : Code

  /// Failed operation, e.g. ``Operation/query(_:)`` w/ `.mx`.
  public let operation : Operation

  /// The name/address.
  public let hostname  : String

  @inlinable public init(code: Code, operation: Operation, hostname: String) {
    self.code      = code
    self.operation = operation
    self.hostname  = hostname
  }

  @inlinable
  public var description : String {
    "\(operation.description) \(code.rawValue) \(hostname)"
  }
}

extension DNSError.Code {

  init(_ error: DNSClient.QueryError?) {
    switch error {
      case .invalidName?          : self = .BADNAME
      case .noServers?            : self = .CONNREFUSED
      case .timeout?              : self = .TIMEOUT
      case .connectionFailed?     : self = .CONNREFUSED
      case .badResponse?          : self = .BADRESP
      case .connectionClosed?     : self = .EOF
      case .cancelled?            : self = .CANCELLED
      case .serverFailure(let rc)?:
        switch rc {
          case .formatError       : self = .FORMERR
          case .serverFailure     : self = .SERVFAIL
          case .notImplemented    : self = .NOTIMP
          case .refused           : self = .REFUSED
          default                 : self = .BADRESP
        }
      case .none                  : self = .BADRESP
    }
  }
}
