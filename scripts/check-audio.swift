import Foundation
import AVFoundation
let root = URL(fileURLWithPath: CommandLine.arguments[1])
for url in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) where ["mp3", "wav"].contains(url.pathExtension) {
    let player = try AVAudioPlayer(contentsOf: url)
    guard player.duration > 0 && player.prepareToPlay() else { fatalError("无法播放 \(url)") }
    print("\(url.lastPathComponent): \(String(format: "%.2f", player.duration)) 秒，可解码")
}
