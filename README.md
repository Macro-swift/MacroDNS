<h2>MacroDNS
  <img src="http://zeezide.com/img/macro/MacroExpressIcon128.png"
       align="right" width="100" height="100" />
</h2>

Node [dns module](https://nodejs.org/api/dns.html) like support for Macro.swift.

It has `dns.lookup` for `getaddrinfo` system lookups, and raw DNS things like
`dns.resolve4`, `dns.resolveMX` etc.

Also comes with a small DNS server (`dns.createServer`) which is intended for
TESTING purposes, do not use in production.

### Example

```swift
#!/usr/bin/swift sh
import Macro    // Macro-swift/Macro
import MacroDNS // Macro-swift/MacroDNS

dns.resolveMX("zeezide.de") { error, records in
  if let error, error.code == .NOTFOUND {
    return console.error("No such domain:", error.hostname)
  }
  for record in records ?? [] {
    console.log(record.priority, record.exchange)
  }
}

dns.lookup("localhost") { error, address, family in // getaddrinfo
  console.log("Localhost:", address ?? "-", family ?? .any)
}
```


### Small DNS test server

Like the npm [dns2](https://www.npmjs.com/package/dns2).
It is made for tests and development, do not use in PROD!

```swift
#!/usr/bin/swift sh
import Macro          // Macro-swift/Macro
import MacroDNSServer // Macro-swift/MacroDNS

dns.createServer { req, send, rinfo in
  var res = Packet.createResponseFromRequest(req)
  for question in req.questions where question.kind == .a {
    res.answer(question, .a("127.0.0.1"))
  }
  send(res)
}
.onListening { server in
  console.log("DNS server on", server.address?.description ?? "-")
}
.listen(5333)
```


### Who

**MacroDNS** is brought to you by
[Helge Heß](https://github.com/helje5/) / [ZeeZide](https://zeezide.de).
We like feedback, GitHub stars, cool contract work, 
presumably any form of praise you can think of.

**Want to support my work**?
Buy an [app](https://zeezide.de/en/products/products.html).
You don't have to use it! 😀
