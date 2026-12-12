import SwiftUI
import UIKit

enum AccentPalette: String, CaseIterable, Identifiable, Codable {
    case ocean, mint, grape, sunset, graphite, forest, sakura, citrus, midnight
    case sand, coral, lavender, teal, ruby, gold, emerald, indigo, peach
    case slate, rose, aqua, crimson, lime, violet, bronze

    var id: String { rawValue }
    var displayName: String { style.name }
    var previewSymbolColor: Color { style.end }
    var chartGradient: [Color] {
        let colors = style
        return [colors.start, colors.end]
    }
    var secondaryChartGradient: [Color] { chartGradient.reversed().map { $0.opacity(0.94) } }

    private var style: (name: String, start: Color, end: Color) {
        func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        func graphite(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, dark: CGFloat) -> Color {
            Color(UIColor { traits in
                traits.userInterfaceStyle == .dark ? UIColor(white: dark, alpha: 1)
                    : UIColor(red: r, green: g, blue: b, alpha: 1)
            })
        }

        return switch self {
        case .ocean: ("オーシャン", rgb(0.00, 0.50, 0.96), rgb(0.17, 0.79, 0.87))
        case .mint: ("ミント", rgb(0.09, 0.66, 0.64), rgb(0.50, 0.90, 0.83))
        case .grape: ("グレープ", rgb(0.56, 0.33, 0.82), rgb(0.94, 0.45, 0.77))
        case .sunset: ("サンセット", rgb(0.90, 0.21, 0.28), rgb(0.99, 0.61, 0.30))
        case .graphite: ("グラファイト", graphite(0.23, 0.26, 0.30, dark: 0.78), graphite(0.42, 0.45, 0.50, dark: 0.90))
        case .forest: ("フォレスト", rgb(0.16, 0.56, 0.35), rgb(0.39, 0.77, 0.48))
        case .sakura: ("サクラ", rgb(0.83, 0.54, 0.91), rgb(0.97, 0.72, 0.83))
        case .citrus: ("シトラス", rgb(0.99, 0.55, 0.21), rgb(0.98, 0.82, 0.31))
        case .midnight: ("ミッドナイト", rgb(0.13, 0.22, 0.44), rgb(0.32, 0.46, 0.78))
        case .sand: ("サンド", rgb(0.92, 0.74, 0.48), rgb(0.94, 0.86, 0.70))
        case .coral: ("コーラル", rgb(1.00, 0.50, 0.45), rgb(1.00, 0.70, 0.60))
        case .lavender: ("ラベンダー", rgb(0.70, 0.55, 0.90), rgb(0.85, 0.75, 0.95))
        case .teal: ("ティール", rgb(0.00, 0.55, 0.55), rgb(0.25, 0.75, 0.75))
        case .ruby: ("ルビー", rgb(0.88, 0.07, 0.37), rgb(0.95, 0.35, 0.50))
        case .gold: ("ゴールド", rgb(1.00, 0.68, 0.26), rgb(1.00, 0.84, 0.00))
        case .emerald: ("エメラルド", rgb(0.00, 0.60, 0.40), rgb(0.20, 0.80, 0.55))
        case .indigo: ("インディゴ", rgb(0.29, 0.00, 0.51), rgb(0.45, 0.25, 0.70))
        case .peach: ("ピーチ", rgb(1.00, 0.80, 0.64), rgb(1.00, 0.63, 0.48))
        case .slate: ("スレート", rgb(0.44, 0.50, 0.56), rgb(0.60, 0.68, 0.75))
        case .rose: ("ローズ", rgb(0.95, 0.30, 0.50), rgb(1.00, 0.55, 0.65))
        case .aqua: ("アクア", rgb(0.00, 0.80, 0.95), rgb(0.40, 0.90, 1.00))
        case .crimson: ("クリムゾン", rgb(0.70, 0.15, 0.25), rgb(0.86, 0.08, 0.24))
        case .lime: ("ライム", rgb(0.50, 0.85, 0.20), rgb(0.70, 0.95, 0.40))
        case .violet: ("バイオレット", rgb(0.55, 0.25, 0.70), rgb(0.75, 0.45, 0.85))
        case .bronze: ("ブロンズ", rgb(0.80, 0.50, 0.20), rgb(0.90, 0.65, 0.40))
        }
    }
}
