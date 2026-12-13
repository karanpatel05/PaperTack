import Testing
import Foundation
#if os(macOS)
import AppKit
#endif
import PaperTackCore
@testable import PaperTackUI

/// The rules of the first-launch use question (owner, 2026-12-12): Home puts
/// the chosen tools first and the gallery suggests matching templates, never
/// hiding anything; the Mac asks only this question.
@Suite struct FirstLaunchQuestionsTests {
    private let home = ["home-scan", "home-new-note", "home-templates", "home-import", "home-new-folder"]

    @Test func noAnswerLeavesHomeAsItIs() {
        #expect(FirstLaunch.ordered(home, uses: []) == home)
        #expect(FirstLaunch.ordered(home, uses: [.study, .work]) == home)
    }

    @Test func chosenUsesPutTheirToolsFirst() {
        #expect(FirstLaunch.ordered(home, uses: [.pdfs]).first == "home-import")
        #expect(FirstLaunch.ordered(home, uses: [.scanning, .pdfs]) ==
                ["home-scan", "home-import", "home-new-note", "home-templates", "home-new-folder"])
        // A phone's Home has no Scan card: nothing is added either.
        let phone = Array(home.dropFirst())
        #expect(FirstLaunch.ordered(phone, uses: [.scanning, .notes]) == phone)
    }

    @Test func nothingIsEverHidden() {
        for count in 0...HomeUse.allCases.count {
            let uses = Set(HomeUse.allCases.prefix(count))
            #expect(FirstLaunch.ordered(home, uses: uses).sorted() == home.sorted())
        }
    }

    @Test func studyAndWorkSuggestTheGallerysOwnCategories() {
        #expect(FirstLaunch.suggestedCategories([.study]) == [.academic])
        #expect(FirstLaunch.suggestedCategories([.work, .study]) == [.business, .academic])
        #expect(FirstLaunch.suggestedCategories([.notes, .scanning, .pdfs]).isEmpty)
        #expect(DocumentTemplate.templates(in: .academic).map(\.rawValue) == ["classNotes", "studyPlanner", "assignmentTracker"])
        #expect(DocumentTemplate.templates(in: .business).map(\.rawValue) == ["meetingNotes", "projectPlan", "invoice", "report"])
    }

    @Test func theAnswerIsKeptAsWords() {
        let uses: Set<HomeUse> = [.work, .notes]
        #expect(FirstLaunch.stored(uses) == "notes,work")
        #expect(FirstLaunch.uses(FirstLaunch.stored(uses)) == uses)
        #expect(FirstLaunch.uses("").isEmpty && FirstLaunch.uses("nonsense,pdfs") == [.pdfs])
    }

    /// The welcome, where else PaperTack is, then the use question; on
    /// iPad the Pencil question last.
    @Test func theStepsAfterGetStarted() {
        #expect(FirstLaunch.steps(isPad: false) == [.welcome, .devices, .uses])
        #expect(FirstLaunch.steps(isPad: true) == [.welcome, .devices, .uses, .pencil])
    }

    /// A document opens with the finger drawing only on an iPad whose
    /// stored answer (the Pencil question, or the last flip) says so.
    @Test func theFingerDrawsWhenTheIPadsAnswerSaysSo() {
        #expect(FingerDrawingDefault.initial(isPad: true, stored: true))
        #expect(!FingerDrawingDefault.initial(isPad: true, stored: false))
        #expect(!FingerDrawingDefault.initial(isPad: false, stored: true))
        #expect(!FingerDrawingDefault.initial(isPad: false, stored: false))
    }

    /// Each device names the other two, each in a sentence of its own.
    @Test func eachDeviceNamesTheOtherTwo() throws {
        #expect(AppleDevice.iPhone.others == [.iPad, .mac])
        #expect(AppleDevice.iPad.others == [.iPhone, .mac])
        #expect(AppleDevice.mac.others == [.iPhone, .iPad])
        #expect(Set(AppleDevice.allCases.map(\.alsoOnTitle)).count == 3)
        let spanish = try LocalizationTests.table("es")
        #expect(spanish["first.devices.onMac"]?.contains("iPhone e iPad") == true)
    }

    /// Sync is said only with Pro, in every language: it never reads as free.
    @Test func syncIsNeverOfferedAsFree() throws {
        for language in LocalizationTests.languages {
            let detail = try #require(try LocalizationTests.table(language)["first.devices.detail"])
            let sentences = detail.split(separator: ".").filter { $0.contains("iCloud") }
            #expect(!sentences.isEmpty && sentences.allSatisfy { $0.contains("Pro") }, "\(language): \(detail)")
        }
    }

    #if os(macOS)
    @Test func theDevicesSymbolsExist() {
        for device in AppleDevice.allCases {
            #expect(NSImage(systemSymbolName: device.symbol, accessibilityDescription: nil) != nil, "\(device.symbol)")
        }
    }
    #endif

    #if DEBUG
    /// A UI test of the flow keeps its answers apart from every other run.
    @Test func aWelcomeKeyKeepsTheAnswersApart() throws {
        let suite = "FirstLaunchQuestionsTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(FirstLaunch.key("home.uses", defaults) == "home.uses")
        defaults.set("welcome-1", forKey: "PaperTackDebugWelcomeKey")
        #expect(FirstLaunch.key("home.uses", defaults) == "welcome-1.home.uses")
        #expect(FirstLaunch.key(FingerDrawingDefault.baseKey, defaults) == "welcome-1.ink.fingerDrawsByDefault")
    }
    #endif
}
