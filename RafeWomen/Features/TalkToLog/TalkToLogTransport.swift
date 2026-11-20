//
//  TalkToLogTransport.swift
//  RafeWomen
//
//  The socket the live session rides on. URLSessionWebSocketTask needs no
//  package, and the protocol keeps the session testable with a fake wire.
//

import Foundation

protocol TalkToLogTransport: AnyObject {
    func send(_ data: Data) async throws
    func receive() async throws -> Data
    func close()
}

final class TalkToLogWebSocketTransport: TalkToLogTransport {

    private let task: URLSessionWebSocketTask

    init(request: URLRequest, session: URLSession = .shared) {
        task = session.webSocketTask(with: request)
        task.resume()
    }

    func send(_ data: Data) async throws {
        try await task.send(.data(data))
    }

    func receive() async throws -> Data {
        switch try await task.receive() {
        case .data(let data):
            return data
        case .string(let text):
            return Data(text.utf8)
        @unknown default:
            return Data()
        }
    }

    func close() {
        task.cancel(with: .normalClosure, reason: nil)
    }
}
