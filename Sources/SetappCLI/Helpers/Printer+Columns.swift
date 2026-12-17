import Foundation

// MARK: - Columns

extension Printer {
    /// Lays names out in columns: filled top to bottom, then left to right, two spaces
    /// apart, without trailing spaces.
    enum Columns {
        /// Spaces between columns.
        static let gap: Int = 2

        /// The characters a string shows, without its colour codes.
        static func visibleLength(_ text: String) -> Int {
            text.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression).count
        }

        /// The lines to print for `items` on a terminal `width` columns wide. With no width, or
        /// room for fewer than two columns, one item per line.
        static func lines(_ items: [String], width: Int) -> [String] {
            let lengths: [Int] = items.map(visibleLength)
            let longest: Int = lengths.max() ?? 0
            var columns: Int = width > 0 ? (width + gap) / (longest + gap) : 0
            guard !items.isEmpty, columns >= 2 else {
                return items
            }

            let rows: Int = (items.count + columns - 1) / columns
            columns = (items.count + rows - 1) / rows // avoid empty trailing columns
            let columnWidth: Int = (width + gap) / columns - gap
            let spacing: String = .init(repeating: " ", count: gap)

            return (0 ..< rows).map { row in
                let indices: [Int] = Array(stride(from: row, to: items.count, by: rows))
                let cells: [String] = indices.enumerated().map { position, index in
                    let item: String = items[index]
                    guard position < indices.count - 1 else {
                        return item
                    }
                    return item + String(repeating: " ", count: max(columnWidth - lengths[index], 0))
                }
                return cells.joined(separator: spacing)
            }
        }
    }
}
