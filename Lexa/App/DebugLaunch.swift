#if DEBUG
import Foundation

/// QA / ekran görüntüsü için başlatma parametreleri (yalnızca Debug derleme).
///
///     xcrun simctl launch <cihaz> com.lexa-learning.app -lexaDemo practice
///     xcrun simctl launch <cihaz> com.lexa-learning.app -lexaOnboarding
///
/// `-lexaDemo <sekme>`: misafir + örnek verilerle doğrudan sekmeyi açar
/// (today, explore, practice, drills, game, widgets, profile). `-lexaPlay YES` (+ `game`): sapan oyununu açar; `-lexaAim YES` mermiyi gerili tutar; `-lexaRewardTest YES` ödüllü test reklamını açar; `-lexaBannerTest YES` test banner'larını açar; `-lexaGame basketball|balloon|penalty|fruit` hangi oyunun açılacağını seçer.
/// `-lexaOnboarding <adım>`: kurulum akışını açar (0–4).
/// `-lexaExam ielts|toefl|yds` (+ `-lexaDemo`): öğrenme amacını o sınav yapar.
/// `-lexaExplain tr|en` (+ `-lexaDemo`): açıklama dili. `-lexaLang en|de|es` (+ `-lexaDemo`): öğrenme dili.
/// `-lexaOfflineWords YES`: kelime setini indirmez; cihazdaki `lexa-words-v1.json` kullanılır.
/// `-lexaDailyWord YES` (+ `-lexaDemo`): günün kelimesi bildirimine basılmış gibi açar.
/// `-lexaJourneyDone <n>` (+ `-lexaDemo`): alıştırma yolunda tamamlanan adım sayısı (varsayılan 2).
/// `-lexaRate YES` (+ `-lexaDemo`): uygulama puanlama penceresini hemen gösterir.
/// `-lexaAuth login|signup` (+ `-lexa.session ""`): giriş / kayıt ekranını açar (LandingView).
/// `-lexaSlide <0–4>` (+ `-lexa.session ""`): tanıtım slaytını açar (LandingView).
/// `-lexaCollection saved|toLearn|known` (+ `-lexaDemo`): Keşfet'te o listeyi açar
/// (Kelimelerim / Öğreneceklerim / Bildiklerim). Bildiklerim için örnek kelimeler eklenir.
/// `-lexaWord <kimlik>` (+ `-lexaDemo`, isteğe bağlı `-lexaCollection`): listeden o kelimenin
/// ayrıntı ekranını açar. Örn. `-lexaDemo explore -lexaCollection known -lexaWord en:breakfast`
extension AppState {
    func applyDebugLaunchArguments() -> Bool {
        let defaults = UserDefaults.standard
        if let tab = defaults.string(forKey: "lexaDemo") {
            continueAsGuest()
            update {
                $0 = UserData()
                $0.onboarded = true
                $0.learnLang = .en
                $0.level = .b1
                $0.goal = .dailyConversation
                $0.refresh = .hourly
                $0.saved = ["en:thrive", "en:journey"]
                $0.learning = ["en:deadline"]
                if ExploreRoute.debugLaunchPath.isEmpty == false {
                    $0.known = ["en:breakfast", "en:ticket"]
                }
                if tab == "done" {
                    $0.dailyPractice[DateKey.string(Date())] = 4
                }
                $0.setJourneyDone(defaults.object(forKey: "lexaJourneyDone") != nil ? defaults.integer(forKey: "lexaJourneyDone") : 2)
                $0.decks = [Deck(name: "Seyahat", wordIds: ["en:ticket", "en:luggage", "en:itinerary"])]
                if let raw = defaults.string(forKey: "lexaExplain") {
                    $0.explainLang = ExplanationLanguage(rawValue: raw)
                }
                if let raw = defaults.string(forKey: "lexaLang"), let lang = LearningLanguage(rawValue: raw) {
                    $0.learnLang = lang
                }
                if let raw = defaults.string(forKey: "lexaExam"), let exam = Exam(rawValue: raw) {
                    $0.goal = .exam
                    $0.exam = exam
                }
            }
            AppRatingPrompt.shared.suppressAutomatic = true
            completeOnboarding()
            if defaults.bool(forKey: "lexaRate") {
                AppRatingPrompt.shared.presentForDebug()
            }
            if defaults.bool(forKey: "lexaDailyWord") { AppRouter.shared.showDailyWord = true }
            switch tab {
            case "explore": selectedTab = .explore
            case "practice", "drills", "game", "done": selectedTab = .practice
            case "widgets": selectedTab = .widgets
            case "profile": selectedTab = .profile
            default: selectedTab = .today
            }
            if !ExploreRoute.debugLaunchPath.isEmpty { selectedTab = .explore }
            return true
        }
        if defaults.object(forKey: "lexaOnboarding") != nil {
            continueAsGuest()
            update { $0 = UserData() }
            startOnboarding()
            return true
        }
        return false
    }
}

extension ExploreRoute {
    /// `-lexaCollection` / `-lexaWord` başlatma parametrelerinden Keşfet'in açılış yolu.
    static var debugLaunchPath: [ExploreRoute] {
        let defaults = UserDefaults.standard
        let wordId = defaults.string(forKey: "lexaWord").flatMap { $0.isEmpty ? nil : $0 }
        let kind: CollectionKind?
        switch defaults.string(forKey: "lexaCollection") ?? "" {
        case "saved": kind = .saved
        case "toLearn", "learning": kind = .toLearn
        case "known": kind = .known
        default: kind = wordId == nil ? nil : .saved
        }
        guard let kind else { return [] }
        var path: [ExploreRoute] = [.collection(kind)]
        if let wordId { path.append(.word(wordId)) }
        return path
    }
}
#endif
