// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import Foundation

enum Language: String, CaseIterable, Identifiable, CustomStringConvertible, Codable {
    case english = "en"
    case german = "de"
    case spanish = "es"
    case chineseSimplified = "zh-Hans"
    case japanese = "ja"
    case french = "fr"
    case korean = "ko"
    case portuguese = "pt"
    case italian = "it"
    case russian = "ru"
    case arabic = "ar"
    case dutch = "nl"
    case turkish = "tr"
    case swedish = "sv"
    case danish = "da"
    case norwegian = "no"
    case finnish = "fi"
    case polish = "pl"
    case czech = "cs"
    case hungarian = "hu"
    case greek = "el"

    var id: String { self.rawValue }

    var displayName: String {
        switch self {
        case .english: return LocalizationService.shared.string("languages.english")
        case .german: return LocalizationService.shared.string("languages.german")
        case .spanish: return LocalizationService.shared.string("languages.spanish")
        case .chineseSimplified: return LocalizationService.shared.string("languages.chinese_simplified")
        case .japanese: return LocalizationService.shared.string("languages.japanese")
        case .french: return LocalizationService.shared.string("languages.french")
        case .korean: return LocalizationService.shared.string("languages.korean")
        case .portuguese: return LocalizationService.shared.string("languages.portuguese")
        case .italian: return LocalizationService.shared.string("languages.italian")
        case .russian: return LocalizationService.shared.string("languages.russian")
        case .arabic: return LocalizationService.shared.string("languages.arabic")
        case .dutch: return LocalizationService.shared.string("languages.dutch")
        case .turkish: return LocalizationService.shared.string("languages.turkish")
        case .swedish: return LocalizationService.shared.string("languages.swedish")
        case .danish: return LocalizationService.shared.string("languages.danish")
        case .norwegian: return LocalizationService.shared.string("languages.norwegian")
        case .finnish: return LocalizationService.shared.string("languages.finnish")
        case .polish: return LocalizationService.shared.string("languages.polish")
        case .czech: return LocalizationService.shared.string("languages.czech")
        case .hungarian: return LocalizationService.shared.string("languages.hungarian")
        case .greek: return LocalizationService.shared.string("languages.greek")
        }
    }

    // Conform to CustomStringConvertible
    var description: String {
        displayName
    }
}
