public enum RimeKey: Sendable {
    case bopomofo(Character), ascii(Character)
    case space, backspace, `return`, escape, left, up, right, down

    // Standard Dachen layout from zhuyin.yaml, including neutral tone.
    private static let layout = Dictionary(uniqueKeysWithValues: zip(
        "ㄅㄆㄇㄈㄉㄊㄋㄌㄍㄎㄏㄐㄑㄒㄓㄔㄕㄖㄗㄘㄙㄧㄨㄩㄚㄛㄜㄝㄞㄟㄠㄡㄢㄣㄤㄥㄦˉˊˇˋ˙",
        "1qaz2wsxedcrfv5tgbyhnujm8ik,9ol.0p;/- 6347".utf8
    ))

    func code() throws -> Int32 {
        switch self {
        case .bopomofo(let symbol):
            guard let value = Self.layout[symbol] else { throw RimeError.invalidKey }
            return Int32(value)
        case .ascii(let character):
            guard let value = character.asciiValue, (32...126).contains(value) else {
                throw RimeError.invalidKey
            }
            return Int32(value)
        case .space: return 32
        case .backspace: return 0xff08
        case .return: return 0xff0d
        case .escape: return 0xff1b
        case .left: return 0xff51
        case .up: return 0xff52
        case .right: return 0xff53
        case .down: return 0xff54
        }
    }
}
