import AlarmKit

/// Metadata type AlarmKit requires on every alarm. This app does not put a countdown on the alarm, so the type stays empty.
struct UprightMetadata: AlarmMetadata, Sendable {}
