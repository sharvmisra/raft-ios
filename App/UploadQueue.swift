import Foundation

final class UploadQueue: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  static let shared = UploadQueue()
  static let identifier = "app.raft.pair.workout-transfers"
  private let lock = NSLock()
  private var responses: [Int: Data] = [:]
  var completed: (@MainActor (String, Int, Data, Error?) -> Void)?
  var backgroundFinished: (() -> Void)?
  private lazy var session: URLSession = {
    let config = URLSessionConfiguration.background(withIdentifier: Self.identifier)
    config.sessionSendsLaunchEvents = true
    config.waitsForConnectivity = true
    config.timeoutIntervalForResource = 7 * 24 * 3600
    return URLSession(configuration: config, delegate: self, delegateQueue: nil)
  }()
  static var directory: URL {
    let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Workouts", isDirectory: true)
    try? FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true,
      attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
    return folder
  }
  func wake() { _ = session }
  func active() async -> Set<String> { Set(await session.allTasks.compactMap(\.taskDescription)) }
  func cancel(key: String) {
    session.getAllTasks { tasks in
      tasks.filter { $0.taskDescription == key }.forEach { $0.cancel() }
    }
  }
  func cancel() { session.getAllTasks { tasks in for task in tasks { task.cancel() } } }
  func submit(_ req: URLRequest, file: URL, key: String) {
    let task = session.uploadTask(with: req, fromFile: file)
    task.taskDescription = key
    task.resume()
  }
  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    lock.lock()
    defer { lock.unlock() }
    responses[dataTask.taskIdentifier, default: Data()].append(data)
  }
  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    lock.lock()
    let data = responses.removeValue(forKey: task.taskIdentifier) ?? Data()
    lock.unlock()
    guard let key = task.taskDescription else { return }
    let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
    Task { @MainActor in self.completed?(key, status, data, error) }
  }
  func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    DispatchQueue.main.async {
      self.backgroundFinished?()
      self.backgroundFinished = nil
    }
  }
}
