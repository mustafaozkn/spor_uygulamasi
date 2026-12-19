import Foundation

/// Ekran görüntüsü için demo modu (yalnızca DEBUG). `-SporTakipDemo <ekran>` argümanıyla açılır;
/// bellek içi veritabanında örnek veriyle çalışır, gerçek veriye ve Apple Health'e dokunmaz.
enum DemoScreen: String, Identifiable {
    case home, activity, history, progress, programs, report, stats, workout, exercise, profile, addActivity
    var id: String { rawValue }
}

enum DemoMode {
    static let argument = "-SporTakipDemo"

    static var screen: DemoScreen? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: argument) else { return nil }
        return i + 1 < args.count ? DemoScreen(rawValue: args[i + 1]) ?? .home : .home
        #else
        return nil
        #endif
    }

    static var isActive: Bool { screen != nil }
}
