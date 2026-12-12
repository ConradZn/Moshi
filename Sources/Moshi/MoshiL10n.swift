import Foundation

enum MoshiLang: String, CaseIterable, Identifiable {
    case en, cs, sk, de, fr, es, it, pl, pt, nl, sv, tr, uk, ja, ko, zh

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .cs: return "Čeština"
        case .sk: return "Slovenčina"
        case .de: return "Deutsch"
        case .fr: return "Français"
        case .es: return "Español"
        case .it: return "Italiano"
        case .pl: return "Polski"
        case .pt: return "Português"
        case .nl: return "Nederlands"
        case .sv: return "Svenska"
        case .tr: return "Türkçe"
        case .uk: return "Українська"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .zh: return "中文"
        }
    }

    static var systemDefault: MoshiLang {
        // 1. Check OS preferred languages in priority order
        for pref in Locale.preferredLanguages {
            let code = String(pref.prefix(2)).lowercased()
            if let match = MoshiLang(rawValue: code) {
                return match
            }
        }
        // 2. Fallback to OS region / country code
        let region: String
        if #available(macOS 13.0, *) {
            region = Locale.current.region?.identifier.uppercased() ?? ""
        } else {
            region = (Locale.current as NSLocale).object(forKey: .countryCode) as? String ?? ""
        }
        switch region {
        case "CZ": return .cs
        case "SK": return .sk
        case "DE", "AT", "CH", "LI": return .de
        case "FR", "MC": return .fr
        case "ES", "MX", "AR", "CO", "CL", "PE": return .es
        case "IT", "SM", "VA": return .it
        case "PL": return .pl
        case "PT", "BR": return .pt
        case "NL", "BE": return .nl
        case "SE": return .sv
        case "TR": return .tr
        case "UA": return .uk
        case "JP": return .ja
        case "KR": return .ko
        case "CN", "TW", "HK", "MO": return .zh
        default: return .en
        }
    }
}

struct MoshiStrings {
    let applications: String
    let catAll: String
    let catSocial: String
    let catCreativity: String
    let catProductivity: String
    let catUtilities: String
    let catOther: String
    let noMatches: String
    let gridView: String
    let listView: String
    let showUtilities: String
    let globalHotkey: String
    let launchAtLogin: String
    let language: String
    let hiddenApps: String
    let showAllHidden: String
    let refreshApps: String
    let quitMoshi: String
    let ctxOpen: String
    let ctxAddToDock: String
    let ctxRemoveFromDock: String
    let ctxRevealInFinder: String
    let ctxGetInfo: String
    let ctxHideFromMoshi: String

