import AppKit
import Foundation

struct NowPlayingState: Equatable {
    var title: String = ""
    var artist: String = ""
    var isPlaying: Bool = false
    var source: String = ""

    var hasTrack: Bool { !title.isEmpty }
}

final class NowPlayingMonitor {
    var onChange: ((NowPlayingState) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private(set) var state = NowPlayingState()

    func start() {
        stop()
        let center = DistributedNotificationCenter.default()
        let names = [
            "com.apple.Music.playerInfo",
            "com.apple.iTunes.playerInfo",
            "com.spotify.client.PlaybackStateChanged"
        ]
        for name in names {
            let observer = center.addObserver(forName: NSNotification.Name(name), object: nil, queue: .main) { [weak self] notification in
                self?.handle(notification)
            }
            observers.append(observer)
        }
    }

    func stop() {
        let center = DistributedNotificationCenter.default()
        observers.forEach { center.removeObserver($0) }
        observers.removeAll()
    }

    func playPause() {
        runMediaCommand(music: "playpause", spotify: "playpause")
    }

    func next() {
        runMediaCommand(music: "next track", spotify: "next track")
    }

    func previous() {
        runMediaCommand(music: "previous track", spotify: "previous track")
    }

    private func handle(_ notification: Notification) {
        let info = notification.userInfo ?? [:]
        var next = state
        if notification.name.rawValue.contains("spotify") {
            next.source = "Spotify"
            next.title = info["Name"] as? String ?? next.title
            next.artist = info["Artist"] as? String ?? next.artist
            let playerState = (info["Player State"] as? String ?? "").lowercased()
            next.isPlaying = playerState == "playing"
        } else {
            next.source = "Music"
            next.title = info["Name"] as? String ?? next.title
            next.artist = info["Artist"] as? String ?? next.artist
            let playerState = (info["Player State"] as? String ?? "").lowercased()
            next.isPlaying = playerState == "playing"
        }
        state = next
        onChange?(next)
    }

    private func runMediaCommand(music: String, spotify: String) {
        let source = state.source == "Spotify" ? "Spotify" : "Music"
        let command = source == "Spotify" ? spotify : music
        let script = "tell application \"\(source)\" to \(command)"
        var error: NSDictionary?
        NSAppleScript(source: script)?.executeAndReturnError(&error)
    }
}
