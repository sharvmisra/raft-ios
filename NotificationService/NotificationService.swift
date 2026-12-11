import UserNotifications

final class NotificationService: UNNotificationServiceExtension {
  private var finish: ((UNNotificationContent) -> Void)?
  private var content: UNMutableNotificationContent?
  private var task: URLSessionDownloadTask?
  override func didReceive(
    _ request: UNNotificationRequest,
    withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
  ) {
    finish = contentHandler
    content = request.content.mutableCopy() as? UNMutableNotificationContent
    guard let data = content, let raw = data.userInfo["photo"] as? String,
      let url = URL(string: raw), url.scheme == "https"
    else {
      complete(request.content)
      return
    }
    task = URLSession.shared.downloadTask(with: url) { [weak self] file, response, _ in
      if let file, (response as? HTTPURLResponse)?.statusCode == 200 {
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent(
          UUID().uuidString + ".jpg")
        if (try? FileManager.default.moveItem(at: file, to: dest)) != nil,
          let attachment = try? UNNotificationAttachment(identifier: "workout", url: dest)
        {
          data.attachments = [attachment]
        }
      }
      self?.complete(data)
    }
    task?.resume()
  }
  private func complete(_ result: UNNotificationContent) {
    DispatchQueue.main.async {
      let handler = self.finish
      self.finish = nil
      handler?(result)
    }
  }
  override func serviceExtensionTimeWillExpire() {
    task?.cancel()
    if let content { complete(content) }
  }
}
