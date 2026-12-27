import KursbulKit
import Testing
@testable import Kursbul

@Suite struct EquipmentRulesTests {
    @Test func aLossLowersTheTotal() {
        #expect(EquipmentRules.delta(.lost, typed: 3, total: 30, out: 11) == -3)
        #expect(EquipmentRules.delta(.damaged, typed: 19, total: 30, out: 11) == -19)
        #expect(EquipmentRules.delta(.lost, typed: 20, total: 30, out: 11) == nil && EquipmentRules.isBelowOut(.lost, typed: 20, total: 30, out: 11))
    }

    @Test func aCountIsTheNewTotal() {
        #expect(EquipmentRules.delta(.countCorrection, typed: 34, total: 30, out: 11) == 4)
        #expect(EquipmentRules.delta(.countCorrection, typed: 11, total: 30, out: 11) == -19)
        #expect(EquipmentRules.delta(.countCorrection, typed: 10, total: 30, out: 11) == nil)
        #expect(EquipmentRules.delta(.countCorrection, typed: 30, total: 30, out: 11) == nil)
    }

    @Test func nothingIsSentWithoutAnAnswer() {
        #expect(EquipmentRules.delta(nil, typed: 3, total: 30, out: 11) == nil && EquipmentRules.delta(.lost, typed: nil, total: 30, out: 11) == nil)
        #expect(EquipmentRules.delta(.lost, typed: 0, total: 30, out: 11) == nil)
    }
}
