import Foundation

@main
struct ClipboardItemTests {
    static func main() throws {
        let id = UUID(uuidString: "D8EC2282-9C58-4D23-95D7-716DF3373643")!
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let item = ClipboardItem(id: id, text: "Clipboard round trip", createdAt: date)

        let data = try JSONEncoder().encode(item)
        let decoded = try JSONDecoder().decode(ClipboardItem.self, from: data)

        guard decoded == item else {
            fputs("ClipboardItem Codable round-trip failed.\n", stderr)
            exit(1)
        }

        print("ClipboardItem tests passed.")
    }
}

