import Flutter
import Foundation
import UIKit
import UniformTypeIdentifiers

/// Folder access for scheduled backups using security-scoped bookmarks picked
/// with the system document picker. Files are written only inside the chosen
/// folder and only with app-owned backup names.
public final class BackupFolderPlugin: NSObject, FlutterPlugin, UIDocumentPickerDelegate {
  private static let channelName = "easedown/backup_folder"
  private static let backupPrefix = "easedown-backup-"

  private var pendingPickResult: FlutterResult?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = BackupFolderPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "pickFolder":
      pickFolder(result: result)
    case "checkFolder":
      guard let bookmark = argument(call, "bookmark") else {
        result(flutterError("writeFailed"))
        return
      }
      runInBackground(result: result) {
        let resolved = try self.resolveFolder(bookmark)
        defer { resolved.url.stopAccessingSecurityScopedResource() }
        let bookmarkData = try resolved.url.bookmarkData(
          options: .minimalBookmark,
          includingResourceValuesForKeys: nil,
          relativeTo: nil
        )
        return [
          "bookmark": bookmarkData.base64EncodedString(),
          "label": resolved.url.lastPathComponent,
        ]
      }
    case "listFiles":
      guard
        let bookmark = argument(call, "bookmark"),
        let prefix = argument(call, "prefix")
      else {
        result(flutterError("writeFailed"))
        return
      }
      runInBackground(result: result) {
        try self.listFiles(bookmark: bookmark, prefix: prefix)
      }
    case "writeArchive":
      guard
        let bookmark = argument(call, "bookmark"),
        let sourcePath = argument(call, "sourcePath"),
        let fileName = argument(call, "fileName")
      else {
        result(flutterError("writeFailed"))
        return
      }
      runInBackground(result: result) {
        try self.writeArchive(
          bookmark: bookmark,
          sourcePath: sourcePath,
          fileName: fileName
        )
        return nil
      }
    case "deleteFile":
      guard
        let bookmark = argument(call, "bookmark"),
        let fileName = argument(call, "fileName")
      else {
        result(flutterError("writeFailed"))
        return
      }
      runInBackground(result: result) {
        try self.deleteFile(bookmark: bookmark, fileName: fileName)
        return nil
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func argument(_ call: FlutterMethodCall, _ key: String) -> String? {
    guard
      let arguments = call.arguments as? [String: Any],
      let value = arguments[key] as? String,
      !value.isEmpty
    else {
      return nil
    }
    return value
  }

  private func pickFolder(result: @escaping FlutterResult) {
    guard pendingPickResult == nil else {
      result(flutterError("writeFailed"))
      return
    }
    guard let presenter = topViewController() else {
      result(flutterError("writeFailed"))
      return
    }
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: [.folder],
      asCopy: false
    )
    picker.delegate = self
    picker.allowsMultipleSelection = false
    pendingPickResult = result
    presenter.present(picker, animated: true)
  }

  public func documentPicker(
    _ controller: UIDocumentPickerViewController,
    didPickDocumentsAt urls: [URL]
  ) {
    guard let result = pendingPickResult else { return }
    pendingPickResult = nil
    guard let url = urls.first else {
      result(nil)
      return
    }
    let accessed = url.startAccessingSecurityScopedResource()
    defer {
      if accessed { url.stopAccessingSecurityScopedResource() }
    }
    do {
      guard accessed, isDirectory(url) else {
        throw BackupPluginError.permissionLost
      }
      let bookmarkData = try url.bookmarkData(
        options: .minimalBookmark,
        includingResourceValuesForKeys: nil,
        relativeTo: nil
      )
      result([
        "bookmark": bookmarkData.base64EncodedString(),
        "label": url.lastPathComponent,
      ])
    } catch {
      result(flutterError(errorCode(error)))
    }
  }

