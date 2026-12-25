import Foundation

extension PageBrief {
    func markdown(model: PageModel) -> String {
        var lines = ["# \(Self.literal(header))"]
        let blocked = Set(blockers.compactMap(\.id))
        let covered = Self.coveredText(blockers)
        let items = blockers + actions + fields + navigation
        let byID = Dictionary(items.compactMap { item in item.id.map { ($0, item) } }, uniquingKeysWith: { first, _ in first })

        func control(_ element: ModelElement) -> String {
            let item = byID[element.id] ?? Item(element)
            let states = element.states.map(\.rawValue)
            var details = [element.role.rawValue, Self.literal(element.name)]
            if let value = element.value {
                details.append("= \(Self.literal(value))")
            } else if element.role.showsValue {
                details.append("(empty)")
            }
            details += states
            if model.focus == element.id { details.append("(focused)") }
            if let note = item.note {
                details.append("— \(Self.literal(note))")
            }
            if let destination = item.destination { details.append("→ \(Self.literal(destination))") }
            if element.role.isActionable && !element.states.contains(.disabled) && !element.states.contains(.readonly) {
                let command = element.role.isFillable ? "set \(element.id) \"…\"" : "tap \(element.id)"
                details.append("· `trouser \(command)`")
            }
            return "- " + details.joined(separator: " ")
        }

        if !blockers.isEmpty {
            lines.append("\n## Needs attention")
            for item in blockers {
                if let id = item.id, let element = model.element(id) {
                    lines.append(control(element))
                } else {
                    lines.append("- \(Self.literal(item.line))")
                }
            }
        }
        lines.append("\n## On screen")
        for element in model.elements where element.visible && !blocked.contains(element.id) {
            switch element.role {
            case .heading: lines.append("\n### \(Self.literal(element.name))")
            case .text:
                if !covered.contains(element.label.matchKey) { lines.append("> \(Self.literal(element.label))") }
            default: lines.append(control(element))
            }
        }
        let other = model.elements.filter { !$0.visible && !blocked.contains($0.id) && byID[$0.id] != nil }
        if !other.isEmpty {
            lines.append("\n## Other controls (visibility unconfirmed)")
            lines += other.map(control)
        }
        if omitted > 0 {
            lines.append("\nFind controls by label or role: `trouser query \"button\"`")
        }
        return lines.joined(separator: "\n")
    }

    private static func literal(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.replacingOccurrences(of: #"([\\`*_\[\]<>#|~])"#, with: #"\\$1"#, options: .regularExpression)
    }
}
