#!/usr/bin/swift sh
import Macro          // Macro-swift/Macro
import MacroDNSServer // Macro-swift/MacroDNS

if process.argv.contains("--help") || process.argv.contains("-h") {
  print(process.argv.first ?? "dns-server.swift", "[port]")
  process.exit()
}

let port = CommandLine.arguments.dropFirst().first.flatMap { Int($0) } ?? 5333

let records : [ String : [ DNSRecord.Data ] ] = [
  "zeezide.de": [
    .a("127.0.0.1"), .aaaa("::1"), .txt("v=spf1 -all"),
    .mx(10, "mail.zeezide.de")
  ],
  "mail.zeezide.de" : [ .a("127.0.0.2") ],
  "www.zeezide.de"  : [ .cname("zeezide.de") ],
  "big.zeezide.de"  : (1...100).map { .a("10.0.0.\($0)") }
]

let server = dns.createServer { req, send, rinfo in
  var res = Packet.createResponseFromRequest(req)
  res.flags.insert(.authoritative)

  guard let question = req.questions.first else { return send(res) }
  console.log("\(rinfo): \(question.kind) \(question.name)")

  var name = Packet.canonicalName(question.name)
  guard records[name] != nil else {
    res.responseCode = .nameError
    return send(res)
  }

  if question.kind != .cname, case .cname(let target)? = records[name]?.first {
    res.answer(name, .cname(target))
    name = Packet.canonicalName(target)
  }
  for data in records[name] ?? []
    where question.kind == .any || data.kind == question.kind
  {
    res.answer(name, data)
  }

  send(res)
}

server
  .onListening { server in
    print("DNS server listening on", server.address?.description ?? "-")
    print()
    print("Try:")
    let dig = "dig @127.0.0.1 -p \(server.address?.port ?? port)"
    for ( args, comment ) in [
      ( "zeezide.de",      "# A over UDP"         ),
      ( "zeezide.de +tcp", "# Over TCP"           ),
      ( "zeezide.de MX",   ""                     ),
      ( "zeezide.de TXT",  ""                     ),
      ( "www.zeezide.de",  "# CNAME"              ),
      ( "big.zeezide.de",  "# too large for UDP"  ),
      ( "nope.zeezide.de", "# NXDOMAIN"           )
    ]
    {
      var pad : String { String(repeating: " ", count: max(1, 16-args.count)) }
      let padding = comment.isEmpty ? "" : pad
      print("  \(dig) \(args)\(padding)\(comment)")
    }
    print("")
  }
  .onError { error in
    console.error("Server error:", error)
  }
  .listen(port)
