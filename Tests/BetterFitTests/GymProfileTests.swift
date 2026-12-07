import XCTest
@testable import BetterFit

final class GymProfileTests: XCTestCase {

    // MARK: - Defaults and invariants

    func testEmptySetSeedsOneDefaultProfile() {
        let set = GymProfileSet()

        XCTAssertEqual(set.profiles.count, 1)
        XCTAssertEqual(set.active.name, GymProfileSet.defaultProfileName)
        XCTAssertEqual(set.availableEquipment, Set(Equipment.allCases))
    }

    func testUnknownActiveIDFallsBackToFirstProfile() {
        let first = GymProfile(name: "Home", equipment: [.dumbbell])
        let second = GymProfile(name: "Commercial", equipment: [.barbell])

        let set = GymProfileSet(profiles: [first, second], activeID: UUID())

        XCTAssertEqual(set.activeID, first.id)
        XCTAssertEqual(set.active.name, "Home")
    }

    func testActiveEquipmentReflectsActiveProfile() {
        let home = GymProfile(name: "Home", equipment: [.dumbbell, .bodyweight])
        let commercial = GymProfile(name: "Commercial", equipment: [.barbell, .cable])
        var set = GymProfileSet(profiles: [home, commercial], activeID: home.id)

        XCTAssertEqual(set.availableEquipment, [.dumbbell, .bodyweight])

        set.select(commercial.id)

        XCTAssertEqual(set.availableEquipment, [.barbell, .cable])
    }

    // MARK: - Locations

    func testSelectIgnoresUnknownID() {
        let home = GymProfile(name: "Home")
        var set = GymProfileSet(profiles: [home], activeID: home.id)

        set.select(UUID())

        XCTAssertEqual(set.activeID, home.id)
    }

    func testAddAppendsSelectsAndReturnsProfile() {
        var set = GymProfileSet()
        let original = set.activeID

        let added = set.add(name: "Garage", equipment: [.barbell])

        XCTAssertEqual(set.profiles.count, 2)
        XCTAssertEqual(set.activeID, added.id)
        XCTAssertNotEqual(set.activeID, original)
        XCTAssertEqual(set.availableEquipment, [.barbell])
    }

    func testAddFallsBackToDefaultNameForBlankInput() {
        var set = GymProfileSet()

        let added = set.add(name: "   ")

        XCTAssertEqual(added.name, GymProfileSet.defaultProfileName)
    }

    func testRenameTrimsAndIgnoresBlankAndUnknown() {
        let home = GymProfile(name: "Home")
        var set = GymProfileSet(profiles: [home], activeID: home.id)

        set.rename(home.id, to: "  Home gym  ")
        XCTAssertEqual(set.active.name, "Home gym")

        set.rename(home.id, to: "   ")
        XCTAssertEqual(set.active.name, "Home gym")

        set.rename(UUID(), to: "Elsewhere")
        XCTAssertEqual(set.active.name, "Home gym")
    }

    func testRemoveActiveSelectsFirstRemainingProfile() {
        let home = GymProfile(name: "Home")
        let commercial = GymProfile(name: "Commercial")
        var set = GymProfileSet(profiles: [home, commercial], activeID: commercial.id)

        set.remove(commercial.id)

        XCTAssertEqual(set.profiles.map(\.name), ["Home"])
        XCTAssertEqual(set.activeID, home.id)
    }

    func testRemoveInactiveKeepsActiveProfile() {
        let home = GymProfile(name: "Home")
        let commercial = GymProfile(name: "Commercial")
        var set = GymProfileSet(profiles: [home, commercial], activeID: home.id)

        set.remove(commercial.id)

        XCTAssertEqual(set.activeID, home.id)
    }

    func testRemoveLastProfileRestoresDefault() {
        let home = GymProfile(name: "Home", equipment: [.dumbbell])
        var set = GymProfileSet(profiles: [home], activeID: home.id)

        set.remove(home.id)

        XCTAssertEqual(set.profiles.count, 1)
        XCTAssertEqual(set.active.name, GymProfileSet.defaultProfileName)
        XCTAssertEqual(set.availableEquipment, Set(Equipment.allCases))
    }

    func testRemoveIgnoresUnknownID() {
        let home = GymProfile(name: "Home")
        var set = GymProfileSet(profiles: [home], activeID: home.id)

        set.remove(UUID())

        XCTAssertEqual(set.profiles.map(\.name), ["Home"])
        XCTAssertEqual(set.activeID, home.id)
    }

    // MARK: - Equipment

    func testToggleAddsThenRemovesEquipment() {
        let home = GymProfile(name: "Home", equipment: [.dumbbell])
        var set = GymProfileSet(profiles: [home], activeID: home.id)

        set.toggle(.barbell, for: home.id)
        XCTAssertEqual(set.availableEquipment, [.dumbbell, .barbell])

        set.toggle(.dumbbell, for: home.id)
        XCTAssertEqual(set.availableEquipment, [.barbell])
    }

    func testToggleOnlyAffectsNamedProfile() {
        let home = GymProfile(name: "Home", equipment: [.dumbbell])
        let commercial = GymProfile(name: "Commercial", equipment: [.barbell])
        var set = GymProfileSet(profiles: [home, commercial], activeID: home.id)

        set.toggle(.cable, for: commercial.id)

        XCTAssertEqual(set.profile(id: home.id)?.equipment, [.dumbbell])
        XCTAssertEqual(set.profile(id: commercial.id)?.equipment, [.barbell, .cable])
    }

    func testSetEquipmentReplacesAndIgnoresUnknownID() {
        let home = GymProfile(name: "Home", equipment: [.dumbbell, .barbell])
        var set = GymProfileSet(profiles: [home], activeID: home.id)

        set.setEquipment([.bodyweight], for: home.id)
        XCTAssertEqual(set.availableEquipment, [.bodyweight])

        set.setEquipment([.cable], for: UUID())
        XCTAssertEqual(set.availableEquipment, [.bodyweight])
    }

    // MARK: - Codable round trip

    func testEncodesAndDecodesRoundTrip() throws {
        var set = GymProfileSet()
        _ = set.add(name: "Garage", equipment: [.barbell, .bands])

        let data = try JSONEncoder().encode(set)
        let decoded = try JSONDecoder().decode(GymProfileSet.self, from: data)

        XCTAssertEqual(decoded, set)
        XCTAssertEqual(decoded.active.name, "Garage")
        XCTAssertEqual(decoded.availableEquipment, [.barbell, .bands])
    }

    func testDecodingEmptyProfilesRestoresDefault() throws {
        let json = Data(#"{"profiles":[],"activeID":"\#(UUID().uuidString)"}"#.utf8)

        let decoded = try JSONDecoder().decode(GymProfileSet.self, from: json)

        XCTAssertEqual(decoded.profiles.count, 1)
        XCTAssertEqual(decoded.active.name, GymProfileSet.defaultProfileName)
    }
}
