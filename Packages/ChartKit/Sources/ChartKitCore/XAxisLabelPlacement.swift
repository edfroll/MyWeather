import Foundation

/// Which X labels are shown and where (MW-37 reject-fix RF-9.1). Labels are thinned evenly: a label is shown when
/// its step `ordinal` is a multiple of k, the smallest k at which the shown labels, each centred on its tick and
/// kept inside the row, stand at least `minimumGap` apart. Ordinals come from the calendar, not from the window,
/// so a pan keeps the same labels. If no k fits, only the first label is shown.
public enum XAxisLabelPlacement {
    /// The leading x of each label in the row, `nil` for a hidden one. `centers`, `widths` and `ordinals` go in the
    /// order of the ticks, left to right; extra elements of the longer arrays are ignored.
    public static func leadingEdges(
        centers: [Double], widths: [Double], ordinals: [Int], rowWidth: Double, minimumGap: Double
    ) -> [Double?] {
        let count = min(centers.count, widths.count, ordinals.count)
        guard count > 0 else { return [] }
        let leading = (0..<count).map { index in
            min(max(centers[index] - widths[index] / 2, 0), rowWidth - widths[index])
        }
        for stride in 1...count {
            let shown = (0..<count).filter { ordinals[$0].isMultiple(of: stride) }
            guard !shown.isEmpty else { continue }
            let fits = zip(shown, shown.dropFirst()).allSatisfy { left, right in
                leading[right] >= leading[left] + widths[left] + minimumGap
            }
            if fits {
                return (0..<count).map { shown.contains($0) ? leading[$0] : nil }
            }
        }
        return (0..<count).map { $0 == 0 ? leading[0] : nil }
    }
}
