import Foundation

/// Which X labels are shown and where (MW-37 reject-fix RF-9.1, RF-10). Labels are thinned evenly: a label is shown
/// when its step `ordinal` is a multiple of k, the smallest k at which the shown labels, each centred on its tick,
/// stand at least `minimumGap` apart. Ordinals come from the calendar, not from the window, so a pan keeps the same
/// labels. k is chosen before the edge labels are kept inside the row; an edge label that touches its neighbour
/// once kept inside is hidden, so an edge never thins the whole row. If no k fits, only the first label is shown.
public enum XAxisLabelPlacement {
    /// The leading x of each label in the row, `nil` for a hidden one. `centers`, `widths` and `ordinals` go in the
    /// order of the ticks, left to right; extra elements of the longer arrays are ignored.
    public static func leadingEdges(
        centers: [Double], widths: [Double], ordinals: [Int], rowWidth: Double, minimumGap: Double
    ) -> [Double?] {
        let count = min(centers.count, widths.count, ordinals.count)
        guard count > 0 else { return [] }
        let centred = (0..<count).map { centers[$0] - widths[$0] / 2 }
        let inside = (0..<count).map { min(max(centred[$0], 0), rowWidth - widths[$0]) }
        func fits(_ indices: [Int], at edges: [Double]) -> Bool {
            zip(indices, indices.dropFirst()).allSatisfy { left, right in
                edges[right] >= edges[left] + widths[left] + minimumGap
            }
        }
        var shown = [0]
        for step in 1...count {
            let candidate = (0..<count).filter { ordinals[$0].isMultiple(of: step) }
            if !candidate.isEmpty, fits(candidate, at: centred) {
                shown = candidate
                break
            }
        }
        if shown.count > 1, !fits(Array(shown.prefix(2)), at: inside) { shown.removeFirst() }
        if shown.count > 1, !fits(Array(shown.suffix(2)), at: inside) { shown.removeLast() }
        return (0..<count).map { shown.contains($0) ? inside[$0] : nil }
    }
}
