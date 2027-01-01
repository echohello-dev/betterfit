import XCTest
@testable import BetterFit

final class GymPresetsTests: XCTestCase {

    // MARK: - GymPreset definitions

    func testAllPresetsAreAvailableInOrder() {
        XCTAssertEqual(
            GymPreset.allCases,
            [.commercialGym, .homeGym, .garageBarbell, .hotelTravel, .bodyweightOnly]
        )
    }

    func testPresetIdentityAndCopy() {
        let presets = GymPreset.allCases
        XCTAssertEqual(Set(presets.map(\.id)).count, presets.count)
        XCTAssertEqual(Set(presets.map(\.displayName)).count, presets.count)
        for preset in presets {
            XCTAssertEqual(preset.id, preset.rawValue)
            XCTAssertFalse(preset.displayName.isEmpty)
            XCTAssertFalse(preset.subtitle.isEmpty)
            XCTAssertFalse(preset.iconName.isEmpty)
        }
    }

    func testCommercialGymUsesEveryEquipmentCase() {
        XCTAssertEqual(GymPreset.commercialGym.defaultEquipment, Set(Equipment.allCases))
        XCTAssertEqual(GymPreset.commercialGym.displayName, "Commercial Gym")
    }

    func testHomeGymEquipment() {
        XCTAssertEqual(
            GymPreset.homeGym.defaultEquipment,
            [.dumbbell, .bands, .bodyweight, .other]
        )
        XCTAssertEqual(GymPreset.homeGym.displayName, "Home Gym")
    }

    func testGarageBarbellEquipment() {
        XCTAssertEqual(
            GymPreset.garageBarbell.defaultEquipment,
            [.barbell, .dumbbell, .kettlebell, .bodyweight]
        )
        XCTAssertEqual(GymPreset.garageBarbell.displayName, "Garage Barbell")
    }

    func testHotelTravelEquipment() {
        XCTAssertEqual(
            GymPreset.hotelTravel.defaultEquipment,
            [.dumbbell, .bands, .bodyweight]
        )
        XCTAssertEqual(GymPreset.hotelTravel.displayName, "Hotel / Travel")
    }

    func testBodyweightOnlyEquipment() {
        XCTAssertEqual(GymPreset.bodyweightOnly.defaultEquipment, [.bodyweight])
        XCTAssertEqual(GymPreset.bodyweightOnly.displayName, "Bodyweight Only")
    }

    func testPresetDefaultWeights() {
        XCTAssertEqual(GymPreset.commercialGym.defaultBarWeightKg, 20.0)
        XCTAssertEqual(GymPreset.commercialGym.defaultMaxDumbbellKg, 45.0)

        XCTAssertEqual(GymPreset.homeGym.defaultBarWeightKg, 20.0)
        XCTAssertEqual(GymPreset.homeGym.defaultMaxDumbbellKg, 30.0)

        XCTAssertEqual(GymPreset.garageBarbell.defaultBarWeightKg, 20.0)
        XCTAssertEqual(GymPreset.garageBarbell.defaultMaxDumbbellKg, 45.0)

        XCTAssertEqual(GymPreset.hotelTravel.defaultBarWeightKg, 20.0)
        XCTAssertEqual(GymPreset.hotelTravel.defaultMaxDumbbellKg, 25.0)

        XCTAssertEqual(GymPreset.bodyweightOnly.defaultBarWeightKg, 20.0)
        XCTAssertEqual(GymPreset.bodyweightOnly.defaultMaxDumbbellKg, 0.0)
    }

    func testMakeProfileCarriesPresetDefaults() {
        for preset in GymPreset.allCases {
            let profile = preset.makeProfile()

            XCTAssertEqual(profile.name, preset.displayName)
            XCTAssertEqual(profile.equipment, preset.defaultEquipment)
            XCTAssertEqual(profile.barWeightKg, preset.defaultBarWeightKg)
            XCTAssertEqual(profile.maxDumbbellKg, preset.defaultMaxDumbbellKg)
            XCTAssertEqual(profile.weightIncrementKg, GymProfile.defaultWeightIncrementKg)
        }
    }

