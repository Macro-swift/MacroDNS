//
//  AsyncHelpers.swift
//  MacroDNS
//
//  Created by Helge Heß on 19.10.26.
//

/// Thrown if the callback gives neither error nor result. Never happens ;-)
@usableFromInline struct NoResultNoError: Swift.Error, Hashable, Sendable {
  @usableFromInline init() {}
}

@inlinable
func asyncValue<T>(_ body: ( @escaping ( DNSError?, T? ) -> Void ) -> Void)
  async throws -> T
  where T: Sendable
{
  try await withCheckedThrowingContinuation { continuation in
    body { error, value in
      // Theoretically we could also get both, unsupported by async/await.
      if      let error { continuation.resume(throwing:  error) }
      else if let value { continuation.resume(returning: value) }
      else {
        assertionFailure("MacroDNS callback yielded neither value nor error?!")
        continuation.resume(throwing: NoResultNoError())
      }
    }
  }
}
