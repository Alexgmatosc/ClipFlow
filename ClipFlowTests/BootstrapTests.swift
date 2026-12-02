import Testing
@testable import ClipFlow

@Suite("Bootstrap Tests")
struct BootstrapTests {
    @Test("App target links and runs test suite")
    func bootstrapSanityCheck() {
        #expect(true)
    }
}
