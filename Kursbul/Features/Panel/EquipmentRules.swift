import KursbulKit

/// The numbers of the Malzeme forms (web docs/tabs/panel-equipment.md). Nothing is answered beforehand.
enum EquipmentRules {
    static let mostPieces = 1_000_000
    /// The reasons somebody can choose; the others are written by the API.
    static let reasons: [AdjustmentReason] = [.lost, .damaged, .countCorrection]

    /// "Kaç adet eksilsin?" lowers the total; Sayım düzeltmesi asks for the correct total. Nil when it changes nothing or cannot be:
    /// the pieces the students hold cannot be counted away.
    static func delta(_ reason: AdjustmentReason?, typed: Int?, total: Int, out: Int) -> Int? {
        guard let reason, let typed, typed >= 0 else { return nil }
        let delta = reason == .countCorrection ? typed - total : -typed
        let after = total + delta
        return delta != 0 && after >= out && after <= mostPieces ? delta : nil
    }

    static func isBelowOut(_ reason: AdjustmentReason?, typed: Int?, total: Int, out: Int) -> Bool {
        guard let reason, let typed else { return false }
        return (reason == .countCorrection ? typed : total - typed) < out
    }
}