    static func forLang(_ lang: MoshiLang) -> MoshiStrings {
        switch lang {
        case .en:
            return MoshiStrings(
                applications: "Applications", catAll: "All", catSocial: "Social", catCreativity: "Creativity",
                catProductivity: "Productivity", catUtilities: "Utilities", catOther: "Other",
                noMatches: "No Matching Applications", gridView: "Grid View", listView: "List View",
                showUtilities: "Show System Utilities", globalHotkey: "Global Hotkey ⌥ Space",
                launchAtLogin: "Launch at Login", language: "Language", hiddenApps: "Hidden Apps",
                showAllHidden: "Show All Hidden Apps", refreshApps: "Refresh Apps & Icons", quitMoshi: "Quit Moshi",
                ctxOpen: "Open", ctxAddToDock: "Add to Dock", ctxRemoveFromDock: "Remove from Dock",
                ctxRevealInFinder: "Reveal in Finder", ctxGetInfo: "Get Info", ctxHideFromMoshi: "Hide from Moshi"
            )
        case .cs:
            return MoshiStrings(
                applications: "Aplikace", catAll: "Vše", catSocial: "Sociální", catCreativity: "Kreativita",
                catProductivity: "Produktivita", catUtilities: "Utility", catOther: "Ostatní",
                noMatches: "Žádné odpovídající aplikace", gridView: "Mřížka (ikony)", listView: "Seznam",
                showUtilities: "Zobrazit systémové utility", globalHotkey: "Klávesová zkratka ⌥ Space",
                launchAtLogin: "Spustit po přihlášení", language: "Jazyk", hiddenApps: "Skryté aplikace",
                showAllHidden: "Zobrazit všechny skryté", refreshApps: "Obnovit aplikace a ikony", quitMoshi: "Ukončit Moshi",
                ctxOpen: "Otevřít", ctxAddToDock: "Přidat do Docku", ctxRemoveFromDock: "Odebrat z Docku",
                ctxRevealInFinder: "Zobrazit ve Finderu", ctxGetInfo: "Informace", ctxHideFromMoshi: "Skrýt z Moshi"
            )
        case .sk:
            return MoshiStrings(
                applications: "Aplikácie", catAll: "Všetko", catSocial: "Sociálne", catCreativity: "Kreativita",
                catProductivity: "Produktivita", catUtilities: "Utility", catOther: "Ostatné",
                noMatches: "Žiadne zodpovedajúce aplikácie", gridView: "Mriežka", listView: "Zoznam",
                showUtilities: "Zobraziť systémové utility", globalHotkey: "Skratka ⌥ Space",
                launchAtLogin: "Spustiť pri prihlásení", language: "Jazyk", hiddenApps: "Skryté aplikácie",
                showAllHidden: "Zobraziť všetky skryté", refreshApps: "Obnoviť aplikácie", quitMoshi: "Ukončiť Moshi",
                ctxOpen: "Otvoriť", ctxAddToDock: "Pridať do Docku", ctxRemoveFromDock: "Odobrať z Docku",
                ctxRevealInFinder: "Zobraziť vo Finderi", ctxGetInfo: "Informácie", ctxHideFromMoshi: "Skryť z Moshi"
            )
        case .de:
            return MoshiStrings(
                applications: "Programme", catAll: "Alle", catSocial: "Soziales", catCreativity: "Kreativität",
                catProductivity: "Produktivität", catUtilities: "Dienstprogramme", catOther: "Andere",
                noMatches: "Keine passenden Apps", gridView: "Symbolansicht", listView: "Listenansicht",
                showUtilities: "Dienstprogramme anzeigen", globalHotkey: "Kurzbefehl ⌥ Space",
                launchAtLogin: "Bei Anmeldung öffnen", language: "Sprache", hiddenApps: "Ausgeblendete Apps",
                showAllHidden: "Alle wieder einblenden", refreshApps: "Apps aktualisieren", quitMoshi: "Moshi beenden",
                ctxOpen: "Öffnen", ctxAddToDock: "Zum Dock hinzufügen", ctxRemoveFromDock: "Aus Dock entfernen",
                ctxRevealInFinder: "Im Finder zeigen", ctxGetInfo: "Informationen", ctxHideFromMoshi: "Aus Moshi ausblenden"
            )
        case .fr:
            return MoshiStrings(
                applications: "Applications", catAll: "Tout", catSocial: "Social", catCreativity: "Créativité",
                catProductivity: "Productivité", catUtilities: "Utilitaires", catOther: "Autre",
                noMatches: "Aucune application trouvée", gridView: "Grille", listView: "Liste",
                showUtilities: "Afficher les utilitaires", globalHotkey: "Raccourci ⌥ Space",
                launchAtLogin: "Ouvrir à la session", language: "Langue", hiddenApps: "Apps masquées",
                showAllHidden: "Tout réafficher", refreshApps: "Actualiser les apps", quitMoshi: "Quitter Moshi",
                ctxOpen: "Ouvrir", ctxAddToDock: "Ajouter au Dock", ctxRemoveFromDock: "Retirer du Dock",
                ctxRevealInFinder: "Afficher dans le Finder", ctxGetInfo: "Lire les informations", ctxHideFromMoshi: "Masquer de Moshi"
            )
        case .es:
            return MoshiStrings(
                applications: "Aplicaciones", catAll: "Todo", catSocial: "Social", catCreativity: "Creatividad",
                catProductivity: "Productividad", catUtilities: "Utilidades", catOther: "Otros",
                noMatches: "Sin coincidencias", gridView: "Cuadrícula", listView: "Lista",
                showUtilities: "Mostrar utilidades", globalHotkey: "Atajo ⌥ Space",
                launchAtLogin: "Abrir al iniciar sesión", language: "Idioma", hiddenApps: "Apps ocultas",
                showAllHidden: "Mostrar todas las ocultas", refreshApps: "Actualizar apps", quitMoshi: "Salir de Moshi",
                ctxOpen: "Abrir", ctxAddToDock: "Añadir al Dock", ctxRemoveFromDock: "Quitar del Dock",
                ctxRevealInFinder: "Mostrar en Finder", ctxGetInfo: "Obtener información", ctxHideFromMoshi: "Ocultar de Moshi"
            )
        case .it:
            return MoshiStrings(
                applications: "Applicazioni", catAll: "Tutte", catSocial: "Social", catCreativity: "Creatività",
                catProductivity: "Produttività", catUtilities: "Utility", catOther: "Altro",
                noMatches: "Nessuna app trovata", gridView: "Griglia", listView: "Elenco",
                showUtilities: "Mostra utility di sistema", globalHotkey: "Scorciatoia ⌥ Space",
                launchAtLogin: "Apri al login", language: "Lingua", hiddenApps: "App nascoste",
                showAllHidden: "Mostra tutte le nascoste", refreshApps: "Aggiorna app", quitMoshi: "Esci da Moshi",
                ctxOpen: "Apri", ctxAddToDock: "Aggiungi al Dock", ctxRemoveFromDock: "Rimuovi dal Dock",
                ctxRevealInFinder: "Mostra nel Finder", ctxGetInfo: "Ottieni informazioni", ctxHideFromMoshi: "Nascondi da Moshi"
            )
        case .pl:
            return MoshiStrings(
                applications: "Aplikacje", catAll: "Wszystkie", catSocial: "Społeczność", catCreativity: "Kreatywność",
                catProductivity: "Produktywność", catUtilities: "Narzędzia", catOther: "Inne",
                noMatches: "Brak pasujących aplikacji", gridView: "Siatka", listView: "Lista",
                showUtilities: "Pokaż narzędzia systemowe", globalHotkey: "Skrót ⌥ Space",
                launchAtLogin: "Uruchom przy logowaniu", language: "Język", hiddenApps: "Ukryte aplikacje",
                showAllHidden: "Pokaż wszystkie ukryte", refreshApps: "Odśwież aplikacje", quitMoshi: "Zakończ Moshi",
                ctxOpen: "Otwórz", ctxAddToDock: "Dodaj do Docka", ctxRemoveFromDock: "Usuń z Docka",
                ctxRevealInFinder: "Pokaż w Finderze", ctxGetInfo: "Informacje", ctxHideFromMoshi: "Ukryj w Moshi"
            )
        case .pt:
            return MoshiStrings(
                applications: "Aplicativos", catAll: "Todos", catSocial: "Social", catCreativity: "Criatividade",
                catProductivity: "Produtividade", catUtilities: "Utilitários", catOther: "Outros",
                noMatches: "Nenhum aplicativo encontrado", gridView: "Grade", listView: "Lista",
                showUtilities: "Mostrar utilitários", globalHotkey: "Atalho ⌥ Space",
                launchAtLogin: "Abrir ao iniciar sessão", language: "Idioma", hiddenApps: "Apps ocultos",
                showAllHidden: "Mostrar todos ocultos", refreshApps: "Atualizar apps", quitMoshi: "Encerrar Moshi",
                ctxOpen: "Abrir", ctxAddToDock: "Adicionar ao Dock", ctxRemoveFromDock: "Remover do Dock",
                ctxRevealInFinder: "Mostrar no Finder", ctxGetInfo: "Obter informações", ctxHideFromMoshi: "Ocultar do Moshi"
            )
        case .nl:
            return MoshiStrings(
                applications: "Apps", catAll: "Alle", catSocial: "Sociaal", catCreativity: "Creativiteit",
                catProductivity: "Productiviteit", catUtilities: "Hulpprogramma's", catOther: "Overige",
                noMatches: "Geen apps gevonden", gridView: "Raster", listView: "Lijst",
                showUtilities: "Toon hulpprogramma's", globalHotkey: "Sneltoets ⌥ Space",
                launchAtLogin: "Open bij inloggen", language: "Taal", hiddenApps: "Verborgen apps",
                showAllHidden: "Toon alle verborgen apps", refreshApps: "Apps vernieuwen", quitMoshi: "Stop Moshi",
                ctxOpen: "Open", ctxAddToDock: "Zet in Dock", ctxRemoveFromDock: "Verwijder uit Dock",
                ctxRevealInFinder: "Toon in Finder", ctxGetInfo: "Toon info", ctxHideFromMoshi: "Verberg in Moshi"
            )
        case .sv:
            return MoshiStrings(
                applications: "Appar", catAll: "Alla", catSocial: "Socialt", catCreativity: "Kreativitet",
                catProductivity: "Produktivitet", catUtilities: "Verktyg", catOther: "Övrigt",
                noMatches: "Inga matchande appar", gridView: "Rutnät", listView: "Lista",
                showUtilities: "Visa systemverktyg", globalHotkey: "Kortkommando ⌥ Space",
                launchAtLogin: "Starta vid inloggning", language: "Språk", hiddenApps: "Dolda appar",
                showAllHidden: "Visa alla dolda", refreshApps: "Uppdatera appar", quitMoshi: "Avsluta Moshi",
                ctxOpen: "Öppna", ctxAddToDock: "Lägg till i Dock", ctxRemoveFromDock: "Ta bort från Dock",
                ctxRevealInFinder: "Visa i Finder", ctxGetInfo: "Visa info", ctxHideFromMoshi: "Dölj från Moshi"
            )
        case .tr:
            return MoshiStrings(
                applications: "Uygulamalar", catAll: "Tümü", catSocial: "Sosyal", catCreativity: "Yaratıcılık",
                catProductivity: "Üretkenlik", catUtilities: "İzlenceler", catOther: "Diğer",
                noMatches: "Eşleşen uygulama yok", gridView: "Izgara", listView: "Liste",
                showUtilities: "Sistem izlencelerini göster", globalHotkey: "Kısayol ⌥ Space",
                launchAtLogin: "Girişte başlat", language: "Dil", hiddenApps: "Gizli Uygulamalar",
                showAllHidden: "Tüm gizlileri göster", refreshApps: "Uygulamaları yenile", quitMoshi: "Moshi'den Çık",
                ctxOpen: "Aç", ctxAddToDock: "Dock'a Ekle", ctxRemoveFromDock: "Dock'tan Kaldır",
                ctxRevealInFinder: "Finder'da Göster", ctxGetInfo: "Bilgi Ver", ctxHideFromMoshi: "Moshi'den Gizle"
            )
        case .uk:
            return MoshiStrings(
                applications: "Програми", catAll: "Усі", catSocial: "Соціальні", catCreativity: "Творчість",
                catProductivity: "Продуктивність", catUtilities: "Утиліти", catOther: "Інше",
                noMatches: "Програм не знайдено", gridView: "Сітка", listView: "Список",
                showUtilities: "Показувати утиліти", globalHotkey: "Клавіша ⌥ Space",
                launchAtLogin: "Запускати при вході", language: "Мова", hiddenApps: "Приховані програми",
                showAllHidden: "Показати всі приховані", refreshApps: "Оновити програми", quitMoshi: "Вийти з Moshi",
                ctxOpen: "Відкрити", ctxAddToDock: "Додати в Dock", ctxRemoveFromDock: "Прибрати з Dock",
                ctxRevealInFinder: "Показати у Finder", ctxGetInfo: "Інформація", ctxHideFromMoshi: "Сховати з Moshi"
            )
        case .ja:
            return MoshiStrings(
                applications: "アプリケーション", catAll: "すべて", catSocial: "ソーシャル", catCreativity: "クリエイティブ",
                catProductivity: "仕事効率化", catUtilities: "ユーティリティ", catOther: "その他",
                noMatches: "一致するアプリがありません", gridView: "グリッド表示", listView: "リスト表示",
                showUtilities: "ユーティリティを表示", globalHotkey: "ショートカット ⌥ Space",
                launchAtLogin: "ログイン時に開く", language: "言語", hiddenApps: "非表示のアプリ",
                showAllHidden: "すべて再表示", refreshApps: "アプリを再読み込み", quitMoshi: "Moshi を終了",
                ctxOpen: "開く", ctxAddToDock: "Dock に追加", ctxRemoveFromDock: "Dock から削除",
                ctxRevealInFinder: "Finder で表示", ctxGetInfo: "情報を見る", ctxHideFromMoshi: "Moshi から非表示"
            )
        case .ko:
            return MoshiStrings(
                applications: "응용 프로그램", catAll: "전체", catSocial: "소셜", catCreativity: "크리에이티브",
                catProductivity: "생산성", catUtilities: "유틸리티", catOther: "기타",
                noMatches: "일치하는 앱이 없습니다", gridView: "아이콘 보기", listView: "목록 보기",
                showUtilities: "시스템 유틸리티 표시", globalHotkey: "단축키 ⌥ Space",
                launchAtLogin: "로그인 시 열기", language: "언어", hiddenApps: "숨긴 앱",
                showAllHidden: "숨긴 앱 모두 표시", refreshApps: "앱 새로고침", quitMoshi: "Moshi 종료",
                ctxOpen: "열기", ctxAddToDock: "Dock에 추가", ctxRemoveFromDock: "Dock에서 제거",
                ctxRevealInFinder: "Finder에서 보기", ctxGetInfo: "정보 가져오기", ctxHideFromMoshi: "Moshi에서 숨기기"
            )
        case .zh:
            return MoshiStrings(
                applications: "应用程序", catAll: "全部", catSocial: "社交", catCreativity: "创意",
                catProductivity: "效率", catUtilities: "实用工具", catOther: "其他",
                noMatches: "没有匹配的应用程序", gridView: "网格视图", listView: "列表视图",
                showUtilities: "显示系统实用工具", globalHotkey: "快捷键 ⌥ Space",
                launchAtLogin: "登录时启动", language: "语言", hiddenApps: "已隐藏的应用",
                showAllHidden: "显示全部已隐藏", refreshApps: "刷新应用与图标", quitMoshi: "退出 Moshi",
                ctxOpen: "打开", ctxAddToDock: "添加到程序坞", ctxRemoveFromDock: "从程序坞移除",
                ctxRevealInFinder: "在访达中显示", ctxGetInfo: "显示简介", ctxHideFromMoshi: "从 Moshi 隐藏"
            )
        }
    }
}
