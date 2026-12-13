import Foundation
import SwiftUI

/// Supported in-app languages with natural, day-to-day gaming phrasing (never stiff/robotic).
public enum AppLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case en
    case ar
    case de
    case fr
    case es
    case tr
    case ja

    public var id: String { rawValue }

    public var nativeName: String {
        switch self {
        case .en: return "English"
        case .ar: return "العربية"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        case .tr: return "Türkçe"
        case .ja: return "日本語"
        }
    }

    public var flag: String {
        switch self {
        case .en: return "🇬🇧"
        case .ar: return "🇸🇦"
        case .de: return "🇩🇪"
        case .fr: return "🇫🇷"
        case .es: return "🇪🇸"
        case .tr: return "🇹🇷"
        case .ja: return "🇯🇵"
        }
    }

    public var isRTL: Bool { self == .ar }

    public var layoutDirection: LayoutDirection {
        isRTL ? .rightToLeft : .leftToRight
    }

    public static func detectDeviceDefault() -> AppLanguage {
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        for lang in AppLanguage.allCases {
            if preferred.hasPrefix(lang.rawValue) {
                return lang
            }
        }
        return .en
    }
}

public enum L10nKey: String, CaseIterable, Sendable {
    // Menu
    case appTitle
    case menuTagline
    case menuDescription
    case pill9P
    case pill3Teams
    case pillElemental
    case fighterNameLabel
    case fighterNamePlaceholder
    case friends
    case reconnectTitle
    case reconnectingTitle
    case onlineGameCenter
    case onlineGameCenterSub
    case hostNearby
    case hostNearbySub
    case joinNearby
    case joinNearbySub
    case soloBots
    case soloBotsSub

    // War Room / Lobby
    case menuBack
    case warRoom
    case onlineWarRoom
    case hostingArena
    case joinNearbyTitle
    case copied
    case addBot
    case fill9
    case shuffle
    case balance
    case botShort
    case heroLabel
    case weaponLabel
    case tapAIToCycle
    case arenaWorld
    case sixTiers
    case battleMode
    case matchFormat
    case startBrawl
    case waitingForHost
    case scanningHosts
    case scanningHostsHint
    case joinButton
    case youBadge

    // Controls & HUD
    case smash
    case heavy
    case hold
    case dash
    case jump
    case drop
    case alive
    case eliminatedSpectating
    case nextRound
    case newSeries
    case lobbyButton
    case waitingHostShort
    case lastStanding
    case seriesChampion
    case winningSquad
    case teamChampions
    case keyboardHints
    case languageLabel

    // Online & Friends Sheets
    case onlineHubTitle
    case retrySignIn
    case privateInviteRoom
    case privateInviteDesc
    case createCopyCode
    case joinByCode
    case joinByCodeDesc
    case joinRoom
    case quickMatchOnline
    case ranks
    case gameCenterFriends
    case addFriend
    case statusOnline
    case statusInLobby
    case statusInMatch
    case statusOffline
    case noFriendsYet
    case addFriendsHint
    case inviteButton
}

public final class LocalizationManager: ObservableObject, @unchecked Sendable {
    public static let shared = LocalizationManager()

    private static let storageKey = "HammerBrawl.AppLanguage"

