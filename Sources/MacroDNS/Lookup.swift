//
//  Lookup.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import NIOCore
import NIOPosix
import class MacroCore.MacroCore
#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#elseif canImport(Musl)
  import Musl
#elseif os(Windows)
  import WinSDK
#endif

public extension DNSModule {

  /**
   * Resolves a host name to its first address using `getaddrinfo`.
   *
   * ```swift
   * dns.lookup("zeezide.de") { error, address, family in
   *   console.log("address:", address ?? "-", "family:", family ?? .any)
   *   // address: 192.0.2.1 family: IPv4
   * }
   * ```
   *
   * - Parameters:
   *   - loop:      EventLoop.
   *   - hostname:  Hostname (e.g. `zeezide.de`).
   *   - family:    ``AddressFamily`` (def: both).
   *   - yield:     ``DNSError`` or the address and its family.
   */
  func lookup(on    loop : EventLoop? = nil,
              _ hostname : String, _ family: AddressFamily = .any,
              yield: @escaping ( DNSError?, String?, AddressFamily? ) -> Void)
  {
    lookupAll(on: loop, hostname, family) { error, addresses in
      if let first = addresses?.first {
        yield(nil, first.address, first.family)
      }
      else {
        yield(error
              ?? DNSError(code: .NOTFOUND, operation:.lookup,hostname:hostname),
              nil, nil)
      }
    }
  }

  /**
   * Resolves a host name to its first address using `getaddrinfo`.
   *
   * ```swift
   * dns.lookup("zeezide.de", 4) { error, address, family in
   *   console.log("address:", address ?? "-") // address: 192.0.2.1
   * }
   * ```
   *
   * - Parameters:
   *   - loop:      EventLoop.
   *   - hostname:  Hostname (e.g. `zeezide.de`).
   *   - family:    `0` (any), `4` or `6`.
   *   - yield:     ``DNSError`` or the address and its family.
   */
  func lookup(on loop: EventLoop? = nil, _ hostname: String, _ family: Int,
              yield: @escaping ( DNSError?, String?, AddressFamily? ) -> Void)
  {
    if let family = AddressFamily(rawValue: family) {
      lookup(on: loop, hostname, family, yield: yield)
    }
    else {
      yield(DNSError(code: .BADFAMILY, operation: .lookup, hostname: hostname),
            nil, nil)
    }
  }

  /**
   * Resolves a host name to all addresses using `getaddrinfo`.
   *
   * ```swift
   * dns.lookupAll("zeezide.de") { error, addresses in
   *   for entry in addresses ?? [] { console.log(entry.family, entry.address) }
   *   // IPv4 192.0.2.1
   *   // IPv6 2001:db8::1
   * }
   * ```
   *
   * - Parameters:
   *   - loop:      EventLoop.
   *   - hostname:  Hostname (e.g. `zeezide.de`).
   *   - family:    ``AddressFamily`` (def: both).
   *   - yield:     ``DNSError`` or the addresses.
   */
  func lookupAll(on    loop : EventLoop? = nil,
                 _ hostname : String, _ family : AddressFamily = .any,
                 yield      : @escaping ( DNSError?, [LookupAddress]? ) -> Void)
  {
    // Only called on the event loop the result is delivered on.
    nonisolated(unsafe) let yield = yield
    let module = MacroCore.shared.retain()
    let loop   = module.fallbackEventLoop(loop)

    NIOThreadPool.singleton.submit { state in
      let result : Result<[ LookupAddress ], DNSError>
      if case .active = state {
        do throws(DNSError) {
          result = .success(try getAddresses(of: hostname, family: family))
        }
        catch { result = .failure(error) }
      }
      else {
        result = .failure(DNSError(code: .CANCELLED, operation: .lookup,
                                   hostname: hostname))
      }

      loop.execute {
        switch result {
          case .success(let addresses) : yield(nil, addresses)
          case .failure(let error)     : yield(error, nil)
        }
        module.release()
      }
    }
  }

