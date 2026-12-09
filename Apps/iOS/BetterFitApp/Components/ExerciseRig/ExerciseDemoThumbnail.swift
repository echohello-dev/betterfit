import ImageIO
import SwiftUI
import UIKit

enum ExerciseDemoThumbnail {
    private static let cache = NSCache<NSURL, UIImage>()

    static func image(for name: String, style: ExerciseDemoStyle, colorScheme: ColorScheme) -> Image? {
        let posterStyle: ExerciseDemoStyle = style == .toon ? .toon : .ink
        guard let entry = ExerciseDemoCatalog.entry(for: name),
              let url = entry.posterURL(style: posterStyle, dark: colorScheme == .dark) else { return nil }
        let key = url as NSURL
        if let image = cache.object(forKey: key) { return Image(uiImage: image) }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 240
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        let image = UIImage(cgImage: thumbnail)
        cache.setObject(image, forKey: key)
        return Image(uiImage: image)
    }
}
