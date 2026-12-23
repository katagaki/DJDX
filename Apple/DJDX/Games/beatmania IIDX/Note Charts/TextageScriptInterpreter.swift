import Foundation

enum TextageScriptError: Error {
    case missingScript
    case syntax(String)
    case unsupported(String)
    case tooLong
    case noNotes
}

indirect enum TextageScriptValue: Sendable {
    case null
    case number(Double)
    case string(String)
    case array([TextageScriptValue])

    var number: Double? {
        switch self {
        case .number(let value): value
        case .string(let value): Double(value.trimmingCharacters(in: .whitespaces))
        default: nil
        }
    }

    var string: String? {
        switch self {
        case .string(let value): value
        case .number(let value): value == value.rounded() ? String(Int(value)) : String(value)
        default: nil
        }
    }

    var array: [TextageScriptValue] {
        if case .array(let values) = self { return values }
        return []
    }

    var isTruthy: Bool {
        switch self {
        case .null: false
        case .number(let value): value != 0.0
        case .string(let value): !value.isEmpty
        case .array: true
        }
    }

    subscript(index: Int) -> TextageScriptValue {
        guard case .array(let values) = self, values.indices.contains(index) else { return .null }
        return values[index]
    }

    mutating func set(_ value: TextageScriptValue, at path: ArraySlice<Int>) throws {
        guard let index = path.first else {
            self = value
            return
        }
        guard (0...4096).contains(index) else { throw TextageScriptError.unsupported("index \(index)") }
        var values: [TextageScriptValue]
        if case .array(let existing) = self { values = existing } else { values = [] }
        self = .null
        while values.count <= index { values.append(.null) }
        try values[index].set(value, at: path.dropFirst())
        self = .array(values)
    }
}

struct TextageScriptInterpreter {

    private enum Token: Equatable {
        case number(Double)
        case string(String)
        case name(String)
        case symbol(String)
        case end
    }

    private struct Reference {
        let name: String
        let path: [Int]
    }

    private struct RenderingStarted: Error {}

    private static let renderingFunctions: Set<String> = ["hd", "w", "b", "ft"]
    private static let precedence: [[String]] = [
        ["||"], ["&&"], ["|"], ["&"], ["==", "!="], ["<", ">", "<=", ">="], ["+", "-"], ["*", "/", "%"]
    ]
    private static let maximumSteps = 2_000_000

    private(set) var variables: [String: TextageScriptValue]
    private let tokens: [Token]
    private var position = 0
    private var steps = 0

    init(source: String, variables: [String: TextageScriptValue]) throws {
        tokens = try Self.tokenize(source)
        self.variables = variables
    }

    mutating func run() throws {
        do {
            while tokens[position] != .end {
                try statement(isActive: true)
            }
        } catch is RenderingStarted {
            return
        }
    }

    // MARK: Tokens

    private static func tokenize(_ source: String) throws -> [Token] {
        let characters = Array(source.unicodeScalars)
        var tokens: [Token] = []
        var index = 0

        func peek(_ offset: Int = 0) -> Unicode.Scalar? {
            index + offset < characters.count ? characters[index + offset] : nil
        }
        func isDigit(_ scalar: Unicode.Scalar?) -> Bool {
            guard let scalar else { return false }
            return ("0"..."9").contains(scalar)
        }
        func isNameStart(_ scalar: Unicode.Scalar) -> Bool {
            ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar) || scalar == "_" || scalar == "$"
        }

