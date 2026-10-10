//
//  ImageStorageService.swift
//  RafeWomen
//
//  Local, temporary photo storage for camera-captured meals. Files live
//  in a dedicated folder inside Caches so the system can purge them and
//  nothing is ever uploaded in this version.
//

import Foundation

struct ImageStorageService {

    private let directory: URL

    init(directory: URL? = nil) {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        self.directory = directory ?? caches.appendingPathComponent("MealPhotos", isDirectory: true)
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    /// Stores image data locally and returns the file identifier.
    @discardableResult
    func store(imageData: Data) throws -> String {
        let identifier = UUID().uuidString + ".jpg"
        try imageData.write(to: url(for: identifier), options: .atomic)
        return identifier
    }

    func url(for identifier: String) -> URL {
        directory.appendingPathComponent(identifier)
    }

    func delete(_ identifier: String) {
        try? FileManager.default.removeItem(at: url(for: identifier))
    }

    /// Clears every stored meal photo.
    func deleteAll() {
        try? FileManager.default.removeItem(at: directory)
    }
}