  public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let result = pendingPickResult
    pendingPickResult = nil
    result?(nil)
  }

  private func resolveFolder(_ bookmark: String) throws -> (url: URL, isStale: Bool) {
    guard let data = Data(base64Encoded: bookmark) else {
      throw BackupPluginError.folderMissing
    }
    var stale = false
    let url: URL
    do {
      url = try URL(
        resolvingBookmarkData: data,
        options: [.withoutUI],
        relativeTo: nil,
        bookmarkDataIsStale: &stale
      )
    } catch {
      throw BackupPluginError.folderMissing
    }
    guard url.startAccessingSecurityScopedResource() else {
      throw BackupPluginError.permissionLost
    }
    guard isDirectory(url) else {
      url.stopAccessingSecurityScopedResource()
      throw BackupPluginError.folderMissing
    }
    return (url, stale)
  }

  private func isDirectory(_ url: URL) -> Bool {
    var isDirectory: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
      && isDirectory.boolValue
  }

  private func isValidBackupFileName(_ name: String) -> Bool {
    guard name.hasPrefix(Self.backupPrefix), name.hasSuffix(".zip") else {
      return false
    }
    guard !name.contains("/"), !name.contains("\\"), !name.contains("..") else {
      return false
    }
    let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-")
    return name.unicodeScalars.allSatisfy { allowed.contains($0) }
  }

  private func targetURL(in folderURL: URL, fileName: String) throws -> URL {
    guard isValidBackupFileName(fileName) else {
      throw BackupPluginError.writeFailed
    }
    let target = folderURL.appendingPathComponent(fileName, isDirectory: false).standardizedFileURL
    guard target.deletingLastPathComponent().standardizedFileURL.path == folderURL.standardizedFileURL.path else {
      throw BackupPluginError.writeFailed
    }
    return target
  }

  private func listFiles(bookmark: String, prefix: String) throws -> [String] {
    guard prefix == Self.backupPrefix else {
      throw BackupPluginError.writeFailed
    }
    let resolved = try resolveFolder(bookmark)
    defer { resolved.url.stopAccessingSecurityScopedResource() }
    let coordinator = NSFileCoordinator(filePresenter: nil)
    var coordinationError: NSError?
    var operationError: Error?
    var names: [String] = []
    coordinator.coordinate(
      readingItemAt: resolved.url,
      options: [.withoutChanges],
      error: &coordinationError
    ) { coordinatedURL in
      do {
        let items = try FileManager.default.contentsOfDirectory(
          at: coordinatedURL,
          includingPropertiesForKeys: nil,
          options: [.skipsHiddenFiles]
        )
        names = items
          .map { $0.lastPathComponent }
          .filter { $0.hasPrefix(prefix) && self.isValidBackupFileName($0) }
          .sorted()
      } catch {
        operationError = error
      }
    }
    if let coordinationError = coordinationError { throw coordinationError }
    if let operationError = operationError { throw operationError }
    return names
  }

  private func writeArchive(
    bookmark: String,
    sourcePath: String,
    fileName: String
  ) throws {
    guard isValidBackupFileName(fileName) else {
      throw BackupPluginError.writeFailed
    }
    let resolved = try resolveFolder(bookmark)
    defer { resolved.url.stopAccessingSecurityScopedResource() }
    let sourceURL = URL(fileURLWithPath: sourcePath)
    guard FileManager.default.fileExists(atPath: sourceURL.path) else {
      throw BackupPluginError.writeFailed
    }
    let destinationURL = try targetURL(in: resolved.url, fileName: fileName)
    let partURL = resolved.url.appendingPathComponent("\(fileName).part", isDirectory: false)
    let fileManager = FileManager.default
    let coordinator = NSFileCoordinator(filePresenter: nil)
    var coordinationError: NSError?
    var operationError: Error?
    coordinator.coordinate(
      writingItemAt: destinationURL,
      options: .forReplacing,
      error: &coordinationError
    ) { coordinatedURL in
      do {
        guard
          coordinatedURL.standardizedFileURL.deletingLastPathComponent().standardizedFileURL.path
            == resolved.url.standardizedFileURL.path
        else {
          throw BackupPluginError.writeFailed
        }
        try? fileManager.removeItem(at: partURL)
        try fileManager.copyItem(at: sourceURL, to: partURL)
        if fileManager.fileExists(atPath: coordinatedURL.path) {
          _ = try fileManager.replaceItemAt(coordinatedURL, withItemAt: partURL)
        } else {
          try fileManager.moveItem(at: partURL, to: coordinatedURL)
        }
      } catch {
        operationError = error
        try? fileManager.removeItem(at: partURL)
      }
    }
    if let coordinationError = coordinationError { throw coordinationError }
    if let operationError = operationError { throw operationError }
  }

  private func deleteFile(bookmark: String, fileName: String) throws {
    guard isValidBackupFileName(fileName) else {
      throw BackupPluginError.writeFailed
    }
    let resolved = try resolveFolder(bookmark)
    defer { resolved.url.stopAccessingSecurityScopedResource() }
    let target = try targetURL(in: resolved.url, fileName: fileName)
    let fileManager = FileManager.default
    let coordinator = NSFileCoordinator(filePresenter: nil)
    var coordinationError: NSError?
    var operationError: Error?
    coordinator.coordinate(
      writingItemAt: target,
      options: .forDeleting,
      error: &coordinationError
    ) { coordinatedURL in
      guard fileManager.fileExists(atPath: coordinatedURL.path) else { return }
      do {
        try fileManager.removeItem(at: coordinatedURL)
      } catch {
        operationError = error
      }
    }
    if let coordinationError = coordinationError { throw coordinationError }
    if let operationError = operationError { throw operationError }
  }

  private func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })
      ?? scenes.first?.windows.first
    var top = window?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  private func runInBackground(
    result: @escaping FlutterResult,
    work: @escaping () throws -> Any?
  ) {
    DispatchQueue.global(qos: .utility).async {
      do {
        let value = try work()
        DispatchQueue.main.async { result(value) }
      } catch {
        let code = self.errorCode(error)
        DispatchQueue.main.async { result(self.flutterError(code)) }
      }
    }
  }

  private func flutterError(_ code: String) -> FlutterError {
    FlutterError(code: code, message: nil, details: nil)
  }

  private func errorCode(_ error: Error) -> String {
    if let pluginError = error as? BackupPluginError {
      return pluginError.rawValue
    }
    let nsError = error as NSError
    if nsError.domain == NSCocoaErrorDomain {
      if nsError.code == NSFileWriteOutOfSpaceError {
        return BackupPluginError.storageFull.rawValue
      }
      if nsError.code == NSFileWriteNoPermissionError || nsError.code == NSFileReadNoPermissionError {
        return BackupPluginError.permissionLost.rawValue
      }
      if nsError.code == NSFileNoSuchFileError || nsError.code == NSFileReadNoSuchFileError {
        return BackupPluginError.folderMissing.rawValue
      }
    }
    if nsError.domain == NSPOSIXErrorDomain {
      if nsError.code == Int(ENOSPC) { return BackupPluginError.storageFull.rawValue }
      if nsError.code == Int(EPERM) || nsError.code == Int(EACCES) {
        return BackupPluginError.permissionLost.rawValue
      }
      if nsError.code == Int(ENOENT) { return BackupPluginError.folderMissing.rawValue }
    }
    return BackupPluginError.writeFailed.rawValue
  }
}

private enum BackupPluginError: String, Error {
  case permissionLost
  case folderMissing
  case storageFull
  case writeFailed
}
