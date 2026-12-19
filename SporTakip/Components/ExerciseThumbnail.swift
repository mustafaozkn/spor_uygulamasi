import SwiftData
import SwiftUI
import UIKit

extension ExerciseIllustration.Tint {
    var color: Color {
        switch self {
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .mint: return .mint
        case .teal: return .teal
        case .blue: return .blue
        case .indigo: return .indigo
        case .purple: return .purple
        case .pink: return .pink
        case .gray: return .gray
        }
    }
}

/// Hareket görseli: kullanıcının eklediği fotoğraf, yoksa harekete/kas grubuna göre basit figür.
struct ExerciseThumbnail: View {
    let exerciseId: String
    var name: String = ""
    var muscleGroup: String = ""
    var equipment: String = ""
    var size: CGFloat = 44
    /// Önizleme için (kaydedilmemiş) fotoğraf
    var overrideImage: Data? = nil

    @Query private var matches: [Exercise]

    init(exerciseId: String, name: String = "", muscleGroup: String = "", equipment: String = "", size: CGFloat = 44,
         overrideImage: Data? = nil) {
        self.exerciseId = exerciseId; self.name = name; self.muscleGroup = muscleGroup; self.equipment = equipment
        self.size = size; self.overrideImage = overrideImage
        let id = exerciseId
        _matches = Query(filter: #Predicate<Exercise> { $0.exerciseId == id })
    }

    private var style: ExerciseIllustration.Style {
        let ex = matches.first
        return ExerciseIllustration.style(exerciseId: exerciseId, name: ex?.name ?? name,
                                          muscleGroup: ex?.muscleGroup ?? muscleGroup, equipment: ex?.equipmentRaw ?? equipment)
    }

    private var photo: UIImage? {
        guard let data = overrideImage ?? matches.first?.imageData else { return nil }
        return UIImage(data: data)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
        if let photo {
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(shape)
                .accessibilityHidden(true)
        } else {
            Image(systemName: style.symbol)
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(style.tint.color)
                .frame(width: size, height: size)
                .background(style.tint.color.opacity(0.15), in: shape)
                .accessibilityHidden(true)
        }
    }
}

enum ExerciseImageProcessing {
    /// Fotoğrafı en fazla 800 px'e küçültüp JPEG'e çevirir (veritabanı ve yedek boyutu için)
    static func prepare(_ data: Data, maxSide: CGFloat = 800) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.75)
    }
}
