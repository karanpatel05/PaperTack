import PaperTackCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// What PaperTack will be used for, asked once after the welcome screen's
/// Get started (owner, 2026-12-12; the PM's approved wording). The answer
/// stays in this device's settings: it is not in the library, not synced,
/// and nothing leaves the device. It only reorders and suggests: Home puts
/// the chosen tools first and the template gallery shows the matching
/// templates first. Nothing is ever hidden, and Skip (or no choice) leaves
/// everything as it was.
enum HomeUse: String, CaseIterable, Sendable {
    case notes, scanning, pdfs, study, work

    var title: String {
        switch self {
        case .notes: L10n.firstUseNotes
        case .scanning: L10n.firstUseScanning
        case .pdfs: L10n.firstUsePDFs
        case .study: L10n.firstUseStudy
        case .work: L10n.firstUseWork
        }
    }

    var symbol: String {
        switch self {
        case .notes: "pencil.and.scribble"
        case .scanning: "doc.viewfinder"
        case .pdfs: "doc.richtext"
        case .study: "graduationcap"
        case .work: "briefcase"
        }
    }

    /// The Home card this use puts first, if any.
    var homeActionID: String? {
        switch self {
        case .notes: "home-new-note"
        case .scanning: "home-scan"
        case .pdfs: "home-import"
        case .study, .work: nil
        }
    }

    /// The gallery's own category this use suggests, if any.
    var templateCategory: DocumentTemplate.Category? {
        switch self {
        case .study: .academic
        case .work: .business
        case .notes, .scanning, .pdfs: nil
        }
    }
}

/// The first-launch screens, in order: the welcome, where else PaperTack
/// is (owner, 2026-12-12), then the use question.
enum FirstLaunchStep: String, Equatable, Sendable {
    case welcome, devices, uses, pencil
}

enum FirstLaunch {
    /// The settings key for the chosen uses (comma-separated raw values).
    static let usesBaseKey = "home.uses"

    /// The key an answer is kept under. A debug run launched with
    /// `-PaperTackDebugWelcomeKey <k>` (a UI test of this flow) keeps its
    /// answers under `<k>.<base>`, apart from every other run; those start
    /// fresh on a throwaway library (`DocumentUtilitiesStorage`).
    static func key(_ base: String, _ defaults: UserDefaults = .standard) -> String {
        #if DEBUG
        if let welcome = defaults.string(forKey: "PaperTackDebugWelcomeKey") { return welcome + "." + base }
        #endif
        return base
    }

    /// On iPad the Pencil question comes last (commit B, 2026-12-13).
    static func steps(isPad: Bool) -> [FirstLaunchStep] {
        isPad ? [.welcome, .devices, .uses, .pencil] : [.welcome, .devices, .uses]
    }

    @MainActor static var isPad: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        false
        #endif
    }

    static func uses(_ stored: String) -> Set<HomeUse> {
        Set(stored.split(separator: ",").compactMap { HomeUse(rawValue: String($0)) })
    }

    static func stored(_ uses: Set<HomeUse>) -> String {
        HomeUse.allCases.filter(uses.contains).map(\.rawValue).joined(separator: ",")
    }

    /// The uses this device was set up with.
    static var chosenUses: Set<HomeUse> {
        uses(UserDefaults.standard.string(forKey: key(usesBaseKey)) ?? "")
    }

    /// Home's quick actions with the chosen uses' cards first, each group in
    /// its own order. Nothing is removed: the same cards, reordered.
    static func ordered(_ ids: [String], uses: Set<HomeUse>) -> [String] {
        let first = Set(uses.compactMap(\.homeActionID))
        return ids.filter(first.contains) + ids.filter { !first.contains($0) }
    }

    /// The gallery's own categories the chosen uses suggest, in the gallery's order.
    static func suggestedCategories(_ uses: Set<HomeUse>) -> [DocumentTemplate.Category] {
        let wanted = Set(uses.compactMap(\.templateCategory))
        return DocumentTemplate.Category.allCases.filter(wanted.contains)
    }
}

/// After the welcome screen's Get started, the questions, then `finish`,
/// which marks the welcome done and lets the one-time Pro offer come: the
/// offer waits for `welcomeCompleted`, set only here, so it cannot land on
/// top of a question (it is also asked for when the app comes back to the
/// front).
struct FirstLaunchFlow: View {
    let finish: () -> Void
    @State private var step: FirstLaunchStep = Self.firstStep

