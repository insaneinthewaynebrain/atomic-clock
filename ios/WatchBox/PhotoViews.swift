import SwiftUI
import UIKit
import WatchCore

struct PhotoToFrame: Identifiable { let id = UUID(); var image: UIImage }

/// Line the watch up with the guide. What's inside becomes its picture: bezel and dial, no strap needed.
struct FramePhotoView: View {
    @Environment(\.dismiss) private var dismiss
    var image: UIImage
    @State var shape: FaceShape
    var use: (UIImage, FaceShape) -> Void

    @State private var zoom: CGFloat = 1
    @State private var shift = CGSize.zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag = CGSize.zero

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text("Move and pinch the photo until the edge of the watch fits the outline.").multilineTextAlignment(.center).padding(.horizontal, 24)
                GeometryReader { geo in
                    let h = min(geo.size.width - 48, geo.size.height - 24), frame = CGSize(width: h * shape.ratio, height: h)
                    let z = clamp(zoom * pinch), at = kept(CGSize(width: shift.width + drag.width, height: shift.height + drag.height), z, frame), base = fit(frame)
                    ZStack {
                        Image(uiImage: image).resizable().frame(width: image.size.width * base * z, height: image.size.height * base * z).offset(at)
                            .accessibilityLabel("Your photo")
                        Color.black.opacity(0.62).mask { Rectangle().overlay { shape.outline(h).frame(width: frame.width, height: frame.height).blendMode(.destinationOut) }.compositingGroup() }.allowsHitTesting(false)
                        shape.outline(h).stroke(.white, lineWidth: 2.5).frame(width: frame.width, height: frame.height).allowsHitTesting(false)
                    }
                    .frame(width: geo.size.width, height: geo.size.height).clipped().contentShape(.rect)
                    .gesture(
                        DragGesture().updating($drag) { v, s, _ in s = v.translation }
                            .onEnded { shift = kept(CGSize(width: shift.width + $0.translation.width, height: shift.height + $0.translation.height), zoom, frame) }
                            .simultaneously(with: MagnifyGesture().updating($pinch) { v, s, _ in s = v.magnification }
                                .onEnded { v in
                                    let new = clamp(zoom * v.magnification), k = new / zoom
                                    zoom = new; shift = kept(CGSize(width: shift.width * k, height: shift.height * k), new, frame)
                                })
                    )
                    .onChange(of: shape) { shift = .zero }
                    .preference(key: FrameSize.self, value: frame)
                }
                .onPreferenceChange(FrameSize.self) { size in Task { @MainActor in frameSize = size } }
                HStack(spacing: 14) { Text("Smaller").font(.footnote); Slider(value: $zoom, in: 1...6) { Text("Size") }; Text("Bigger").font(.footnote) }.padding(.horizontal, 24)
                Picker("Shape", selection: $shape) { ForEach(FaceShape.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented).padding(.horizontal, 24)
                Button("Use this picture") { use(crop(), shape); dismiss() }.buttonStyle(BigButton()).padding(.horizontal, 24).padding(.bottom, 12)
            }
            .padding(.top, 8).background(Color.black)
            .navigationTitle("Fit the watch").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    @State private var frameSize = CGSize(width: 300, height: 300)
    private func clamp(_ z: CGFloat) -> CGFloat { min(max(z, 1), 6) }
    private func fit(_ frame: CGSize) -> CGFloat { max(frame.width / max(image.size.width, 1), frame.height / max(image.size.height, 1)) }
    /// Never lets the outline hang over the edge of the photo.
    private func kept(_ s: CGSize, _ z: CGFloat, _ frame: CGSize) -> CGSize {
        let k = fit(frame) * z, x = max(0, (image.size.width * k - frame.width) / 2), y = max(0, (image.size.height * k - frame.height) / 2)
        return CGSize(width: min(max(s.width, -x), x), height: min(max(s.height, -y), y))
    }
    private func crop() -> UIImage {
        let out = CGSize(width: 800 * shape.ratio, height: 800), k = fit(frameSize) * zoom, up = out.height / frameSize.height, at = kept(shift, zoom, frameSize)
        let size = CGSize(width: image.size.width * k * up, height: image.size.height * k * up)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: out, format: format).image { _ in
            image.draw(in: CGRect(x: (out.width - size.width) / 2 + at.width * up, y: (out.height - size.height) / 2 + at.height * up, width: size.width, height: size.height))
        }
    }
}

private struct FrameSize: PreferenceKey {
    static let defaultValue = CGSize(width: 300, height: 300)
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

/// Apple's own camera screen.
struct CameraView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    var taken: (UIImage) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController(); c.sourceType = .camera; c.delegate = context.coordinator; return c
    }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let view: CameraView
        init(_ view: CameraView) { self.view = view }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            view.dismiss()
            // Let the camera close before the next screen opens; two at once and the second never shows.
            if let i = info[.originalImage] as? UIImage { Task { try? await Task.sleep(for: .milliseconds(600)); view.taken(i) } }
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { view.dismiss() }
    }
}

#if DEBUG
/// Lets the automatic tests try the framing screen without a camera, using a drawn "photo" with the watch off to one side.
struct FramingTest: View {
    @State private var result: (UIImage, FaceShape)?
    @State private var photo: PhotoToFrame?
    var body: some View {
        VStack {
            if let result {
                Image(uiImage: result.0).resizable().scaledToFit().frame(height: 300).clipShape(result.1.outline(300))
                Text("\(result.1.title.lowercased()) \(Int(result.0.size.width)) x \(Int(result.0.size.height))")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Backdrop())
        .onAppear {
            guard photo == nil, result == nil else { return }
            let scene = ZStack {
                LinearGradient(colors: [Color(hex: 0xB98A62), Color(hex: 0x6E4A2E)], startPoint: .top, endPoint: .bottom)
                Rectangle().fill(Color(hex: 0x2A2A2D)).frame(width: 260)
                DrawnWatch(watch: { var w = Watch(id: "", name: ""); w.dial = "blue"; return w }()).frame(width: 520, height: 520)
            }
            photo = ImageRenderer(content: scene.frame(width: 900, height: 1200)).uiImage.map(PhotoToFrame.init(image:))
        }
        .fullScreenCover(item: $photo) { p in FramePhotoView(image: p.image, shape: .circle) { result = ($0, $1) } }
    }
}
#endif
