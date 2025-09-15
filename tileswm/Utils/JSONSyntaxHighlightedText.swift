import SwiftUI

struct JSONSyntaxHighlightedText: View {
    let jsonString: String

    private enum TokenType {
        case bracket, brace, key, value, colon, comma
    }

    private struct Token {
        let text: String
        let type: TokenType
    }

    private func tokenize(_ text: String) -> [Token] {
        var tokens: [Token] = []
        var current = ""
        var inString = false
        var afterColon = false

        for char in text {
            switch char {
            case "\"":
                if !current.isEmpty {
                    tokens.append(Token(text: current, type: afterColon ? .value : .key))
                    current = ""
                }
                inString.toggle()
            case "{", "}":
                if !current.isEmpty {
                    tokens.append(Token(text: current, type: afterColon ? .value : .key))
                    current = ""
                }
                tokens.append(Token(text: String(char), type: .brace))
                afterColon = false
            case "[", "]":
                if !current.isEmpty {
                    tokens.append(Token(text: current, type: afterColon ? .value : .key))
                    current = ""
                }
                tokens.append(Token(text: String(char), type: .bracket))
                afterColon = false
            case ":":
                if !current.isEmpty {
                    tokens.append(Token(text: current, type: .key))
                    current = ""
                }
                tokens.append(Token(text: ":", type: .colon))
                afterColon = true
            case ",":
                if !current.isEmpty {
                    tokens.append(Token(text: current, type: afterColon ? .value : .key))
                    current = ""
                }
                tokens.append(Token(text: ",", type: .comma))
                afterColon = false
            default:
                if !inString && char.isWhitespace {
                    if !current.isEmpty {
                        tokens.append(Token(text: current, type: afterColon ? .value : .key))
                        current = ""
                    }
                    tokens.append(Token(text: String(char), type: .value))
                } else {
                    current.append(char)
                }
            }
        }

        if !current.isEmpty {
            tokens.append(Token(text: current, type: afterColon ? .value : .key))
        }

        return tokens
    }

    private func color(for type: TokenType) -> Color {
        switch type {
        case .bracket: return .gray
        case .brace: return .white
        case .key: return Color(red: 0.4, green: 0.8, blue: 1.0)  // light blue
        case .value: return Color(red: 1.0, green: 0.6, blue: 0.0)  // dark orange
        case .colon, .comma: return .gray
        }
    }

    var body: some View {
        let tokens = tokenize(jsonString)
        Text("").foregroundColor(.clear) + tokens.reduce(Text("")) { result, token in
            result + Text(token.text).foregroundColor(color(for: token.type))
        }
    }
}
