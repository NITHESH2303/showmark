import Testing
@testable import FreefallCore

@Suite struct SearchDisclosureTests {
    @Test func disclosureNamesOnlyTheSelectedSearchService() {
        let off = Disclosure.recipients(provider: "Demo", liveProvider: nil, openAIKey: false)
        #expect(off.isEmpty)
        for (backend, company) in [("exa", "Exa"), ("brave", "Brave")] {
            let recipients = Disclosure.recipients(provider: "Demo", liveProvider: nil, openAIKey: false, search: backend)
            #expect(recipients == [company])
            let notice = Disclosure.firstRun(recipients: recipients, search: backend, onRequest: true)
            #expect(notice.contains("short search phrases to \(company)"))
            #expect(!Disclosure.Consent(accepted: Set(off)).covers(recipients))
        }
    }

    @Test func childLaunchOnlySelectsOneSearchKey() {
        let off = BrainLaunch.brainKeyAccounts(provider: "Demo", liveProvider: "")
        #expect(!off.contains("EXA_API_KEY") && !off.contains("BRAVE_API_KEY"))
        #expect(BrainLaunch.brainKeyAccounts(provider: "Demo", liveProvider: "", search: "exa") == off + ["EXA_API_KEY"])
        #expect(BrainLaunch.brainKeyAccounts(provider: "Demo", liveProvider: "", search: "brave") == off + ["BRAVE_API_KEY"])
    }
}
