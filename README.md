<h2>MacroDNS
  <img src="http://zeezide.com/img/macro/MacroExpressIcon128.png"
       align="right" width="100" height="100" />
</h2>

Node [dns module](https://nodejs.org/api/dns.html) like support for Macro.swift.

It has `dns.lookup` for `getaddrinfo` system lookups, and raw DNS things like
`dns.resolve4`, `dns.resolveMX` etc.

Also comes with a small DNS server (`dns2`) which is intended for TESTING 
purposes, do not use in production.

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



### Who

**MacroDNS** is brought to you by
[Helge Heß](https://github.com/helje5/) / [ZeeZide](https://zeezide.de).
We like feedback, GitHub stars, cool contract work, 
presumably any form of praise you can think of.

**Want to support my work**?
Buy an [app](https://zeezide.de/en/products/products.html).
You don't have to use it! 😀
