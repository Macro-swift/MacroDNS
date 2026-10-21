//
//  Lookup+Async.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

public extension DNSModule {

  /**
   * Resolves a host name to its first address using `getaddrinfo`.
   *
   * ```swift
   * let first = try await dns.lookup("zeezide.de")
   * console.log("address:", first.address, "family:", first.family)
   * // address: 192.0.2.1 family: IPv4
   * ```
   *
   * - Parameters:
   *   - hostname: Hostname (e.g. `zeezide.de`).
   *   - family:   ``AddressFamily`` (def: both).
   * - Returns:    The address and its family.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func lookup(_ hostname: String, _ family: AddressFamily = .any)
         async throws -> LookupAddress
  {
    let addresses = try await lookupAll(hostname, family)
    guard let first = addresses.first else {
      throw DNSError(code: .NOTFOUND, operation: .lookup, hostname: hostname)
    }
    return first
  }

  /**
   * Resolves a host name to its first address using `getaddrinfo`.
   *
   * ```swift
   * let first = try await dns.lookup("zeezide.de", 4)
   * console.log("address:", first.address) // address: 192.0.2.1
   * ```
   *
   * - Parameters:
   *   - hostname: Hostname (e.g. `zeezide.de`).
   *   - family:   `0` (any), `4` or `6`.
   * - Returns:    The address and its family.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func lookup(_ hostname: String, _ family: Int) async throws -> LookupAddress {
    guard let family = AddressFamily(rawValue: family) else {
      throw DNSError(code: .BADFAMILY, operation: .lookup, hostname: hostname)
    }
    return try await lookup(hostname, family)
  }

  /**
   * Resolves a host name to all addresses using `getaddrinfo`.
   *
   * ```swift
   * let addresses = try await dns.lookupAll("zeezide.de")
   * for entry in addresses { console.log(entry.family, entry.address) }
   * // IPv4 192.0.2.1
   * // IPv6 2001:db8::1
   * ```
   *
   * - Parameters:
   *   - hostname: Hostname (e.g. `zeezide.de`).
   *   - family:   ``AddressFamily`` (def: both).
   * - Returns:    The addresses.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func lookupAll(_ hostname: String, _ family: AddressFamily = .any)
         async throws -> [ LookupAddress ]
  {
    try await asyncValue { lookupAll(hostname, family, yield: $0) }
  }

  /**
   * Resolves a host name to all addresses using `getaddrinfo`.
   *
   * ```swift
   * let addresses = try await dns.lookupAll("zeezide.de", 6)
   * for entry in addresses { console.log(entry.address) } // 2001:db8::1
   * ```
   *
   * - Parameters:
   *   - hostname: Hostname (e.g. `zeezide.de`).
   *   - family:   `0` (any), `4` or `6`.
   * - Returns:    The addresses.
   * - Throws:     ``DNSError``.
   */
  @inlinable
  func lookupAll(_ hostname: String, _ family: Int)
    async throws -> [ LookupAddress ]
  {
    guard let family = AddressFamily(rawValue: family) else {
      throw DNSError(code: .BADFAMILY, operation: .lookup, hostname: hostname)
    }
    return try await lookupAll(hostname, family)
  }
}