    // MARK: - GymProfile weight defaults

    func testGymProfileWeightDefaults() {
        let profile = GymProfile(name: "Home")

        XCTAssertEqual(profile.barWeightKg, 20.0)
        XCTAssertEqual(profile.maxDumbbellKg, 45.0)
        XCTAssertEqual(profile.weightIncrementKg, 2.5)
        XCTAssertEqual(GymProfile.defaultBarWeightKg, 20.0)
        XCTAssertEqual(GymProfile.defaultMaxDumbbellKg, 45.0)
        XCTAssertEqual(GymProfile.defaultWeightIncrementKg, 2.5)
    }

    func testGymProfileAcceptsCustomWeightSettings() {
        let profile = GymProfile(
            name: "Garage",
            equipment: [.barbell, .dumbbell],
            barWeightKg: 15.0,
            maxDumbbellKg: 32.5,
            weightIncrementKg: 1.25
        )

        XCTAssertEqual(profile.barWeightKg, 15.0)
        XCTAssertEqual(profile.maxDumbbellKg, 32.5)
        XCTAssertEqual(profile.weightIncrementKg, 1.25)
    }

    // MARK: - GymProfileSet weight updates

    func testSetWeightSettingsUpdatesOnlyNamedProfile() {
        let home = GymProfile(name: "Home")
        let commercial = GymProfile(name: "Commercial")
        var set = GymProfileSet(profiles: [home, commercial], activeID: home.id)

        set.setWeightSettings(
            barWeightKg: 15.0,
            maxDumbbellKg: 60.0,
            weightIncrementKg: 5.0,
            for: commercial.id
        )

        XCTAssertEqual(set.profile(id: home.id)?.barWeightKg, 20.0)
        XCTAssertEqual(set.profile(id: home.id)?.maxDumbbellKg, 45.0)
        XCTAssertEqual(set.profile(id: home.id)?.weightIncrementKg, 2.5)
        XCTAssertEqual(set.profile(id: commercial.id)?.barWeightKg, 15.0)
        XCTAssertEqual(set.profile(id: commercial.id)?.maxDumbbellKg, 60.0)
        XCTAssertEqual(set.profile(id: commercial.id)?.weightIncrementKg, 5.0)
    }

    func testSetWeightSettingsIgnoresUnknownIDAndInvalidValues() {
        let home = GymProfile(name: "Home")
        var set = GymProfileSet(profiles: [home], activeID: home.id)

        set.setWeightSettings(
            barWeightKg: -5.0,
            maxDumbbellKg: -.infinity,
            weightIncrementKg: 0.0,
            for: home.id
        )
        XCTAssertEqual(set.active.barWeightKg, 20.0)
        XCTAssertEqual(set.active.maxDumbbellKg, 45.0)
        XCTAssertEqual(set.active.weightIncrementKg, 2.5)

        set.setWeightSettings(barWeightKg: 15.0, for: UUID())
        XCTAssertEqual(set.active.barWeightKg, 20.0)
    }

    func testAddingPresetAppendsAndActivates() {
        var set = GymProfileSet()
        let originalID = set.activeID

        let added = set.add(.garageBarbell)

        XCTAssertEqual(set.profiles.count, 2)
        XCTAssertEqual(set.activeID, added.id)
        XCTAssertNotEqual(set.activeID, originalID)
        XCTAssertEqual(added.name, GymPreset.garageBarbell.displayName)
        XCTAssertEqual(added.equipment, GymPreset.garageBarbell.defaultEquipment)
        XCTAssertEqual(added.maxDumbbellKg, GymPreset.garageBarbell.defaultMaxDumbbellKg)
        XCTAssertEqual(set.availableEquipment, GymPreset.garageBarbell.defaultEquipment)
    }

