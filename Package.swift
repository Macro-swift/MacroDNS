// swift-tools-version:6.3

import PackageDescription

let package = Package(

  name: "MacroDNS",

  platforms: [ .macOS(.v26), .iOS(.v26), .visionOS(.v26) ],

  products: [
    .library(name: "MacroDNS",       targets: [ "MacroDNS"       ]),
    .library(name: "MacroDNSServer", targets: [ "MacroDNSServer" ])
  ],

  dependencies: [
    .package(url: "https://github.com/Macro-swift/Macro.git", from: "1.0.74"),
    .package(url: "https://github.com/apple/swift-nio",       from: "2.97.0"),
    .package(url: "https://github.com/apple/swift-log.git",   from: "1.4.4"),
    .package(url: "https://github.com/SwiftNIOExtras/swift-nio-dns.git",
             from: "0.1.1")
  ],

  targets: [
    .target(name: "MacroDNS",
            dependencies: [
              .product(name: "MacroCore",             package: "Macro"),
              .product(name: "fs",                    package: "Macro"),
              .product(name: "NIOCore",               package: "swift-nio"),
              .product(name: "NIOPosix",              package: "swift-nio"),
              .product(name: "NIODNS",                package: "swift-nio-dns"),
              .product(name: "NIODNSClient",          package: "swift-nio-dns")
            ],
            swiftSettings: [ .swiftLanguageMode(.v6) ]),

    .target(name: "MacroDNSServer",
            dependencies: [
              "MacroDNS",
              .product(name: "MacroCore",    package: "Macro"),
              .product(name: "Logging",      package: "swift-log"),
              .product(name: "NIOCore",      package: "swift-nio"),
              .product(name: "NIODNS",       package: "swift-nio-dns"),
              .product(name: "NIODNSServer", package: "swift-nio-dns")
            ],
            swiftSettings: [ .swiftLanguageMode(.v6) ]),

    .testTarget(name: "MacroDNSTests",
                dependencies: [
                  "MacroDNS",
                  .product(name: "NIODNS",       package: "swift-nio-dns"),
                  .product(name: "NIODNSClient", package: "swift-nio-dns"),
                  .product(name: "NIODNSServer", package: "swift-nio-dns")
                ],
                swiftSettings: [ .swiftLanguageMode(.v6) ]),

    .testTarget(name: "MacroDNSServerTests",
                dependencies: [
                  "MacroDNSServer", "MacroDNS",
                  .product(name: "Logging", package: "swift-log")
                ],
                swiftSettings: [ .swiftLanguageMode(.v6) ])
  ]
)
