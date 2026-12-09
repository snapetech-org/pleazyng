import Foundation
import ImageIO

/// One active download and one pending raw image. URL downloads stream to a
/// temporary file; ImageIO decodes a thumbnail without first materializing the
/// original bitmap. All completion ownership is invalidated on cancel/clear.
final class MediaArtworkLoader: NSObject, URLSessionDownloadDelegate {
    static let maxEncodedBytes = 8 * 1024 * 1024
    static let maxDimension = 512

    private let lock = NSLock()
    private let decodeQueue = DispatchQueue(label: "com.edde746.os_media_controls.artwork")
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var generation: UInt64 = 0
    private var completion: ((CGImage?) -> Void)?
    private var pendingData: (UInt64, Data)?
    private var rawWorkerScheduled = false

    func cancel() {
        lock.lock()
        generation &+= 1
        let previous = task
        task = nil
        pendingData = nil
        completion = nil
        lock.unlock()
        previous?.cancel()
    }

    func close() {
        cancel()
        session?.invalidateAndCancel()
        session = nil
    }

    /// Called on the main thread by the plugin. Completions also run there.
    func load(data: Data?, url: URL?, completion: @escaping (CGImage?) -> Void) {
        cancel()
        lock.lock()
        let current = generation
        self.completion = completion
        lock.unlock()
        if let data = data, !data.isEmpty, data.count <= Self.maxEncodedBytes {
            lock.lock()
            pendingData = (current, data)
            let schedule = !rawWorkerScheduled
            rawWorkerScheduled = true
            lock.unlock()
            if schedule { decodeQueue.async { [weak self] in self?.decodePendingData() } }
        } else if let url = url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            if session == nil {
                let config = URLSessionConfiguration.ephemeral
                config.urlCache = nil
                config.timeoutIntervalForRequest = 15
                config.timeoutIntervalForResource = 30
                session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            }
            guard let task = session?.downloadTask(with: url) else {
                finish(nil, generation: current)
                return
            }
            lock.lock()
            self.task = task
            lock.unlock()
            task.resume()
        } else {
            finish(nil, generation: current)
        }
    }

    private func isCurrent(_ value: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return generation == value
    }

    private func decodePendingData() {
        while true {
            lock.lock()
            guard let (current, data) = pendingData else {
                rawWorkerScheduled = false
                lock.unlock()
                return
            }
            pendingData = nil
            lock.unlock()
            guard isCurrent(current) else { continue }
            autoreleasepool {
                let source = CGImageSourceCreateWithData(data as CFData,
                    [kCGImageSourceShouldCache: false] as CFDictionary)
                let image = source.flatMap(Self.thumbnail)
                finish(image, generation: current)
            }
        }
    }

    private static func thumbnail(_ source: CGImageSource) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }

    private func requestGeneration(_ download: URLSessionTask) -> UInt64? {
        lock.lock()
        defer { lock.unlock() }
        return task === download ? generation : nil
    }

    private func finish(_ image: CGImage?, generation current: UInt64) {
        lock.lock()
        guard generation == current else { lock.unlock(); return }
        let callback = completion
        completion = nil
        task = nil
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            guard self?.isCurrent(current) == true else { return }
            callback?(image)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        if requestGeneration(downloadTask) == nil ||
            totalBytesWritten > Int64(Self.maxEncodedBytes) ||
            totalBytesExpectedToWrite > Int64(Self.maxEncodedBytes) {
            downloadTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let current = requestGeneration(downloadTask) else { return }
        guard let response = downloadTask.response as? HTTPURLResponse,
              (200...299).contains(response.statusCode),
              let size = try? location.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0, size <= Self.maxEncodedBytes else {
            finish(nil, generation: current)
            return
        }
        // The temporary URL is valid only during this callback. Decode here,
        // on URLSession's delegate queue, with a strict output pixel bound.
        autoreleasepool {
            let source = CGImageSourceCreateWithURL(location as CFURL,
                [kCGImageSourceShouldCache: false] as CFDictionary)
            finish(source.flatMap(Self.thumbnail), generation: current)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        guard error != nil, let current = requestGeneration(task) else { return }
        finish(nil, generation: current)
    }
}
