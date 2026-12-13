import Testing
import Foundation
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

    /// The Mac and the phone ask the use question only; the welcome comes first.
    @Test func theStepsAfterGetStarted() {
        #expect(FirstLaunch.steps(isPad: false) == [.welcome, .uses])
    }

    #if DEBUG
    /// A UI test of the flow keeps its answers apart from every other run.
    @Test func aWelcomeKeyKeepsTheAnswersApart() throws {
        let suite = "FirstLaunchQuestionsTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(FirstLaunch.key("home.uses", defaults) == "home.uses")
        defaults.set("welcome-1", forKey: "PaperTackDebugWelcomeKey")
        #expect(FirstLaunch.key("home.uses", defaults) == "welcome-1.home.uses")
    }
    #endif
}
