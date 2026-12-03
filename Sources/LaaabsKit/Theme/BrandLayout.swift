// the layout every app builds its screens from, taken from paaager's (shared/design and its iPhone
// app's components), so the apps and haaarness stop drawing their own: the same spacing, the same
// cards, the same rows, on the Mac and on the iPhone. paaager is the reference: what it drew is what
// these draw.

import SwiftUI

/// the measures a screen is laid out with, on top of `BrandSpacing` and `BrandRadius`.
public enum BrandLayout {
    /// inside a card, left and right.
    public static let cardPadding: CGFloat = 14
    /// a row's corners, when a row is drawn on its own.
    public static let radiusRow: CGFloat = 7
    /// a control's corners: a field, a chip.
    public static let radiusControl: CGFloat = BrandRadius.r8
    /// a card's corners.
    public static let radiusCard: CGFloat = BrandRadius.r10
    /// a screen's edge on the iPhone.
    public static let screenEdge: CGFloat = BrandSpacing.s16
    /// between the blocks of a screen.
    public static let blockSpacing: CGFloat = BrandSpacing.s24
}

// MARK: - titles

/// a screen's title in outfit, where a navigation bar would put its large title: a screen with no
/// back button hides the bar and shows this.
public struct BrandScreenTitle: View {
    let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .font(.brandDisplay)
            .foregroundStyle(BrandColors.on)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, BrandSpacing.s8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// a section's label over a list or a card: a caption on the white ladder, with an optional count.
public struct BrandSectionLabel: View {
    let title: String
    let count: Int?

    public init(_ title: String, count: Int? = nil) {
        self.title = title
        self.count = count
    }

    public var body: some View {
        HStack(spacing: 6) {
            Text(title)
            if let count { Text("\(count)").monospacedDigit().foregroundStyle(BrandColors.onTertiary) }
            Spacer(minLength: 0)
        }
        .font(.brandCaption)
        .foregroundStyle(BrandColors.onSecondary)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - cards

/// rows in one card with hairlines between them: on the Mac the track fill, on the iPhone the
/// elevated card with a hairline edge. `inset` starts each hairline after a leading icon. macOS 15:
/// it lays its rows out with `Group(subviews:)`.
@available(macOS 15, iOS 18, *)
public struct BrandCard<Content: View>: View {
    let inset: CGFloat
    @ViewBuilder let content: Content

    public init(hairlineInset inset: CGFloat = 0, @ViewBuilder content: () -> Content) {
        self.inset = inset
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group(subviews: content) { subviews in
                ForEach(Array(subviews.enumerated()), id: \.offset) { index, subview in
                    if index > 0 { BrandHLine().padding(.leading, inset) }
                    subview.padding(.vertical, BrandCardStyle.rowPadding)
                }
            }
        }
        .padding(.horizontal, BrandLayout.cardPadding)
        #if os(macOS)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandColors.surfaceTrack, in: RoundedRectangle(cornerRadius: BrandLayout.radiusCard))
        #else
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandHairlineBorder(cornerRadius: BrandLayout.radiusCard, fill: BrandColors.surfaceElevated)
        #endif
    }
}

/// a section of a screen: its label (with an optional badge, such as "this Mac only") over a card of rows.
@available(macOS 15, iOS 18, *)
public struct BrandSection<Content: View>: View {
    let title: String
    let badge: String?
    @ViewBuilder let content: Content

