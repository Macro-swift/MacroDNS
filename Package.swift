// swift-tools-version:6.3

import PackageDescription

let package = Package(

  name: "MacroDNS",

  platforms: [ .macOS(.v26), .iOS(.v26), .visionOS(.v26) ],

  products: [
    .library(name: "MacroDNS",  targets: [ "MacroDNS"  ]),
  ],

  dependencies: [
    .package(url: "https://github.com/Macro-swift/Macro.git", from: "1.0.66"),
    .package(url: "https://github.com/apple/swift-nio",       from: "2.97.0"),
    .package(url: "https://github.com/SwiftNIOExtras/swift-nio-dns.git",
             from: "0.1.0")
  ],

  targets: [
    .target(name: "MacroDNS",
            dependencies: [
              .product(name: "MacroCore",             package: "Macro"),
              .product(name: "fs",                    package: "Macro"),
              .product(name: "NIOCore",               package: "swift-nio"),
              .product(name: "NIOPosix",              package: "swift-nio"),
              .product(name: "NIOConcurrencyHelpers", package: "swift-nio"),
              .product(name: "NIODNS",                package: "swift-nio-dns"),
              .product(name: "NIODNSClient",          package: "swift-nio-dns")
            ],
            swiftSettings: [ .swiftLanguageMode(.v6) ]),

  ]
)