    @Published public var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.storageKey)
        }
    }

    public init(initialLanguage: AppLanguage? = nil) {
        if let initialLanguage {
            self.language = initialLanguage
        } else if let saved = UserDefaults.standard.string(forKey: Self.storageKey),
                  let parsed = AppLanguage(rawValue: saved) {
            self.language = parsed
        } else {
            self.language = AppLanguage.detectDeviceDefault()
        }
    }

    public var isRTL: Bool { language.isRTL }
    public var layoutDirection: LayoutDirection { language.layoutDirection }

    public func t(_ key: L10nKey) -> String {
        Self.string(for: key, language: language)
    }

    public func heroName(_ style: FighterStyle) -> String {
        Self.heroDisplayName(style, language: language)
    }

    public func weaponName(_ weapon: GoldWeaponKind) -> String {
        Self.elementalWeaponName(weapon, language: language)
    }

    public func teamModeLabel(_ mode: TeamMode) -> String {
        switch (language, mode) {
        case (.ar, .freeForAll): return "الكل ضد الكل"
        case (.ar, .twoTeams): return "فريقين"
        case (.ar, .threeTeams): return "٣ فرق"
        case (.de, .freeForAll): return "Alle vs. Alle"
        case (.de, .twoTeams): return "2 Teams"
        case (.de, .threeTeams): return "3 Teams"
        case (.fr, .freeForAll): return "Chacun pour soi"
        case (.fr, .twoTeams): return "2 Équipes"
        case (.fr, .threeTeams): return "3 Équipes"
        case (.es, .freeForAll): return "Todos vs Todos"
        case (.es, .twoTeams): return "2 Equipos"
        case (.es, .threeTeams): return "3 Equipos"
        case (.tr, .freeForAll): return "Herkes Tek"
        case (.tr, .twoTeams): return "2 Takım"
        case (.tr, .threeTeams): return "3 Takım"
        case (.ja, .freeForAll): return "バトルロイヤル"
        case (.ja, .twoTeams): return "2チーム"
        case (.ja, .threeTeams): return "3チーム"
        default: return mode.label
        }
    }

    public func seriesModeLabel(_ mode: MatchSeriesMode) -> String {
        switch (language, mode) {
        case (.ar, .single): return "جولة واحدة"
        case (.ar, .firstTo3): return "الأول لـ ٣"
        case (.ar, .firstTo5): return "الأول لـ ٥"
        case (.de, .single): return "1 Runde"
        case (.de, .firstTo3): return "Bis 3 Siege"
        case (.de, .firstTo5): return "Bis 5 Siege"
        case (.fr, .single): return "1 Manche"
        case (.fr, .firstTo3): return "Premier à 3"
        case (.fr, .firstTo5): return "Premier à 5"
        case (.es, .single): return "1 Ronda"
        case (.es, .firstTo3): return "Primero a 3"
        case (.es, .firstTo5): return "Primero a 5"
        case (.tr, .single): return "1 Tur"
        case (.tr, .firstTo3): return "3'te Biter"
        case (.tr, .firstTo5): return "5'te Biter"
        case (.ja, .single): return "1本勝負"
        case (.ja, .firstTo3): return "3本先取"
        case (.ja, .firstTo5): return "5本先取"
        default: return mode.label
        }
    }

    public static func heroDisplayName(_ style: FighterStyle, language: AppLanguage) -> String {
        guard language == .ar else { return style.displayName }
        switch style {
        case .saudi: return "سعودي"
        case .emirati: return "إماراتي"
        case .kuwaiti: return "كويتي"
        case .qatari: return "قطري"
        case .bahraini: return "بحريني"
        case .omani: return "عُماني"
        case .yemeni: return "يمني"
        case .syrian: return "سوري"
        case .jordanian: return "أردني"
        case .palestinian: return "فلسطيني"
        case .lebanese: return "لبناني"
        case .iraqi: return "عراقي"
        case .egyptian: return "مصري"
        case .sudanese: return "سوداني"
        case .moroccan: return "مغربي"
        case .algerian: return "جزائري"
        case .tunisian: return "تونسي"
        case .libyan: return "ليبي"
        case .mauritanian: return "موريتاني"
        case .somali: return "صومالي"
        case .djiboutian: return "جيبوتي"
        case .comorian: return "قمري"
        }
    }

    public static func elementalWeaponName(_ weapon: GoldWeaponKind, language: AppLanguage) -> String {
        switch (language, weapon) {
        case (.ar, .goldAxe): return "فأس اللهب"
        case (.ar, .goldScimitar): return "رمح البرق"
        case (.ar, .goldHalberd): return "رمح الطوفان"
        case (.ar, .goldMace): return "سيف الإعصار"
        case (.ar, .goldHammer): return "مطرقة الكسوف"
        case (.de, .goldAxe): return "FLAMMENAXT"
        case (.de, .goldScimitar): return "BLITZSPEER"
        case (.de, .goldHalberd): return "FLUT-HELLEBARDE"
        case (.de, .goldMace): return "STURMKLINGE"
        case (.de, .goldHammer): return "EKLIPSEN-HAMMER"
        case (.fr, .goldAxe): return "HACHE INFERNO"
        case (.fr, .goldScimitar): return "TRIDENT FOUDRE"
        case (.fr, .goldHalberd): return "HALLEBARDE MARÉE"
        case (.fr, .goldMace): return "LAME CYCLONE"
        case (.fr, .goldHammer): return "MARTEAU ÉCLIPSE"
        case (.es, .goldAxe): return "HACHA INFERNAL"
        case (.es, .goldScimitar): return "TRIDENTE RAYO"
        case (.es, .goldHalberd): return "ALABARDA MAREA"
        case (.es, .goldMace): return "SABLE CICLÓN"
        case (.es, .goldHammer): return "MAZO ECLIPSE"
        case (.tr, .goldAxe): return "ALEV BALTASI"
        case (.tr, .goldScimitar): return "YILDIRIM MIZRAĞI"
        case (.tr, .goldHalberd): return "DALGA KARGISI"
        case (.tr, .goldMace): return "KASIRGA KILICI"
        case (.tr, .goldHammer): return "TUTULMA ÇEKİCİ"
        case (.ja, .goldAxe): return "炎獄アックス"
        case (.ja, .goldScimitar): return "雷撃トライデント"
        case (.ja, .goldHalberd): return "激流ハルバード"
        case (.ja, .goldMace): return "疾風サイクロン"
        case (.ja, .goldHammer): return "王冠エクリプス"
        default: return weapon.displayName
        }
    }

    public static func string(for key: L10nKey, language: AppLanguage) -> String {
        switch language {
        case .en: return en[key] ?? key.rawValue
        case .ar: return ar[key] ?? en[key] ?? key.rawValue
        case .de: return de[key] ?? en[key] ?? key.rawValue
        case .fr: return fr[key] ?? en[key] ?? key.rawValue
        case .es: return es[key] ?? en[key] ?? key.rawValue
        case .tr: return tr[key] ?? en[key] ?? key.rawValue
        case .ja: return ja[key] ?? en[key] ?? key.rawValue
        }
    }

    // MARK: - Natural Day-to-Day Translations (7 Languages)

    private static let en: [L10nKey: String] = [
        .appTitle: "HAMMER BRAWL",
        .menuTagline: "22 ARABIAN HEROES • 5 WORLDS • 5 ELEMENTS",
        .menuDescription: "Battle up to 9 players (FFA or up to 3 custom teams) across 5 massive 6-tier worlds. Grab 5 Elemental Weapons, clash in choke points, and survive 10 hits (5 vs Elemental) to win.",
        .pill9P: "Up to 9P",
        .pill3Teams: "3 Teams",
        .pillElemental: "5 Elements",
        .fighterNameLabel: "FIGHTER NAME",
        .fighterNamePlaceholder: "Enter name",
        .friends: "Friends",
        .reconnectTitle: "RECONNECT TO MATCH",
        .reconnectingTitle: "RECONNECTING...",
        .onlineGameCenter: "ONLINE • GAME CENTER",
        .onlineGameCenterSub: "Play online up to 9P • Invite Codes, Friends & Reconnect",
        .hostNearby: "HOST NEARBY ARENA",
        .hostNearbySub: "Local Wi-Fi & Bluetooth multiplayer (up to 9P w/ bots)",
        .joinNearby: "JOIN NEARBY ARENA",
        .joinNearbySub: "Discover & join a friend's live room nearby",
        .soloBots: "SOLO BRAWL VS BOTS",
        .soloBotsSub: "Fight up to 8 smart bots across all 5 huge worlds",
        .menuBack: "MENU",
        .warRoom: "WAR ROOM",
        .onlineWarRoom: "ONLINE WAR ROOM",
        .hostingArena: "HOSTING ARENA",
        .joinNearbyTitle: "JOIN NEARBY ARENA",
        .copied: "COPIED!",
        .addBot: "ADD BOT",
        .fill9: "Fill 9",
        .shuffle: "Shuffle",
        .balance: "Balance",
        .botShort: "Bot",
        .heroLabel: "HERO",
        .weaponLabel: "HAMMER",
        .tapAIToCycle: "Tap AI card to cycle",
        .arenaWorld: "ARENA WORLD",
        .sixTiers: "6 TIERS",
        .battleMode: "BATTLE MODE",
        .matchFormat: "MATCH FORMAT",
        .startBrawl: "START BRAWL",
        .waitingForHost: "Waiting for Host to launch...",
        .scanningHosts: "Scanning Wi-Fi & Bluetooth for nearby hosts...",
        .scanningHostsHint: "Ask a friend nearby to tap HOST NEARBY ARENA on their iPhone or iPad.",
        .joinButton: "JOIN",
        .youBadge: "YOU",
        .smash: "SMASH",
        .heavy: "HEAVY!",
        .hold: "HOLD",
        .dash: "DASH",
        .jump: "JUMP",
        .drop: "DROP",
        .alive: "ALIVE",
        .eliminatedSpectating: "ELIMINATED — SPECTATING",
        .nextRound: "NEXT ROUND",
        .newSeries: "NEW SERIES",
        .lobbyButton: "LOBBY",
        .waitingHostShort: "Waiting for host...",
        .lastStanding: "LAST BRAWLER STANDING",
        .seriesChampion: "FORGE SERIES CHAMPION",
        .winningSquad: "WINNING SQUAD",
        .teamChampions: "TEAM SERIES CHAMPIONS",
        .keyboardHints: "A/D Move • W/Space Jump • S Drop • Hold J Smash • Shift Dash",
        .languageLabel: "Language",
        .onlineHubTitle: "ONLINE • APPLE GAME CENTER",
        .retrySignIn: "Retry Sign-In",
        .privateInviteRoom: "PRIVATE INVITE ROOM",
        .privateInviteDesc: "Creates a 6-character code (like K7M-4Q2) so only friends with the code join your room.",
        .createCopyCode: "CREATE & COPY CODE",
        .joinByCode: "JOIN BY INVITE CODE",
        .joinByCodeDesc: "Type your friend's 6-character code to jump right into their lobby or reconnect.",
        .joinRoom: "JOIN ROOM",
        .quickMatchOnline: "QUICK MATCH ONLINE (UP TO 9P)",
        .ranks: "RANKS",
        .gameCenterFriends: "GAME CENTER FRIENDS",
        .addFriend: "Add Friend",
        .statusOnline: "Online",
        .statusInLobby: "In Lobby",
        .statusInMatch: "In Match",
        .statusOffline: "Offline",
        .noFriendsYet: "No Game Center friends found yet",
        .addFriendsHint: "Tap \"Add Friend\" above to open Apple Game Center and add friends by Apple ID or nickname.",
        .inviteButton: "INVITE",
    ]

    // Natural, authentic everyday gaming Arabic (لا ترجمة حرفية مملة — لغة ألعاب حماسية طبيعية!)
    private static let ar: [L10nKey: String] = [
        .appTitle: "هامر برول",
        .menuTagline: "٢٢ بطل عربي • ٥ عوالم • ٥ أسلحة خارقة",
        .menuDescription: "تحدّى حتى ٩ لاعبين (الكل ضد الكل أو ٣ فرق) في ٥ ساحات ضخمة متعددة الطوابق. الحق الأسلحة الأسطورية واصمد ١٠ ضربات (أو ٥ ضد الأسطورية) عشان تفوز!",
        .pill9P: "حتى ٩ لاعبين",
        .pill3Teams: "٣ فرق",
        .pillElemental: "٥ عناصر",
        .fighterNameLabel: "اسم المقاتل",
        .fighterNamePlaceholder: "اكتب اسمك هنا",
        .friends: "الأصدقاء",
        .reconnectTitle: "ارجع للمباراة",
        .reconnectingTitle: "جاري الرجوع...",
        .onlineGameCenter: "أونلاين • Game Center",
        .onlineGameCenterSub: "العب أونلاين حتى ٩ لاعبين • كود دعوة، أصدقاء ورجوع سريع",
        .hostNearby: "افتح غرفة قريبة",
        .hostNearbySub: "لعب جماعي مع أصحابك على الواي فاي والبلوتوث",
        .joinNearby: "ادخل غرفة قريبة",
        .joinNearbySub: "دوّر على غرفة صاحبك القريبة وادخل على طول",
        .soloBots: "لعب فردي ضد البوتات",
        .soloBotsSub: "تحدّى حتى ٨ بوتات ذكية في الـ ٥ عوالم",
        .menuBack: "القائمة",
        .warRoom: "غرفة القتال",
        .onlineWarRoom: "غرفة الأونلاين",
        .hostingArena: "غرفتك جاهزة",
        .joinNearbyTitle: "دخول غرفة قريبة",
        .copied: "تم النسخ!",
        .addBot: "إضافة بوت",
        .fill9: "كمّل ٩",
        .shuffle: "تبديل عشوائي",
        .balance: "توازن الفرق",
        .botShort: "بوت",
        .heroLabel: "البطل",
        .weaponLabel: "المطرقة",
        .tapAIToCycle: "اضغط على أي بوت لتغييره",
        .arenaWorld: "ساحة القتال",
        .sixTiers: "٦ طوابق",
        .battleMode: "نظام اللعب",
        .matchFormat: "عدد الجولات",
        .startBrawl: "ابدأ المعركة!",
        .waitingForHost: "بانتظار صاحب الغرفة يبدأ...",
        .scanningHosts: "ندوّر على غرف قريبة بالواي فاي والبلوتوث...",
        .scanningHostsHint: "خلّ صاحبك يضغط «افتح غرفة قريبة» على الآيفون أو الآيباد.",
        .joinButton: "دخول",
        .youBadge: "أنت",
        .smash: "اضرب",
        .heavy: "قاضية!",
        .hold: "اضغط مطوّل",
        .dash: "اندفاع",
        .jump: "اقفز",
        .drop: "انزل",
        .alive: "باقين",
        .eliminatedSpectating: "خرجت من الجولة — تتفرج الحين",
        .nextRound: "الجولة الجاية",
        .newSeries: "تحدي جديد",
        .lobbyButton: "الغرفة",
        .waitingHostShort: "ننتظر المضيف...",
        .lastStanding: "آخر بطل صامد!",
        .seriesChampion: "بطل السلسلة!",
        .winningSquad: "الفريق الفائز!",
        .teamChampions: "أبطال البطولة!",
        .keyboardHints: "A/D حركة • W/Space قفز • S نزول • J ضربة • Shift اندفاع",
        .languageLabel: "اللغة",
        .onlineHubTitle: "أونلاين • Apple Game Center",
        .retrySignIn: "حاول مجدداً",
        .privateInviteRoom: "غرفة خاصة بكود دعوة",
        .privateInviteDesc: "تطلعلك كود من ٦ حروف (مثل K7M-4Q2) تدخّل فيه أصحابك بس.",
        .createCopyCode: "اصنع وانسخ الكود",
        .joinByCode: "ادخل بكود الدعوة",
        .joinByCodeDesc: "اكتب كود صاحبك وادخل معه على طول أو ارجع لمباراتك.",
        .joinRoom: "ادخل الغرفة",
        .quickMatchOnline: "مباراة سريعة أونلاين (حتى ٩)",
        .ranks: "التصنيف",
        .gameCenterFriends: "أصدقاء Game Center",
        .addFriend: "إضافة صديق",
        .statusOnline: "متصل",
        .statusInLobby: "في الغرفة",
        .statusInMatch: "يلعب الآن",
        .statusOffline: "غير متصل",
        .noFriendsYet: "ما عندك أصدقاء هنا للحين",
        .addFriendsHint: "اضغط «إضافة صديق» فوق عشان تضيف أصحابك في Game Center.",
        .inviteButton: "دعوة",
    ]

    // Natural everyday German gaming phrasing
    private static let de: [L10nKey: String] = [
        .appTitle: "HAMMER BRAWL",
        .menuTagline: "22 ARABISCHE HELDEN • 5 WELTEN • 5 ELEMENTE",
        .menuDescription: "Kämpfe mit bis zu 9 Spielern (Alle vs. Alle oder bis zu 3 Teams) in 5 riesigen Arenen. Schnapp dir Elementarwaffen, halte 10 Treffer (5 gegen legendäre) aus und hol dir den Sieg!",
        .pill9P: "Bis 9 Sp.",
        .pill3Teams: "3 Teams",
        .pillElemental: "5 Elemente",
        .fighterNameLabel: "SPIELERNAME",
        .fighterNamePlaceholder: "Name eingeben",
        .friends: "Freunde",
        .reconnectTitle: "WIEDER BEITRETEN",
        .reconnectingTitle: "VERBINDE...",
        .onlineGameCenter: "ONLINE • GAME CENTER",
        .onlineGameCenterSub: "Online bis 9 Spieler • Einladungscodes, Freunde & Reconnect",
        .hostNearby: "LOKALE ARENA HOSTEN",
        .hostNearbySub: "WLAN & Bluetooth Multiplayer direkt in der Nähe",
        .joinNearby: "LOKALER ARENA BEITRETEN",
        .joinNearbySub: "Finde den Raum eines Freundes in deiner Nähe",
        .soloBots: "SOLO GEGEN BOTS",
        .soloBotsSub: "Tritt gegen bis zu 8 schlaue Bots auf allen 5 Maps an",
        .menuBack: "MENÜ",
        .warRoom: "KRIEGSRAUM",
        .onlineWarRoom: "ONLINE-LOBBY",
        .hostingArena: "ARENA-HOST",
        .joinNearbyTitle: "RAUM BEITRETEN",
        .copied: "KOPIERT!",
        .addBot: "BOT +",
        .fill9: "Auf 9 füllen",
        .shuffle: "Mischen",
        .balance: "Ausgleichen",
        .botShort: "Bot",
        .heroLabel: "HELD",
        .weaponLabel: "HAMMER",
        .tapAIToCycle: "Bot antippen zum Wechseln",
        .arenaWorld: "ARENA-WELT",
        .sixTiers: "6 EBENEN",
        .battleMode: "SPIELMODUS",
        .matchFormat: "MATCH-FORMAT",
        .startBrawl: "KAMPF STARTEN",
        .waitingForHost: "Warte auf den Host...",
        .scanningHosts: "Suche nach Räumen per WLAN & Bluetooth...",
        .scanningHostsHint: "Sag deinem Freund, er soll „LOKALE ARENA HOSTEN“ tippen.",
        .joinButton: "BEITRETEN",
        .youBadge: "DU",
        .smash: "SCHLAG",
        .heavy: "WUCHT!",
        .hold: "HALTEN",
        .dash: "DASH",
        .jump: "SPRING",
        .drop: "RUNTER",
        .alive: "ÜBRIG",
        .eliminatedSpectating: "RAUS — DU SCHAUST ZU",
        .nextRound: "NÄCHSTE RUNDE",
        .newSeries: "NEUE SERIE",
        .lobbyButton: "LOBBY",
        .waitingHostShort: "Warte auf Host...",
        .lastStanding: "LETZTER KÄMPFER",
        .seriesChampion: "SERIEN-CHAMPION",
        .winningSquad: "SIEGER-TEAM",
        .teamChampions: "TEAM-CHAMPIONS",
        .keyboardHints: "A/D Laufen • W/Leertaste Sprung • S Runter • J Schlag • Shift Dash",
        .languageLabel: "Sprache",
        .onlineHubTitle: "ONLINE • APPLE GAME CENTER",
        .retrySignIn: "Neu anmelden",
        .privateInviteRoom: "PRIVATER RAUM MIT CODE",
        .privateInviteDesc: "Erstellt einen 6-stelligen Code (z.B. K7M-4Q2) nur für deine Freunde.",
        .createCopyCode: "CODE ERSTELLEN",
        .joinByCode: "MIT CODE BEITRETEN",
        .joinByCodeDesc: "Gib den Code deines Freundes ein, um direkt einzusteigen.",
        .joinRoom: "BEITRETEN",
        .quickMatchOnline: "SCHNELLES ONLINE-MATCH (BIS 9)",
        .ranks: "RANGLISTE",
        .gameCenterFriends: "GAME CENTER FREUNDE",
        .addFriend: "Freund +",
        .statusOnline: "Online",
        .statusInLobby: "In Lobby",
        .statusInMatch: "Im Match",
        .statusOffline: "Offline",
        .noFriendsYet: "Noch keine Game Center Freunde",
        .addFriendsHint: "Tippe oben auf „Freund +“, um Freunde über Game Center hinzuzufügen.",
        .inviteButton: "EINLADEN",
    ]

    // Natural everyday French gaming phrasing
    private static let fr: [L10nKey: String] = [
        .appTitle: "HAMMER BRAWL",
        .menuTagline: "22 HÉROS ARABES • 5 MONDES • 5 ÉLÉMENTS",
        .menuDescription: "Affronte jusqu'à 9 joueurs (chacun pour soi ou en 3 équipes) dans 5 arènes géantes. Chope les armes élémentaires et tiens 10 coups (5 face aux légendaires) pour gagner !",
        .pill9P: "Jusqu'à 9J",
        .pill3Teams: "3 Équipes",
        .pillElemental: "5 Éléments",
        .fighterNameLabel: "PSEUDO",
        .fighterNamePlaceholder: "Ton pseudo",
        .friends: "Amis",
        .reconnectTitle: "REJOINDRE LA PARTIE",
        .reconnectingTitle: "RECONNEXION...",
        .onlineGameCenter: "EN LIGNE • GAME CENTER",
        .onlineGameCenterSub: "En ligne jusqu'à 9J • Codes d'invitation, Amis & Reconnexion",
        .hostNearby: "CRÉER UNE ARÈNE LOCALE",
        .hostNearbySub: "Multijoueur Wi-Fi & Bluetooth avec tes potes à côté",
        .joinNearby: "REJOINDRE À PROXIMITÉ",
        .joinNearbySub: "Trouve et rejoins le salon d'un ami juste à côté",
        .soloBots: "SOLO CONTRE BOTS",
        .soloBotsSub: "Affronte jusqu'à 8 bots malins sur les 5 cartes",
        .menuBack: "MENU",
        .warRoom: "SALLE DE GUERRE",
        .onlineWarRoom: "SALON EN LIGNE",
        .hostingArena: "TON SALON",
        .joinNearbyTitle: "SALONS À PROXIMITÉ",
        .copied: "COPIÉ !",
        .addBot: "AJOUTER BOT",
        .fill9: "Remplir 9",
        .shuffle: "Mélanger",
        .balance: "Équilibrer",
        .botShort: "Bot",
        .heroLabel: "HÉROS",
        .weaponLabel: "MARTEAU",
        .tapAIToCycle: "Touche un bot pour le changer",
        .arenaWorld: "ARÈNE",
        .sixTiers: "6 NIVEAUX",
        .battleMode: "MODE",
        .matchFormat: "FORMAT",
        .startBrawl: "LANCER LE COMBAT",
        .waitingForHost: "En attente de l'hôte...",
        .scanningHosts: "Recherche de salons en Wi-Fi & Bluetooth...",
        .scanningHostsHint: "Demande à ton pote de lancer « CRÉER UNE ARÈNE LOCALE ».",
        .joinButton: "REJOINDRE",
        .youBadge: "TOI",
        .smash: "FRAPPE",
        .heavy: "PUISSANT !",
        .hold: "MAINTENIR",
        .dash: "RUSH",
        .jump: "SAUT",
        .drop: "DESCENDRE",
        .alive: "EN VIE",
        .eliminatedSpectating: "ÉLIMINÉ — MODE SPECTATEUR",
        .nextRound: "MANCHE SUIVANTE",
        .newSeries: "NOUVELLE SÉRIE",
        .lobbyButton: "SALON",
        .waitingHostShort: "En attente...",
        .lastStanding: "DERNIER SURVIVANT",
        .seriesChampion: "CHAMPION DE LA SÉRIE",
        .winningSquad: "ÉQUIPE GAGNANTE",
        .teamChampions: "ÉQUIPE CHAMPIONNE",
        .keyboardHints: "A/D Bouger • W/Espace Saut • S Descendre • J Frappe • Shift Rush",
        .languageLabel: "Langue",
        .onlineHubTitle: "EN LIGNE • APPLE GAME CENTER",
        .retrySignIn: "Réessayer",
        .privateInviteRoom: "SALON PRIVÉ PAR CODE",
        .privateInviteDesc: "Génère un code à 6 caractères (ex. K7M-4Q2) rien que pour tes amis.",
        .createCopyCode: "CRÉER & COPIER LE CODE",
        .joinByCode: "REJOINDRE PAR CODE",
        .joinByCodeDesc: "Entre le code de ton ami pour rejoindre son salon tout de suite.",
        .joinRoom: "REJOINDRE",
        .quickMatchOnline: "PARTIE RAPIDE EN LIGNE (9J)",
        .ranks: "CLASSEMENT",
        .gameCenterFriends: "AMIS GAME CENTER",
        .addFriend: "Ajouter",
        .statusOnline: "En ligne",
        .statusInLobby: "En salon",
        .statusInMatch: "En match",
        .statusOffline: "Hors ligne",
        .noFriendsYet: "Aucun ami Game Center pour l'instant",
        .addFriendsHint: "Appuie sur « Ajouter » pour retrouver tes amis sur Game Center.",
        .inviteButton: "INVITER",
    ]

    // Natural everyday Spanish gaming phrasing
    private static let es: [L10nKey: String] = [
        .appTitle: "HAMMER BRAWL",
        .menuTagline: "22 HÉROES ÁRABES • 5 MUNDOS • 5 ELEMENTOS",
        .menuDescription: "Pelea con hasta 9 jugadores (todos contra todos o en 3 equipos) en 5 arenas enormes. ¡Agarra armas elementales y aguanta 10 golpes (5 contra legendarias) para ganar!",
        .pill9P: "Hasta 9J",
        .pill3Teams: "3 Equipos",
        .pillElemental: "5 Elementos",
        .fighterNameLabel: "TU APODO",
        .fighterNamePlaceholder: "Escribe tu nombre",
        .friends: "Amigos",
        .reconnectTitle: "VOLVER A LA PARTIDA",
        .reconnectingTitle: "RECONECTANDO...",
        .onlineGameCenter: "ONLINE • GAME CENTER",
        .onlineGameCenterSub: "Juega online hasta 9J • Códigos, Amigos y Reconexión",
        .hostNearby: "CREAR SALA LOCAL",
        .hostNearbySub: "Multijugador por Wi-Fi y Bluetooth con amigos cerca",
        .joinNearby: "UNIRSE A SALA LOCAL",
        .joinNearbySub: "Busca y entra al instante a la sala de un amigo",
        .soloBots: "SOLO CONTRA BOTS",
        .soloBotsSub: "Enfréntate a hasta 8 bots listos en los 5 mundos",
        .menuBack: "MENÚ",
        .warRoom: "SALA DE GUERRA",
        .onlineWarRoom: "SALA ONLINE",
        .hostingArena: "TU ARENA",
        .joinNearbyTitle: "SALAS CERCANAS",
        .copied: "¡COPIADO!",
        .addBot: "AÑADIR BOT",
        .fill9: "Llenar 9",
        .shuffle: "Mezclar",
        .balance: "Equilibrar",
        .botShort: "Bot",
        .heroLabel: "HÉROE",
        .weaponLabel: "MARTILLO",
        .tapAIToCycle: "Toca un bot para cambiarlo",
        .arenaWorld: "ARENA",
        .sixTiers: "6 PISOS",
        .battleMode: "MODO",
        .matchFormat: "FORMATO",
        .startBrawl: "¡A PELEAR!",
        .waitingForHost: "Esperando al anfitrión...",
        .scanningHosts: "Buscando salas por Wi-Fi y Bluetooth...",
        .scanningHostsHint: "Dile a tu amigo que pulse «CREAR SALA LOCAL» en su iPhone o iPad.",
        .joinButton: "ENTRAR",
        .youBadge: "TÚ",
        .smash: "GOLPE",
        .heavy: "¡FUERTE!",
        .hold: "MANTÉN",
        .dash: "IMPULSO",
        .jump: "SALTO",
        .drop: "BAJAR",
        .alive: "VIVOS",
        .eliminatedSpectating: "ELIMINADO — VIENDO LA PARTIDA",
        .nextRound: "SIGUIENTE RONDA",
        .newSeries: "NUEVA SERIE",
        .lobbyButton: "SALA",
        .waitingHostShort: "Esperando...",
        .lastStanding: "¡ÚLTIMO EN PIE!",
        .seriesChampion: "¡CAMPEÓN DE LA SERIE!",
        .winningSquad: "¡EQUIPO GANADOR!",
        .teamChampions: "¡EQUIPO CAMPEÓN!",
        .keyboardHints: "A/D Mover • W/Espacio Saltar • S Bajar • J Golpe • Shift Impulso",
        .languageLabel: "Idioma",
        .onlineHubTitle: "ONLINE • APPLE GAME CENTER",
        .retrySignIn: "Reintentar",
        .privateInviteRoom: "SALA PRIVADA CON CÓDIGO",
        .privateInviteDesc: "Crea un código de 6 letras (ej. K7M-4Q2) solo para tus amigos.",
        .createCopyCode: "CREAR Y COPIAR CÓDIGO",
        .joinByCode: "ENTRAR CON CÓDIGO",
        .joinByCodeDesc: "Pon el código de tu amigo para entrar directo o reconectarte.",
        .joinRoom: "ENTRAR",
        .quickMatchOnline: "PARTIDA RÁPIDA ONLINE (9J)",
        .ranks: "RANKING",
        .gameCenterFriends: "AMIGOS DE GAME CENTER",
        .addFriend: "Añadir",
        .statusOnline: "En línea",
        .statusInLobby: "En sala",
        .statusInMatch: "En partida",
        .statusOffline: "Desconectado",
        .noFriendsYet: "Aún no tienes amigos aquí",
        .addFriendsHint: "Pulsa «Añadir» arriba para agregar amigos en Game Center.",
        .inviteButton: "INVITAR",
    ]

    // Natural everyday Turkish gaming phrasing
    private static let tr: [L10nKey: String] = [
        .appTitle: "HAMMER BRAWL",
        .menuTagline: "22 ARAP KAHRAMAN • 5 DÜNYA • 5 ELEMENT",
        .menuDescription: "5 dev arenada 9 oyuncuya kadar (Herkes Tek veya 3 takım) kapış! 5 Element Silahını kap, 10 darbeye (efsaneye karşı 5) dayan ve ayakta kalan son savaşçı ol!",
        .pill9P: "9 Oyuncu",
        .pill3Teams: "3 Takım",
        .pillElemental: "5 Element",
        .fighterNameLabel: "SAVAŞÇI ADI",
        .fighterNamePlaceholder: "Adını yaz",
        .friends: "Arkadaşlar",
        .reconnectTitle: "MAÇA GERİ DÖN",
        .reconnectingTitle: "BAĞLANIYOR...",
        .onlineGameCenter: "ÇEVRİMİÇİ • GAME CENTER",
        .onlineGameCenterSub: "9 kişiye kadar online • Davet Kodu, Arkadaşlar & Hızlı Dönüş",
        .hostNearby: "YAKIN ARENA KUR",
        .hostNearbySub: "Wi-Fi ve Bluetooth ile yanındaki arkadaşlarla oyna",
        .joinNearby: "YAKIN ARENAYA KATIL",
        .joinNearbySub: "Yakındaki arkadaşının odasını bul ve hemen gir",
        .soloBots: "BOTLARA KARŞI TEK",
        .soloBotsSub: "5 büyük haritada 8 akıllı bota karşı kapış",
        .menuBack: "MENÜ",
        .warRoom: "SAVAŞ ODASI",
        .onlineWarRoom: "ONLİNE ODA",
        .hostingArena: "ODAN HAZIR",
        .joinNearbyTitle: "YAKIN ODALAR",
        .copied: "KOPYALANDI!",
        .addBot: "BOT EKLE",
        .fill9: "9'a Tamamla",
        .shuffle: "Karıştır",
        .balance: "Dengele",
        .botShort: "Bot",
        .heroLabel: "KAHRAMAN",
        .weaponLabel: "ÇEKİÇ",
        .tapAIToCycle: "Değiştirmek için bota dokun",
        .arenaWorld: "ARENA DÜNYASI",
        .sixTiers: "6 KATLI",
        .battleMode: "SAVAŞ MODU",
        .matchFormat: "MAÇ FORMATI",
        .startBrawl: "SAVAŞI BAŞLAT",
        .waitingForHost: "Oda sahibinin başlatması bekleniyor...",
        .scanningHosts: "Wi-Fi & Bluetooth odaları aranıyor...",
        .scanningHostsHint: "Arkadaşına «YAKIN ARENA KUR» demesini söyle.",
        .joinButton: "KATIL",
        .youBadge: "SEN",
        .smash: "VURUŞ",
        .heavy: "SERT!",
        .hold: "BASILI TUT",
        .dash: "ATIL",
        .jump: "ZIPLA",
        .drop: "İN",
        .alive: "KALAN",
        .eliminatedSpectating: "ELENDİN — İZLEYİCİ MODU",
        .nextRound: "SONRAKİ TUR",
        .newSeries: "YENİ SERİ",
        .lobbyButton: "ODA",
        .waitingHostShort: "Bekleniyor...",
        .lastStanding: "SON AYAKTA KALAN",
        .seriesChampion: "SERİ ŞAMPİYONU",
        .winningSquad: "KAZANAN TAKIM",
        .teamChampions: "TAKIM ŞAMPİYONLARI",
        .keyboardHints: "A/D Hareket • W/Space Zıpla • S İn • J Vuruş • Shift Atıl",
        .languageLabel: "Dil",
        .onlineHubTitle: "ÇEVRİMİÇİ • APPLE GAME CENTER",
        .retrySignIn: "Tekrar Dene",
        .privateInviteRoom: "KODLU ÖZEL ODA",
        .privateInviteDesc: "Sadece arkadaşlarının girebileceği 6 haneli davet kodu (örn. K7M-4Q2) oluşturur.",
        .createCopyCode: "KOD OLUŞTUR & KOPYALA",
        .joinByCode: "KOD İLE KATIL",
        .joinByCodeDesc: "Arkadaşının 6 haneli kodunu yaz ve direkt odasına gir.",
        .joinRoom: "ODAYA GİR",
        .quickMatchOnline: "HIZLI ONLİNE MAÇ (9 KİŞİ)",
        .ranks: "SIRALAMA",
        .gameCenterFriends: "GAME CENTER ARKADAŞLARI",
        .addFriend: "Ekle",
        .statusOnline: "Çevrimiçi",
        .statusInLobby: "Odada",
        .statusInMatch: "Maçta",
        .statusOffline: "Çevrimdışı",
        .noFriendsYet: "Henüz arkadaş bulunamadı",
        .addFriendsHint: "Game Center'dan arkadaş eklemek için yukarıdaki «Ekle»ye dokun.",
        .inviteButton: "DAVET ET",
    ]

    // Natural everyday Japanese gaming phrasing
    private static let ja: [L10nKey: String] = [
        .appTitle: "ハンマーブロウル",
        .menuTagline: "22人のアラブ戦士 • 5つの世界 • 5大エレメント",
        .menuDescription: "最大9人（バトルロイヤル／最大3チーム）で5つの巨大多層アリーナを暴れ回れ！エレメント武器を奪い、10発（伝説武器は5発）耐えて生き残れ！",
        .pill9P: "最大9人",
        .pill3Teams: "3チーム",
        .pillElemental: "5属性武器",
        .fighterNameLabel: "プレイヤー名",
        .fighterNamePlaceholder: "名前を入力",
        .friends: "フレンド",
        .reconnectTitle: "マッチに復帰",
        .reconnectingTitle: "再接続中...",
        .onlineGameCenter: "オンライン • GAME CENTER",
        .onlineGameCenterSub: "最大9人オンライン対戦 • 招待コード・フレンド・復帰対応",
        .hostNearby: "ローカル部屋を作成",
        .hostNearbySub: "近くの友達とWi-Fi / Bluetooth対戦（最大9人）",
        .joinNearby: "近くの部屋に参加",
        .joinNearbySub: "近くにいる友達のルームをすぐに見つけて参加",
        .soloBots: "ソロ vs BOT",
        .soloBotsSub: "5つの巨大マップで最大8体の賢いBOTと激突",
        .menuBack: "メニュー",
        .warRoom: "作戦ロビー",
        .onlineWarRoom: "オンラインロビー",
        .hostingArena: "ルーム作成中",
        .joinNearbyTitle: "近くのルーム",
        .copied: "コピー済！",
        .addBot: "BOT追加",
        .fill9: "9人にする",
        .shuffle: "シャッフル",
        .balance: "チーム均等",
        .botShort: "BOT",
        .heroLabel: "戦士",
        .weaponLabel: "ハンマー",
        .tapAIToCycle: "BOTをタップで変更",
        .arenaWorld: "ステージ",
        .sixTiers: "6層構造",
        .battleMode: "対戦ルール",
        .matchFormat: "ラウンド数",
        .startBrawl: "バトル開始！",
        .waitingForHost: "ホストの開始を待っています...",
        .scanningHosts: "Wi-Fi・Bluetoothで近くの部屋を検索中...",
        .scanningHostsHint: "友達に「ローカル部屋を作成」を押してもらってください。",
        .joinButton: "参加",
        .youBadge: "自分",
        .smash: "スマッシュ",
        .heavy: "強打！",
        .hold: "長押し",
        .dash: "ダッシュ",
        .jump: "ジャンプ",
        .drop: "降りる",
        .alive: "残り",
        .eliminatedSpectating: "脱落 — 観戦中",
        .nextRound: "次のラウンド",
        .newSeries: "新シリーズ",
        .lobbyButton: "ロビー",
        .waitingHostShort: "ホスト待機中...",
        .lastStanding: "最後の生き残り！",
        .seriesChampion: "シリーズ王者！",
        .winningSquad: "勝利チーム！",
        .teamChampions: "最強チーム誕生！",
        .keyboardHints: "A/D 移動 • W/Space ジャンプ • S 降りる • J 攻撃 • Shift ダッシュ",
        .languageLabel: "言語",
        .onlineHubTitle: "オンライン • APPLE GAME CENTER",
        .retrySignIn: "再サインイン",
        .privateInviteRoom: "招待コードでルーム作成",
        .privateInviteDesc: "6桁のコード（例: K7M-4Q2）を発行して友達だけで対戦できます。",
        .createCopyCode: "コード作成＆コピー",
        .joinByCode: "招待コードで参加",
        .joinByCodeDesc: "友達の6桁コードを入力してロビー参加・復帰できます。",
        .joinRoom: "ルームに参加",
        .quickMatchOnline: "オンラインクイックマッチ（最大9人）",
        .ranks: "ランキング",
        .gameCenterFriends: "GAME CENTER フレンド",
        .addFriend: "フレンド追加",
        .statusOnline: "オンライン",
        .statusInLobby: "ロビー中",
        .statusInMatch: "対戦中",
        .statusOffline: "オフライン",
        .noFriendsYet: "フレンドがまだいません",
        .addFriendsHint: "上の「フレンド追加」からGame Centerでフレンドを追加できます。",
        .inviteButton: "招待",
    ]
}
