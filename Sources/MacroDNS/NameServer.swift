//
//  NameServer.swift
//  MacroDNS
//
//  Created by Helge Hess.
//  Copyright © 2026 ZeeZide GmbH. All rights reserved.
//

import enum NIOCore.SocketAddress
import fs

/// A name server (address).
struct NameServer: Hashable, CustomStringConvertible {

  static let defaultPort = 53

  let address : SocketAddress

  /// The IP address as it was given, incl. the zone of a link local one.
  let host    : String

  init?(_ string: String) {
    let host : Substring
    var port = Self.defaultPort

    if string.hasPrefix("[") {
      guard let end = string.firstIndex(of: "]") else { return nil }
      host = string[string.index(after: string.startIndex)..<end]
      let rest = string[string.index(after: end)...]
      if !rest.isEmpty {
        guard rest.hasPrefix(":"), let value = Int(rest.dropFirst()) else {
          return nil
        }
        port = value
      }
    }
    else if let colon = string.firstIndex(of: ":"),
            string.filter({ $0 == ":" }).count == 1 // exactly one: IPv4+port
    {
      host = string[..<colon]
      guard let value = Int(string[string.index(after: colon)...]) else {
        return nil
      }
      port = value
    }
    else {
      host = Substring(string)
    }

    guard (1...65535).contains(port),
          let address = try? SocketAddress(ipAddress: String(host), port: port)
     else { return nil }

    self.address = address
    self.host    = String(host)
  }

  var isIPv6 : Bool {
    switch address {
      case .v6(_)               : true
      case .v4(_)               : false
      case .unixDomainSocket(_) : false
    }
  }

  var description : String {
    guard let port = address.port, port != Self.defaultPort else {
      return host
    }
    return isIPv6 ? "[\(host)]:\(port)" : "\(host):\(port)"
  }

  // Sync load of Resolv.conf
  static func load(_ path: String = "/etc/resolv.conf") -> [ NameServer ] {
    /// The server used when the file is missing or lists none, as libc does.
    let fallbackServer = "127.0.0.1"

    func parse(_ contents: String) -> [ NameServer ] {
      var servers = [ NameServer ]()
      for line in contents.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
        // `#` and `;` start a comment
        let text  = line.prefix(while: { $0 != "#" && $0 != ";" })
        let words = text.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard words.count >= 2, words[0] == "nameserver",
              let server = NameServer(String(words[1])),
              !servers.contains(server) else { continue }

        servers.append(server)
      }
      return servers
    }

    var servers = [ NameServer ]()

    if (try? fs.accessSync(path)) != nil,
       let contents = fs.readFileSync(path, "utf8")
    {
      servers = parse(contents)
    }
    
    if servers.isEmpty, let fallback = NameServer(fallbackServer) {
      servers.append(fallback)
    }

    return servers
  }
}