    public init(_ title: String, badge: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.badge = badge
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: BrandCardStyle.titleSpacing) {
            HStack(spacing: BrandSpacing.s8) {
                Text(title)
                    .font(BrandCardStyle.titleFont)
                    .foregroundStyle(BrandColors.onSecondary)
                    .accessibilityAddTraits(.isHeader)
                if let badge { BrandBadge(text: badge) }
                Spacer(minLength: 0)
            }
            BrandCard { content }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum BrandCardStyle {
    #if os(macOS)
    static let titleFont = Font.brandBody
    static let titleSpacing: CGFloat = 10
    static let rowPadding: CGFloat = BrandSpacing.s8
    #else
    static let titleFont = Font.brandCaption
    static let titleSpacing: CGFloat = BrandSpacing.s8
    static let rowPadding: CGFloat = BrandSpacing.s12
    #endif
}

// MARK: - rows

/// a setting: its title, a line of detail, and its control beside it; or under it, `stacked`, when
/// the control is wide for a narrow screen. `badge` marks it, such as "this Mac only".
public struct BrandSettingRow<Control: View>: View {
    let title: String
    let detail: String?
    let badge: String?
    let stacked: Bool
    @ViewBuilder let control: Control

    public init(_ title: String, detail: String? = nil, badge: String? = nil, stacked: Bool = false,
                @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.badge = badge
        self.stacked = stacked
        self.control = control()
    }

    public var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: BrandSpacing.s8) {
                    words
                    control
                }
            } else {
                HStack(alignment: .center, spacing: BrandSpacing.s16) {
                    words
                    Spacer(minLength: 0)
                    control
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(title).font(.brandBody).foregroundStyle(BrandColors.on)
                if let badge { BrandBadge(text: badge) }
            }
            if let detail {
                Text(detail)
                    .font(.brandCaption)
                    .foregroundStyle(BrandColors.onSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension BrandSettingRow where Control == EmptyView {
    /// a row with no control: a title and its detail.
    public init(_ title: String, detail: String? = nil, badge: String? = nil) {
        self.init(title, detail: detail, badge: badge) { EmptyView() }
    }
}

/// a status line: an icon, a label, and what it is on the right, a green check or the quiet word.
public struct BrandStatusRow: View {
    let symbol: String
    let title: String
    let value: String
    let detail: String?
    let isGood: Bool
    let isMono: Bool

    public init(symbol: String, title: String, value: String, detail: String? = nil, isGood: Bool,
                isMono: Bool = false) {
        self.symbol = symbol
        self.title = title
        self.value = value
        self.detail = detail
        self.isGood = isGood
        self.isMono = isMono
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: BrandSpacing.s12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(BrandColors.onSecondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: BrandSpacing.s2) {
                Text(title).font(.brandBody).foregroundStyle(BrandColors.on)
                if let detail {
                    Text(detail).font(.brandCaption).foregroundStyle(BrandColors.onSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: BrandSpacing.s8)
            HStack(spacing: 5) {
                if isGood { Image(systemName: "checkmark.circle.fill").imageScale(.small) }
                Text(value)
                    .font(isMono ? .brandMono : .brandCaption)
                    .lineLimit(1)
            }
            // the value is a word or two: it keeps its width, and the title and detail wrap instead
            .fixedSize()
            .foregroundStyle(isGood ? BrandColors.success : BrandColors.onSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - notices

/// a notice in a screen: an icon in its tint, a title, a line, and an optional quiet action. a
/// screen keeps its one cyan for its main action, so a notice never brings a second one.
public struct BrandNotice: View {
    let systemImage: String
    let tint: Color
    let title: String
    let message: String
    let actionTitle: String?
    let action: (() -> Void)?

    public init(systemImage: String, tint: Color = BrandColors.onSecondary, title: String, message: String,
                actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.systemImage = systemImage
        self.tint = tint
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        HStack(alignment: .center, spacing: BrandSpacing.s12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: BrandSpacing.s2) {
                Text(title).font(.brandBody).foregroundStyle(BrandColors.on)
                Text(message).font(.brandCaption).foregroundStyle(BrandColors.onSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let actionTitle, let action {
                PillButton(actionTitle, kind: .secondary, action: action)
            }
        }
        .padding(BrandSpacing.s12)
        .background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: BrandLayout.radiusCard))
        .overlay(RoundedRectangle(cornerRadius: BrandLayout.radiusCard).strokeBorder(tint.opacity(0.20), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// the house background behind a whole screen.
    public func brandScreenBackground() -> some View {
        background(BrandColors.surface.ignoresSafeArea())
    }
}