    /// Debug builds only: `-PaperTackDebugFirstLaunchStep devices` (or `uses`)
    /// opens on that screen, so it can be looked at on the Mac without a click.
    private static var firstStep: FirstLaunchStep {
        #if DEBUG
        if let step = UserDefaults.standard.string(forKey: "PaperTackDebugFirstLaunchStep")
            .flatMap(FirstLaunchStep.init(rawValue:)) { return step }
        #endif
        return .welcome
    }

    var body: some View {
        switch step {
        case .welcome: WelcomeView { advance() }
        case .devices: OtherDevicesScreen(next: advance)
        case .pencil: PencilQuestion(next: advance)
        case .uses: FirstUseQuestion(next: advance)
        }
    }

    private func advance() {
        let steps = FirstLaunch.steps(isPad: FirstLaunch.isPad)
        if let index = steps.firstIndex(of: step), index + 1 < steps.count {
            step = steps[index + 1]
        } else {
            finish()
        }
    }
}

/// "What will you use PaperTack for?": any number of uses, Continue, or Skip.
struct FirstUseQuestion: View {
    let next: () -> Void
    @State private var chosen: Set<HomeUse> = []
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(L10n.firstUsesTitle)
                    .font(.app(.largeTitle, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("first-uses-title")
                Text(L10n.firstUsesDetail)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("first-uses-detail")
                VStack(spacing: 0) {
                    ForEach(HomeUse.allCases, id: \.self) { use in
                        row(use)
                        if use != HomeUse.allCases.last { Divider().padding(.leading, 16) }
                    }
                }
                .modifier(PremiumCard())
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicatorsFlash(onAppear: true)
        .safeAreaInset(edge: .top, spacing: 0) { skipBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { continueBar }
        .background(Theme.libraryBackground)
    }

    private func row(_ use: HomeUse) -> some View {
        let isOn = chosen.contains(use)
        return Button {
            if isOn { chosen.remove(use) } else { chosen.insert(use) }
        } label: {
            let mark = Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            let words = Text(use.title)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            // At the accessibility sizes the mark goes above the words, which
            // then have the row's whole width ("manuscrite" broke beside it
            // on a phone at the largest size), as the paywall's list does.
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) { mark; words }
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 12) {
                        Image(systemName: use.symbol).foregroundStyle(Theme.accent).frame(width: 28).accessibilityHidden(true)
                        words
                        Spacer(minLength: 8)
                        mark
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("first-use-\(use.rawValue)")
    }

    private var skipBar: some View {
        HStack {
            Spacer()
            Button(L10n.firstSkip) { save([]) }
                .font(.app(.body))
                .frame(minHeight: 44)
                .accessibilityIdentifier("first-skip")
        }
        .padding(.horizontal, 20)
        .background(Theme.libraryBackground)
    }

    private var continueBar: some View {
        FirstLaunchContinueBar { save(chosen) }
    }

    /// Kept in this device's settings, never in the library.
    private func save(_ uses: Set<HomeUse>) {
        UserDefaults.standard.set(FirstLaunch.stored(uses), forKey: FirstLaunch.key(FirstLaunch.usesBaseKey))
        next()
    }
}

/// Continue, pinned under a first-launch screen: the same button on each.
struct FirstLaunchContinueBar: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(L10n.firstContinue)
                .font(.app(.headline))
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(.white)
                .background(Theme.headerGradient, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(PremiumButtonStyle())
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier("first-continue")
        .frame(maxWidth: 420)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(Theme.libraryBackground)
    }
}

/// The devices PaperTack is on. One App Store record holds all three, so one
/// Pro subscription covers them (the owner, 2026-12-12: the record shows
/// iOS and macOS).
enum AppleDevice: String, CaseIterable, Sendable {
    case iPhone, iPad, mac

    /// This device.
    @MainActor static var current: AppleDevice {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad ? .iPad : .iPhone
        #else
        .mac
        #endif
    }

    /// The two this one is not, in the order iPhone, iPad, Mac.
    var others: [AppleDevice] { Self.allCases.filter { $0 != self } }

    var symbol: String {
        switch self {
        case .iPhone: "iphone"
        case .iPad: "ipad"
        case .mac: "laptopcomputer"
        }
    }

    /// "PaperTack is also on …" naming the other two: a whole sentence for
    /// each device, because Spanish says "iPhone e iPad".
    var alsoOnTitle: String {
        switch self {
        case .iPhone: L10n.firstDevicesOnPhone
        case .iPad: L10n.firstDevicesOnPad
        case .mac: L10n.firstDevicesOnMac
        }
    }
}

/// After the welcome: PaperTack is also on the reader's other kinds of
/// device, from the App Store there (owner, 2026-12-12: no link, just ask).
/// Pro is said with sync, so sync never reads as free. Continue only: there
/// is nothing to skip.
struct OtherDevicesScreen: View {
    let next: () -> Void
    private var device: AppleDevice { .current }

