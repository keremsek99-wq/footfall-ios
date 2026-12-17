/// Lost and found: every won morning, Yorgan drops one thing while running away.
/// The things come in a fixed order, so the count of wins is the whole state.
public enum LostAndFound {
    public static let total = 30

    /// How many things have been found after this many wins.
    public static func found(wins: Int) -> Int {
        min(max(wins, 0), total)
    }

    /// The index of the thing a new win just found, or nil when the win found nothing new
    /// (the same morning counted twice, or the collection already complete).
    public static func newlyFound(winsBefore: Int, winsAfter: Int) -> Int? {
        guard winsAfter > winsBefore, winsAfter >= 1, winsAfter <= total else { return nil }
        return winsAfter - 1
    }

    /// Wins for someone who used the app before the counter existed: one per recorded morning.
    public static func startingWins(recordedMornings: Int, streak: Int) -> Int {
        max(recordedMornings, streak, 0)
    }
}
