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

[Examples/dns-server.swift](Examples/dns-server.swift) is a small test server 
w/ a few fixed records that can be run w/ `swift-sh`, like:
```
helge@Zudo4 Examples % ./dns-server.swift
DNS server listening on 127.0.0.1:5333

Try:
  dig @127.0.0.1 -p 5333 zeezide.de      # A over UDP
  dig @127.0.0.1 -p 5333 zeezide.de +tcp # Over TCP
  dig @127.0.0.1 -p 5333 zeezide.de MX
  dig @127.0.0.1 -p 5333 zeezide.de TXT
  dig @127.0.0.1 -p 5333 www.zeezide.de  # CNAME
  dig @127.0.0.1 -p 5333 big.zeezide.de  # too large for UDP
  dig @127.0.0.1 -p 5333 nope.zeezide.de # NXDOMAIN

2026-10-21T17:49:23+0200 notice μ.console: [MacroCore] 127.0.0.1:59297: A zeezide.de
```
Hit it w/ dig:
```
helge@Zudo4 ~ % dig @127.0.0.1 -p 5333 zeezide.de

; <<>> DiG 9.10.6 <<>> @127.0.0.1 -p 5333 zeezide.de
; (1 server found)
;; global options: +cmd
;; Got answer:
;; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 56851
;; flags: qr aa rd; QUERY: 1, ANSWER: 1, AUTHORITY: 0, ADDITIONAL: 1
;; WARNING: recursion requested but not available

;; OPT PSEUDOSECTION:
; EDNS: version: 0, flags:; udp: 1232
;; QUESTION SECTION:
;zeezide.de.      IN  A

;; ANSWER SECTION:
zeezide.de.    300  IN  A  127.0.0.1

;; Query time: 1 msec
;; SERVER: 127.0.0.1#5333(127.0.0.1)
;; WHEN: Wed Oct 21 17:49:23 CEST 2026
;; MSG SIZE  rcvd: 55

```


### Who

**MacroDNS** is brought to you by
[Helge Heß](https://github.com/helje5/) / [ZeeZide](https://zeezide.de).
We like feedback, GitHub stars, cool contract work, 
presumably any form of praise you can think of.

**Want to support my work**?
Buy an [app](https://zeezide.de/en/products/products.html).
You don't have to use it! 😀