    var body: some View {
        // In the middle of the room above Continue, as the welcome is (the
        // PM: at the top of an empty Mac window it looked unfinished); at the
        // largest size on a phone it is taller than the room and scrolls.
        CentredScrollView { _ in
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 24) {
                    ForEach(device.others, id: \.self) { other in
                        Image(systemName: other.symbol)
                            .font(.system(size: 44, weight: .light))
                            .foregroundStyle(Theme.accent)
                    }
                }
                // The title names them.
                .accessibilityHidden(true)
                Text(device.alsoOnTitle)
                    .font(.app(.largeTitle, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("first-devices-title")
                Text(L10n.firstDevicesDetail)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("first-devices-detail")
            }
            .padding(24)
            .frame(maxWidth: 560, alignment: .leading)
        }
        .scrollIndicatorsFlash(onAppear: true)
        .safeAreaInset(edge: .bottom, spacing: 0) { FirstLaunchContinueBar(action: next) }
        .background(Theme.libraryBackground)
    }
}

/// What a finger does on a page when a document opens, on iPad: the Pencil
/// question's answer, and since then the last flip of Draw with Finger
/// (the PM, 2026-12-12). Each open document then keeps its own switch.
/// Phones and the Mac are left as they were: off, and on a phone a markup
/// tool turns it on for that document.
enum FingerDrawingDefault {
    static let baseKey = "ink.fingerDrawsByDefault"

    /// The value a document starts with.
    static func initial(isPad: Bool, stored: Bool) -> Bool { isPad && stored }

    @MainActor static var initial: Bool {
        initial(isPad: FirstLaunch.isPad, stored: UserDefaults.standard.bool(forKey: FirstLaunch.key(baseKey)))
    }

    /// Kept for the documents opened after this one (iPad only).
    @MainActor static func record(_ on: Bool) {
        guard FirstLaunch.isPad else { return }
        UserDefaults.standard.set(on, forKey: FirstLaunch.key(baseKey))
    }
}

/// iPad only: "Do you write with an Apple Pencil?" Either card ends the
/// question and sets what a finger does when a document opens; Skip leaves
/// it as it is (the finger scrolls, the Pencil writes). Draw with Finger
/// changes it any time.
struct PencilQuestion: View {
    let next: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        CentredScrollView { _ in
            VStack(alignment: .leading, spacing: 20) {
                Text(L10n.firstPencilTitle)
                    .font(.app(.largeTitle, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("first-pencil-title")
                Text(L10n.firstPencilDetail)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("first-pencil-detail")
                // Side by side, or one above the other at the accessibility sizes.
                let cards = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                cards {
                    card(L10n.firstPencilYes, L10n.firstPencilYesDetail, symbol: "applepencil",
                         id: "first-pencil-yes", fingerDraws: false)
                    card(L10n.firstPencilFinger, L10n.firstPencilFingerDetail, symbol: "hand.draw",
                         id: "first-pencil-finger", fingerDraws: true)
                }
                // Side by side, both as tall as the taller (the PM: the finger
                // card stood taller than the Pencil card).
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
            .frame(maxWidth: 600, alignment: .leading)
        }
        .scrollIndicatorsFlash(onAppear: true)
        .safeAreaInset(edge: .top, spacing: 0) { skipBar }
        .background(Theme.libraryBackground)
    }

    private func card(_ title: String, _ detail: String, symbol: String, id: String, fingerDraws: Bool) -> some View {
        Button { choose(fingerDraws) } label: {
            VStack(alignment: .leading, spacing: 8) {
                // Each symbol in a box of one size, so the titles line up.
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 40, height: 40, alignment: .leading)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.app(.headline))
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(PremiumCard())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private var skipBar: some View {
        HStack {
            Spacer()
            Button(L10n.firstSkip) { next() }
                .font(.app(.body))
                .frame(minHeight: 44)
                .accessibilityIdentifier("first-skip")
        }
        .padding(.horizontal, 20)
        .background(Theme.libraryBackground)
    }

    private func choose(_ fingerDraws: Bool) {
        UserDefaults.standard.set(fingerDraws, forKey: FirstLaunch.key(FingerDrawingDefault.baseKey))
        next()
    }
}
