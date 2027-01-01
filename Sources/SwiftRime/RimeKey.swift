/// A logical key translated to a librime key code.
public
enum RimeKey: Sendable
{
    /// A Zhuyin symbol or tone mark on the standard Dachen layout.
    case bopomofo(Character)

    /// A printable ASCII character, including tone keys and separators.
    case ascii(Character)
    case space
    case backspace
    case `return`
    case escape
    case left
    case up
    case right
    case down

    // MARK: - Properties -

    // Standard Dachen layout from zhuyin.yaml, including neutral tone.
    private static
    let symbols = "ㄅㄆㄇㄈㄉㄊㄋㄌㄍㄎㄏㄐㄑㄒㄓㄔㄕㄖㄗㄘㄙㄧㄨㄩㄚㄛㄜㄝㄞㄟㄠㄡㄢㄣㄤㄥㄦˉˊˇˋ˙"

    private static
    let keys = "1qaz2wsxedcrfv5tgbyhnujm8ik,9ol.0p;/- 6347"

    private static
    let layout: Dictionary<Character, UInt8> = makeLayout()

    // MARK: - Methods -

    internal
    func code() throws -> Int32
    {
        let code: Int32
        switch self {

        case let .bopomofo(symbol):
            guard let value = Self.layout[symbol] else {

                throw RimeError.invalidKey
            }
            code = Int32(value)
        case let .ascii(character):
            guard let value = character.asciiValue, (32...126).contains(value) else {

                throw RimeError.invalidKey
            }
            code = Int32(value)
        case .space:
            code = 32
        case .backspace:
            code = 0xff08
        case .return:
            code = 0xff0d
        case .escape:
            code = 0xff1b
        case .left:
            code = 0xff51
        case .up:
            code = 0xff52
        case .right:
            code = 0xff53
        case .down:
            code = 0xff54
        }

        return code
    }
}

// MARK: - Private Methods -

private
extension RimeKey
{
    static
    func makeLayout() -> Dictionary<Character, UInt8>
    {
        let pairs: Zip2Sequence<String, String.UTF8View> = zip(Self.symbols, Self.keys.utf8)
        let layout = Dictionary(uniqueKeysWithValues: pairs)

        return layout
    }
}
