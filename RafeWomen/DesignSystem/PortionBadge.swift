//
//  PortionBadge.swift
//  RafeWomen
//
//  One logged food's portion, shown the same way on every list. The amount is
//  the serving multiplier rounded to the nearest quarter ("½", "1½"), with the
//  weight in grams in brackets when the entry knows one.
//

import SwiftUI

struct PortionBadge: View {
    /// How much of the reference serving was eaten.
    let multiplier: Double
    /// Grams in one reference serving, when the entry knows its weight.
    var gramsPerServing: Double? = nil
    /// Present where tapping the badge opens the portion slider.
    var onTap: (() -> Void)? = nil
    /// Matched to the detail line the badge sits in.
    var font: Font = .system(size: 10, weight: .medium)

    private var isSingle: Bool { abs(multiplier - 1) < 0.001 }

    private var eatenGrams: Double? {
        guard let gramsPerServing, gramsPerServing.isFinite, gramsPerServing > 0 else { return nil }
        return gramsPerServing * multiplier
    }

    var body: some View {
        Group {
            if let onTap {
                Button(action: onTap) { capsule }
                    .buttonStyle(.rafePress)
            } else {
                capsule
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spokenLabel))
        .accessibilityAddTraits(onTap == nil ? [] : .isButton)
        .accessibilityHint(Text(onTap == nil ? "" : "Tap to adjust how much you ate"))
    }

    private var capsule: some View {
        HStack(spacing: 3) {
            RafeBowlShape()
                .stroke(Theme.textSecondary,
                        style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
                .frame(width: 10, height: 10)
                .padding(.trailing, 1)
            Text(ServingMath.fraction(multiplier))
                .foregroundStyle(isSingle ? Theme.textSecondary : Theme.accent)
            Text(PortionText.noun(multiplier))
                .foregroundStyle(Theme.textSecondary)
            if let eatenGrams {
                Text("(\(Int(eatenGrams.rounded())) g)")
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .font(font)
        .padding(.horizontal, 6)
        .padding(.vertical, 1.5)
        .background(Capsule().fill(Theme.surfaceInset))
        .fixedSize()
    }

    /// Spelled out for VoiceOver: "1.5 servings, 60 grams".
    private var spokenLabel: String {
        var parts = [PortionText.spokenServings(multiplier)]
        if let eatenGrams {
            parts.append(String(localized: "\(Int(eatenGrams.rounded())) grams"))
        }
        return parts.joined(separator: ", ")
    }
}

enum PortionText {
    /// One serving or less reads singular — "½ serving", not "0.5 servings".
    static func noun(_ multiplier: Double) -> String {
        multiplier <= 1.0
            ? String(localized: "serving", comment: "Portion badge: one serving or less")
            : String(localized: "servings", comment: "Portion badge: more than one serving")
    }

    static func spokenServings(_ multiplier: Double) -> String {
        let amount = multiplier.formatted(.number.precision(.fractionLength(0...2)))
        return "\(amount) \(noun(multiplier))"
    }
}

extension Meal {
    /// The stored multiplier, guarded against the empty or corrupt values an
    /// older record can carry.
    var portionMultiplier: Double {
        servingMultiplier.isFinite && servingMultiplier > 0 ? servingMultiplier : 1
    }

    /// Grams in the meal's reference serving, parsed from its notes or title.
    var portionGramsPerServing: Double? {
        RootNorm.grams(in: notes ?? "") ?? RootNorm.grams(in: title)
    }
}
