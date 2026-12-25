//
//  AnyCodingKey.swift
//  Create_Schedule_Kit
//

import Foundation

struct AnyCodingKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

extension KeyedDecodingContainer where Key == AnyCodingKey {

    func decodeAnyCase<T: Decodable>(_ type: T.Type, forKey name: String) throws -> T? {
        guard let key = allKeys.first(where: { $0.stringValue.caseInsensitiveCompare(name) == .orderedSame })
        else { return nil }
        return try decodeIfPresent(type, forKey: key)
    }
}