  /**
   * Resolves a host name to all addresses using `getaddrinfo`.
   *
   * ```swift
   * dns.lookupAll("zeezide.de", 6) { error, addresses in
   *   for entry in addresses ?? [] { console.log(entry.address) }
   *   // 2001:db8::1
   * }
   * ```
   *
   * - Parameters:
   *   - loop:      EventLoop.
   *   - hostname:  Hostname (e.g. `zeezide.de`).
   *   - family:    `0` (any), `4` or `6`.
   *   - yield:     ``DNSError`` or the addresses.
   */
  func lookupAll(on loop : EventLoop? = nil, _ hostname: String, _ family: Int,
                 yield   : @escaping ( DNSError?, [LookupAddress]? ) -> Void)
  {
    if let family = AddressFamily(rawValue: family) {
      lookupAll(on: loop, hostname, family, yield: yield)
    }
    else {
      yield(DNSError(code: .BADFAMILY, operation: .lookup, hostname: hostname),
            nil)
    }
  }

  /// The address family of a `dns.lookup` (Node like shim).
  enum AddressFamily: Int, Hashable, CustomStringConvertible, Sendable {

    /// Both IPv4 and IPv6, the default of `dns.lookup`.
    case any  = 0
    case ipV4 = 4
    case ipV6 = 6

    @inlinable public var description : String {
      switch self {
        case .any  : "any"
        case .ipV4 : "IPv4"
        case .ipV6 : "IPv6"
      }
    }
  }

  /// An address and its ``AddressFamily`` (`127.0.0.1`/`.ipV4`).
  struct LookupAddress: Hashable, CustomStringConvertible, Sendable {

    /// The address (e.g. `127.0.0.1` or `::1`)
    public var address : String

    /// ``AddressFamily`` (ipV4/ipV6)
    public var family  : AddressFamily

    @inlinable public init(address: String, family: AddressFamily) {
      self.address = address
      self.family  = family
    }

    @inlinable public var description : String { "\(address)(\(family))" }
  }
}

/// The blocking part of `lookup`.
func getAddresses(of hostname: String, family: DNSModule.AddressFamily)
       throws(DNSError) -> [ DNSModule.LookupAddress ]
{
  func failure(_ code: DNSError.Code) -> DNSError {
    DNSError(code: code, operation: .lookup, hostname: hostname)
  }

  var hints = addrinfo()
  switch family {
    case .any  : hints.ai_family = AF_UNSPEC
    case .ipV4 : hints.ai_family = AF_INET
    case .ipV6 : hints.ai_family = AF_INET6
  }
  // W/o a socket type every address is reported once per type.
  #if canImport(Glibc)
    hints.ai_socktype = Int32(SOCK_STREAM.rawValue)
  #else
    hints.ai_socktype = SOCK_STREAM
  #endif

  var info : UnsafeMutablePointer<addrinfo>?
  let rc = getaddrinfo(hostname, nil, &hints, &info)
  defer { if let info { freeaddrinfo(info) } }
  guard rc == 0 else {
    switch rc {
      case EAI_NONAME : throw failure(.NOTFOUND)
      case EAI_AGAIN  : throw failure(.EAI_AGAIN)
      default         : throw failure(.EAI_FAIL)
    }
  }

  var addresses = [ DNSModule.LookupAddress ]()
  var cursor    = info
  while let entry = cursor {
    defer { cursor = entry.pointee.ai_next }
    guard let raw = entry.pointee.ai_addr else { continue }

    let address : SocketAddress
    switch entry.pointee.ai_family {
      case AF_INET:
        address = raw.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
          SocketAddress($0.pointee, host: hostname)
        }
      case AF_INET6:
        address = raw.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
          SocketAddress($0.pointee, host: hostname)
        }
      default:
        continue
    }
    guard let ip = address.ipAddress else { continue }

    let result = DNSModule
      .LookupAddress(address: ip,
                     family: address.protocol == .inet6 ? .ipV6 : .ipV4)
    if !addresses.contains(result) { addresses.append(result) }
  }

  guard !addresses.isEmpty else { throw failure(.NOTFOUND) }
  
  return addresses
}
