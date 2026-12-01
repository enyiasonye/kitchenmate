public enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case recipes, plan, groceries, settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .recipes: "Recipes"
        case .plan: "Plan"
        case .groceries: "Groceries"
        case .settings: "Settings"
        }
    }

    public var systemImage: String {
        switch self {
        case .recipes: "book"
        case .plan: "calendar"
        case .groceries: "cart"
        case .settings: "gearshape"
        }
    }
}
