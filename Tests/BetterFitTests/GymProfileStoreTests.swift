import XCTest
@testable import BetterFit

final class GymProfileStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suiteName = "GymProfileStoreTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testStorageKeyIsStable() {
        XCTAssertEqual(
            GymProfileStore.storageKey,
            "betterfit.gym.profiles",
            "storage key must not change — users' saved locations depend on it"
        )
    }

    func testLoadWithoutStoredValueReturnsDefaultSet() {
        let store = GymProfileStore(defaults: defaults)

        let set = store.load()

        XCTAssertEqual(set.profiles.count, 1)
        XCTAssertEqual(set.active.name, GymProfileSet.defaultProfileName)
    }

    func testSaveThenLoadRoundTrips() {
        let store = GymProfileStore(defaults: defaults)
        var set = GymProfileSet()
        _ = set.add(name: "Garage", equipment: [.barbell, .bands])

        XCTAssertTrue(store.save(set))
        XCTAssertEqual(store.load(), set)
    }

    func testLoadFallsBackToDefaultForCorruptValue() {
        let store = GymProfileStore(defaults: defaults)
        defaults.set(Data("not json".utf8), forKey: GymProfileStore.storageKey)

        let set = store.load()

        XCTAssertEqual(set.profiles.count, 1)
        XCTAssertEqual(set.active.name, GymProfileSet.defaultProfileName)
    }

    func testCustomKeyIsolatesStorage() {
        let store = GymProfileStore(defaults: defaults, key: "betterfit.gym.other")
        var set = GymProfileSet()
        _ = set.add(name: "Garage")
        store.save(set)

        XCTAssertEqual(store.load().active.name, "Garage")
        XCTAssertEqual(
            GymProfileStore(defaults: defaults).load().active.name,
            GymProfileSet.defaultProfileName
        )
    }
}
