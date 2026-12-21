import Testing

@testable import Streamer

private let validKey = "AIza" + String(repeating: "x", count: 35)   // 39 chars, fake

struct APIKeyStoreTests {
    @MainActor
    @Test func startsEmpty() {
        #expect(APIKeyStore(store: InMemorySecretStore()).hasKey == false)
    }

    @MainActor
    @Test func saveTrimsAndPersists() throws {
        let mem = InMemorySecretStore()
        try APIKeyStore(store: mem).save("  \(validKey)\n")
        let reloaded = APIKeyStore(store: mem)
        #expect(reloaded.apiKey == validKey)
        #expect(reloaded.current() == validKey)
    }

    @MainActor
    @Test func savingEmptyRemoves() throws {
        let mem = InMemorySecretStore()
        let store = APIKeyStore(store: mem)
        try store.save(validKey)
        try store.save("   ")
        #expect(store.hasKey == false)
        #expect(mem.string(for: "driveAPIKey") == nil)
    }

    @Test func looksValid() {
        #expect(APIKeyStore.looksValid(validKey))
        #expect(!APIKeyStore.looksValid("hello"))
        #expect(!APIKeyStore.looksValid("BIza" + String(repeating: "x", count: 35)))
    }
}