//
//  DNSModule+AddressInfo.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import enum NIOCore.SocketAddress
import MacroDNS

public extension DNSModule {

  /// Small struct for the `rinfo` parameter in the server closure (the client).
  struct AddressInfo: Hashable, Sendable, CustomStringConvertible {
    // This should probably go somewhere into Macro itself.
    // We could do those as extensions on `SocketAddress`, but that seems a
    // little gross. So for now have this small extra struct for the DNS mod.

    /// The IP address, e.g. `127.0.0.1`.
    public let address : String

    /// `IPv4`, `IPv6`, `unix`
    public let family  : String

    /// The port, `0` for a `unix` socket.
    public let port    : Int

    init(_ address: SocketAddress) {
      switch address {
        case .v4               : family = "IPv4"
        case .v6               : family = "IPv6"
        case .unixDomainSocket : family = "unix"
      }
      self.address = address.ipAddress ?? address.pathname ?? ""
      self.port    = address.port      ?? 0
    }

    @inlinable public var description : String {
      switch family {
        case "IPv6" : "[\(address)]:\(port)"
        case "unix" : address
        default     : "\(address):\(port)"
      }
    }
  }
}
