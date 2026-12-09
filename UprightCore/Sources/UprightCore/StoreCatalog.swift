public enum StoreCatalog {
    public static let yearly = "com.keremsekerci.footfall.pro.yearly"
    public static let monthly = "com.keremsekerci.footfall.pro.monthly"
    /// One payment, no renewal. A non-consumable, so it stays in `Transaction.currentEntitlements`.
    public static let lifetime = "com.keremsekerci.footfall.pro.lifetime"
    public static let all = [yearly, monthly, lifetime]

    /// Yearly is the plan the paywall selects first. Lifetime comes last.
    public static func ordered(_ productIDs: [String]) -> [String] {
        productIDs.sorted { rank($0) < rank($1) }
    }

    public static func rank(_ productID: String) -> Int {
        switch productID {
        case yearly: 0
        case monthly: 1
        case lifetime: 2
        default: 3
        }
    }
}