        while let current = peek() {
            if current.properties.isWhitespace {
                index += 1
            } else if current == "/", peek(1) == "/" {
                while let next = peek(), next != "\n" { index += 1 }
            } else if current == "/", peek(1) == "*" {
                index += 2
                while peek() != nil, !(peek() == "*" && peek(1) == "/") { index += 1 }
                index += 2
            } else if isDigit(current) {
                var text = String.UnicodeScalarView()
                while let next = peek(), isDigit(next) || (next == "." && isDigit(peek(1))) {
                    text.append(next)
                    index += 1
                }
                guard let value = Double(String(text)) else { throw TextageScriptError.syntax(String(text)) }
                tokens.append(.number(value))
            } else if current == "\"" || current == "'" {
                index += 1
                var text = String.UnicodeScalarView()
                while let next = peek(), next != current {
                    if next == "\\" { index += 1 }
                    if let character = peek() { text.append(character) }
                    index += 1
                }
                guard peek() != nil else { throw TextageScriptError.syntax("unterminated string") }
                index += 1
                tokens.append(.string(String(text)))
            } else if isNameStart(current) {
                var text = String.UnicodeScalarView()
                while let next = peek(), isNameStart(next) || isDigit(next) {
                    text.append(next)
                    index += 1
                }
                tokens.append(.name(String(text)))
            } else {
                let pair = peek(1).map { String(Character(current)) + String(Character($0)) } ?? ""
                if ["++", "--", "+=", "-=", "==", "!=", "<=", ">=", "&&", "||"].contains(pair) {
                    tokens.append(.symbol(pair))
                    index += 2
                } else if "-+*/%<>=!?:;,(){}[]&|".unicodeScalars.contains(current) {
                    tokens.append(.symbol(String(Character(current))))
                    index += 1
                } else {
                    throw TextageScriptError.syntax(String(Character(current)))
                }
            }
        }
        tokens.append(.end)
        return tokens
    }

    private func isNext(_ symbol: String) -> Bool {
        tokens[position] == .symbol(symbol)
    }

    private mutating func take(_ symbol: String) -> Bool {
        guard isNext(symbol) else { return false }
        position += 1
        return true
    }

    private mutating func expect(_ symbol: String) throws {
        guard take(symbol) else { throw TextageScriptError.syntax("expected \(symbol)") }
    }

    private mutating func countStep() throws {
        steps += 1
        if steps > Self.maximumSteps { throw TextageScriptError.tooLong }
    }

    // MARK: Statements

    private mutating func statement(isActive: Bool) throws {
        try countStep()
        if take(";") { return }
        if take("{") {
            while !isNext("}") {
                guard tokens[position] != .end else { throw TextageScriptError.syntax("unclosed block") }
                try statement(isActive: isActive)
            }
            position += 1
            return
        }
        switch tokens[position] {
        case .name("if"): try conditional(isActive: isActive)
        case .name("for"): try loop(isActive: isActive)
        default:
            _ = try expression(isActive: isActive)
            while take(",") { _ = try expression(isActive: isActive) }
            _ = take(";")
        }
    }

    private mutating func conditional(isActive: Bool) throws {
        position += 1
        try expect("(")
        let condition = try expression(isActive: isActive).isTruthy
        try expect(")")
        try statement(isActive: isActive && condition)
        if tokens[position] == .name("else") {
            position += 1
            try statement(isActive: isActive && !condition)
        }
    }

    private mutating func loop(isActive: Bool) throws {
        position += 1
        try expect("(")
        _ = try expression(isActive: isActive)
        try expect(";")
        let conditionStart = position
        _ = try expression(isActive: false)
        try expect(";")
        let incrementStart = position
        _ = try expression(isActive: false)
        try expect(")")
        let bodyStart = position
        try statement(isActive: false)
        let end = position
        while isActive {
            position = conditionStart
            guard try expression(isActive: true).isTruthy else { break }
            position = bodyStart
            try statement(isActive: true)
            position = incrementStart
            _ = try expression(isActive: true)
        }
        position = end
    }

    // MARK: Expressions

    private mutating func expression(isActive: Bool) throws -> TextageScriptValue {
        try countStep()
        let start = position
        if case .name = tokens[position] {
            let target = try reference(isActive: isActive)
            for symbol in ["=", "+=", "-="] where take(symbol) {
                var value = try expression(isActive: isActive)
                if isActive {
                    if symbol != "=" {
                        value = Self.apply(symbol == "+=" ? "+" : "-", self.value(of: target), value)
                    }
                    try assign(value, to: target)
                }
                return value
            }
            position = start
        }
        return try binary(isActive: isActive, level: 0)
    }

    private mutating func binary(isActive: Bool, level: Int) throws -> TextageScriptValue {
        guard level < Self.precedence.count else { return try unary(isActive: isActive) }
        var result = try binary(isActive: isActive, level: level + 1)
        while case .symbol(let symbol) = tokens[position], Self.precedence[level].contains(symbol) {
            position += 1
            let right = try binary(isActive: isActive, level: level + 1)
            if isActive { result = Self.apply(symbol, result, right) }
        }
        return result
    }

    private static func apply(_ symbol: String, _ left: TextageScriptValue,
                              _ right: TextageScriptValue) -> TextageScriptValue {
        if symbol == "||" { return left.isTruthy ? left : right }
        if symbol == "&&" { return left.isTruthy ? right : left }
        if symbol == "+" {
            if case .string(let text) = left { return .string(text + (right.string ?? "")) }
            if case .string(let text) = right { return .string((left.string ?? "") + text) }
        }
        let lhs = left.number ?? 0.0
        let rhs = right.number ?? 0.0
        func flag(_ value: Bool) -> TextageScriptValue { .number(value ? 1.0 : 0.0) }
        switch symbol {
        case "+": return .number(lhs + rhs)
        case "-": return .number(lhs - rhs)
        case "*": return .number(lhs * rhs)
        case "/": return rhs == 0.0 ? .null : .number(lhs / rhs)
        case "%": return rhs == 0.0 ? .null : .number(lhs.truncatingRemainder(dividingBy: rhs))
        case "&": return .number(Double((Int(exactly: lhs) ?? 0) & (Int(exactly: rhs) ?? 0)))
        case "|": return .number(Double((Int(exactly: lhs) ?? 0) | (Int(exactly: rhs) ?? 0)))
        case "==": return flag(lhs == rhs)
        case "!=": return flag(lhs != rhs)
        case "<": return flag(lhs < rhs)
        case ">": return flag(lhs > rhs)
        case "<=": return flag(lhs <= rhs)
        default: return flag(lhs >= rhs)
        }
    }

    private mutating func unary(isActive: Bool) throws -> TextageScriptValue {
        if take("!") { return .number(try unary(isActive: isActive).isTruthy ? 0.0 : 1.0) }
        if take("-") { return .number(-(try unary(isActive: isActive).number ?? 0.0)) }
        for (symbol, delta) in [("++", 1.0), ("--", -1.0)] where take(symbol) {
            let target = try reference(isActive: isActive)
            guard isActive else { return .null }
            let updated = TextageScriptValue.number((value(of: target).number ?? 0.0) + delta)
            try assign(updated, to: target)
            return updated
        }
        switch tokens[position] {
        case .number(let value):
            position += 1
            return .number(value)
        case .string(let value):
            position += 1
            return .string(value)
        case .symbol("("):
            position += 1
            let value = try expression(isActive: isActive)
            try expect(")")
            return value
        case .symbol("["):
            return try arrayLiteral(isActive: isActive)
        case .name:
            return try named(isActive: isActive)
        default:
            throw TextageScriptError.syntax("unexpected token")
        }
    }

    private mutating func arrayLiteral(isActive: Bool) throws -> TextageScriptValue {
        try expect("[")
        var values: [TextageScriptValue] = []
        while !take("]") {
            if take(",") {
                values.append(.null)
                continue
            }
            values.append(try expression(isActive: isActive))
            if !isNext("]") { try expect(",") }
        }
        return .array(values)
    }

    private mutating func named(isActive: Bool) throws -> TextageScriptValue {
        let target = try reference(isActive: isActive)
        if isNext("(") {
            if isActive {
                if Self.renderingFunctions.contains(target.name) { throw RenderingStarted() }
                throw TextageScriptError.unsupported(target.name)
            }
            try skipArguments()
            return .null
        }
        for (symbol, delta) in [("++", 1.0), ("--", -1.0)] where take(symbol) {
            guard isActive else { return .null }
            let current = value(of: target)
            try assign(.number((current.number ?? 0.0) + delta), to: target)
            return current
        }
        return isActive ? value(of: target) : .null
    }

    private mutating func skipArguments() throws {
        var depth = 0
        repeat {
            switch tokens[position] {
            case .symbol("("): depth += 1
            case .symbol(")"): depth -= 1
            case .end: throw TextageScriptError.syntax("unclosed call")
            default: break
            }
            position += 1
        } while depth > 0
    }

    private mutating func reference(isActive: Bool) throws -> Reference {
        guard case .name(let name) = tokens[position] else { throw TextageScriptError.syntax("expected name") }
        position += 1
        var path: [Int] = []
        while take("[") {
            let index = try expression(isActive: isActive).number ?? 0.0
            try expect("]")
            path.append(Int(exactly: index) ?? -1)
        }
        return Reference(name: name, path: path)
    }

    private func value(of reference: Reference) -> TextageScriptValue {
        reference.path.reduce(variables[reference.name] ?? .null) { $0[$1] }
    }

    private mutating func assign(_ value: TextageScriptValue, to reference: Reference) throws {
        try variables[reference.name, default: .null].set(value, at: reference.path[...])
    }
}
