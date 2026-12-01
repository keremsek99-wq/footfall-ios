public enum StoreCatalog {
    public static let yearly = "app.upright.pro.yearly"
    public static let monthly = "app.upright.pro.monthly"
    public static let all = [yearly, monthly]

    /// Yearly is the plan the paywall selects first.
    public static func ordered(_ productIDs: [String]) -> [String] {
        productIDs.sorted { rank($0) < rank($1) }
    }

    public static func rank(_ productID: String) -> Int {
        switch productID {
        case yearly: 0
        case monthly: 1
        default: 2
        }
    }
}