    // MARK: - Codable compatibility

    func testLegacyGymProfileJSONDecodesWithDefaultWeights() throws {
        let id = UUID()
        let json = """
        {"id":"\(id.uuidString)","name":"Legacy Gym","equipment":["dumbbell","bodyweight"]}
        """

        let profile = try JSONDecoder().decode(GymProfile.self, from: Data(json.utf8))

        XCTAssertEqual(profile.id, id)
        XCTAssertEqual(profile.name, "Legacy Gym")
        XCTAssertEqual(profile.equipment, [.dumbbell, .bodyweight])
        XCTAssertEqual(profile.barWeightKg, GymProfile.defaultBarWeightKg)
        XCTAssertEqual(profile.maxDumbbellKg, GymProfile.defaultMaxDumbbellKg)
        XCTAssertEqual(profile.weightIncrementKg, GymProfile.defaultWeightIncrementKg)
    }

    func testLegacyGymProfileSetJSONDecodesWithDefaultWeights() throws {
        let profileID = UUID()
        let json = """
        {
          "profiles": [{"id": "\(profileID.uuidString)", "name": "Old Gym", "equipment": ["barbell"]}],
          "activeID": "\(profileID.uuidString)"
        }
        """

        let decoded = try JSONDecoder().decode(GymProfileSet.self, from: Data(json.utf8))

        XCTAssertEqual(decoded.profiles.count, 1)
        XCTAssertEqual(decoded.activeID, profileID)
        XCTAssertEqual(decoded.active.name, "Old Gym")
        XCTAssertEqual(decoded.availableEquipment, [.barbell])
        XCTAssertEqual(decoded.active.barWeightKg, GymProfile.defaultBarWeightKg)
        XCTAssertEqual(decoded.active.maxDumbbellKg, GymProfile.defaultMaxDumbbellKg)
        XCTAssertEqual(decoded.active.weightIncrementKg, GymProfile.defaultWeightIncrementKg)
    }

    func testGymProfileWeightSettingsRoundTrip() throws {
        let profile = GymProfile(
            name: "Garage",
            equipment: [.barbell, .dumbbell],
            barWeightKg: 15.0,
            maxDumbbellKg: 32.5,
            weightIncrementKg: 1.25
        )

        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(GymProfile.self, from: data)

        XCTAssertEqual(decoded, profile)
        XCTAssertEqual(decoded.barWeightKg, 15.0)
        XCTAssertEqual(decoded.maxDumbbellKg, 32.5)
        XCTAssertEqual(decoded.weightIncrementKg, 1.25)
    }

    func testGymProfileSetWeightSettingsRoundTrip() throws {
        var set = GymProfileSet()
        let added = set.add(.hotelTravel)
        set.setWeightSettings(
            barWeightKg: 15.0,
            maxDumbbellKg: 35.0,
            weightIncrementKg: 1.25,
            for: added.id
        )

        let data = try JSONEncoder().encode(set)
        let decoded = try JSONDecoder().decode(GymProfileSet.self, from: data)

        XCTAssertEqual(decoded, set)
        XCTAssertEqual(decoded.active.barWeightKg, 15.0)
        XCTAssertEqual(decoded.active.maxDumbbellKg, 35.0)
        XCTAssertEqual(decoded.active.weightIncrementKg, 1.25)
    }

    func testPartialWeightPayloadFallsBackOnlyForMissingFields() throws {
        let id = UUID()
        let json = """
        {"id":"\(id.uuidString)","name":"Partial","equipment":["barbell"],"maxDumbbellKg":50}
        """

        let profile = try JSONDecoder().decode(GymProfile.self, from: Data(json.utf8))

        XCTAssertEqual(profile.barWeightKg, GymProfile.defaultBarWeightKg)
        XCTAssertEqual(profile.maxDumbbellKg, 50.0)
        XCTAssertEqual(profile.weightIncrementKg, GymProfile.defaultWeightIncrementKg)
    }
}
