import SwiftUI
#if canImport(WidgetKit)
import WidgetKit

/// Ready-to-wire WidgetKit Home Screen Widget showing today's Daily Challenge,
/// current Win Streak & Equipped Title! Add a Widget Extension target in Xcode
/// pointing to this file (and share an App Group if syncing across processes).
@available(iOS 17.0, *)
public struct HammerBrawlDailyEntry: TimelineEntry {
    public let date: Date
    public let dailyTitle: String
    public let dailySub: String
    public let streak: Int
    public let totalWins: Int
    public let equippedTitle: String
}

@available(iOS 17.0, *)
public struct HammerBrawlDailyProvider: TimelineProvider {
    public init() {}

    public func placeholder(in context: Context) -> HammerBrawlDailyEntry {
        HammerBrawlDailyEntry(
            date: Date(),
            dailyTitle: "LOW-GRAVITY SAHARA",
            dailySub: "0.65× Moon Gravity • Chaos Elements",
            streak: 3,
            totalWins: 12,
            equippedTitle: "Arena Sultan"
        )
    }

    public func getSnapshot(in context: Context, completion: @escaping (HammerBrawlDailyEntry) -> Void) {
        completion(loadEntry())
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<HammerBrawlDailyEntry>) -> Void) {
        let entry = loadEntry()
        let nextRefresh = Calendar.current.date(byAdding: .hour, value: 3, to: Date()) ?? Date().addingTimeInterval(10800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func loadEntry() -> HammerBrawlDailyEntry {
        let snap = UserDefaults.standard.dictionary(forKey: "com.hammerbrawl.widgetSnapshot.v1") as? [String: String]
        return HammerBrawlDailyEntry(
            date: Date(),
            dailyTitle: snap?["dailyTitle"] ?? "LOW-GRAVITY SAHARA",
            dailySub: snap?["dailySub"] ?? "Daily Challenge Live Now",
            streak: Int(snap?["streak"] ?? "0") ?? 0,
            totalWins: Int(snap?["wins"] ?? "0") ?? 0,
            equippedTitle: snap?["title"] ?? "Brawler"
        )
    }
}

@available(iOS 17.0, *)
public struct HammerBrawlWidgetView: View {
    public let entry: HammerBrawlDailyEntry

    public init(entry: HammerBrawlDailyEntry) {
        self.entry = entry
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("⚔️ HAMMER BRAWL")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(Color(red: 1.0, green: 0.82, blue: 0.40))
                Spacer()
                Text("🔥 \(entry.streak)")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundColor(.white)
            }
            Text(entry.dailyTitle)
                .font(.system(size: 14, weight: .black, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(2)
            Text(entry.dailySub)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.75))
                .lineLimit(2)
            Spacer(minLength: 0)
            HStack {
                Text("🏆 \(entry.totalWins) Wins")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .foregroundColor(Color(red: 0.39, green: 0.87, blue: 0.87))
                Spacer()
                Text(entry.equippedTitle)
                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                    .foregroundColor(Color(red: 1.0, green: 0.82, blue: 0.40))
            }
        }
        .padding(12)
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.07, blue: 0.12),
                    Color(red: 0.11, green: 0.10, blue: 0.22),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

@available(iOS 17.0, *)
public struct HammerBrawlDailyWidget: Widget {
    public let kind = "HammerBrawlDailyWidget"
    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HammerBrawlDailyProvider()) { entry in
            HammerBrawlWidgetView(entry: entry)
        }
        .configurationDisplayName("Hammer Brawl Daily")
        .description("Track today's Daily Challenge and your active Win Streak.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
#endif
