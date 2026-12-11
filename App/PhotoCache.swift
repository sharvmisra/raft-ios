import Foundation
import UIKit

enum PhotoCache {
  static func root(_ user: String) -> URL {
    FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(
      "RaftPhotos", isDirectory: true
    ).appendingPathComponent(user, isDirectory: true)
  }
  static func get(_ id: String, user: String) -> UIImage? {
    UIImage(contentsOfFile: root(user).appendingPathComponent(id).path)
  }
  static func put(_ image: UIImage, id: String, user: String) {
    let dir = root(user)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let thumb = image.preparingThumbnail(of: CGSize(width: 900, height: 900)) ?? image
    try? thumb.jpegData(compressionQuality: 0.8)?.write(
      to: dir.appendingPathComponent(id), options: [.atomic, .completeFileProtection])
  }
  static func prune(user: String, visible: Set<String>) {
    let dir = root(user)
    let files =
      (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
    for file in files where !visible.contains(file.lastPathComponent) {
      try? FileManager.default.removeItem(at: file)
    }
  }
}
