import PhotosUI
import SwiftUI
import UIKit
import WatchCore

struct EditWatchView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    private let isNew: Bool
    private let original: Watch
    @State private var w: Watch
    @State private var picked: PhotosPickerItem?
    @State private var photo: UIImage?
    @State private var shape = FaceShape.circle
    @State private var framing: PhotoToFrame?
    @State private var camera = false
    @State private var deleting = false
    @State private var problem: String?
    @State private var leaving = false

    init(watch: Watch?) {
        isNew = watch == nil
        var start = watch ?? Watch(id: UUID().uuidString, name: "")
        if watch == nil { start.added = .now }
        original = start
        _w = State(initialValue: start)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 14) {
                        if let photo { Image(uiImage: photo).resizable().scaledToFit().frame(height: 180).clipShape(shape.outline(180)) }
                        else { WatchPicture(watch: w, size: 180) }
                        HStack(spacing: 10) {
                            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Take a photo") { camera = true }.buttonStyle(.bordered) }
                            PhotosPicker("Choose a photo", selection: $picked, matching: .images).buttonStyle(.bordered)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                Section {
                    LabeledContent("Name") { TextField("", text: $w.name, prompt: Text("What you call it")).multilineTextAlignment(.trailing).accessibilityLabel("Name") }
                    field("Brand", \.brand)
                    field("Reference", \.reference)
                    field("Dial colour", \.dial)
                    field("Strap or bracelet", \.strap)
                } footer: { if photo == nil { Text("Until you add a photo, the drawing uses the dial colour.") } }
                Section("How it works") {
                    Picker("Movement", selection: $w.movement) {
                        Text("Not sure").tag(Movement?.none)
                        ForEach(Movement.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                    }
                    if w.movement?.isQuartzRegulated != true { number("Power reserve, hours", \.powerReserveHours) }
                    number("Case size, mm", \.caseSize)
                }
                Section("Its papers") {
                    Picker("Status", selection: $w.status) { Text("Mine").tag(WatchStatus.owned); Text("Wish list").tag(WatchStatus.wishlist); Text("Sold").tag(WatchStatus.sold) }
                    number("Price paid", \.price)
                    Toggle("I know when I bought it", isOn: .init(get: { w.purchased != nil }, set: { w.purchased = $0 ? CalendarDay(.now, calendar: .current) : nil }))
                    if let p = w.purchased {
                        DatePicker("Bought on", selection: .init(get: { p.date }, set: { w.purchased = CalendarDay($0, calendar: .current) }), in: ...Date.now, displayedComponents: .date)
                    }
                    field("Bought from", \.seller)
                    Toggle("Has its box", isOn: $w.hasBox)
                    Toggle("Has its papers", isOn: $w.hasPapers)
                }
                Section("Its story") { TextField("Where it came from, and why it matters", text: text(\.story), axis: .vertical).lineLimit(3...10) }
                if !isNew { Section { Button("Delete this watch", role: .destructive) { deleting = true } } }
            }
            .navigationTitle(isNew ? "Add a watch" : "Edit").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if w == original && photo == nil { dismiss() } else { leaving = true } } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(w.name.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .interactiveDismissDisabled(w != original || photo != nil)
            .confirmationDialog("Leave without saving?", isPresented: $leaving, titleVisibility: .visible) { Button("Discard changes", role: .destructive) { dismiss() } }
            .confirmationDialog("Delete \(original.name)?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete watch", role: .destructive) { dismiss(); store.delete([original.id]) }
            } message: { Text("Its photos, time checks and wearing history will go too. This can’t be undone.") }
            .fullScreenCover(isPresented: $camera) { CameraView { framing = PhotoToFrame(image: $0) }.ignoresSafeArea() }
            .fullScreenCover(item: $framing) { p in FramePhotoView(image: p.image, shape: shape) { photo = $0; shape = $1 } }
            .alert("That didn’t work", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} } message: { Text(problem ?? "") }
            .task(id: picked) {
                guard let picked else { return }
                if let data = try? await picked.loadTransferable(type: Data.self), let image = UIImage(data: data) { framing = PhotoToFrame(image: image) }
                else { problem = "That photo couldn’t be opened. Try another one." }
            }
        }
    }

    private func save() {
        w.name = w.name.trimmingCharacters(in: .whitespaces)
        if let photo {
            guard let data = photo.jpegData(compressionQuality: 0.9) else { problem = "That photo couldn’t be saved. Try another one."; return }
            do {
                let id = try store.addPicture(data)
                // The old picture stays in the watch's photos; only the main one changes.
                if let old = w.faceID, !w.photoIDs.contains(old) { w.photoIDs.append(old) }
                w.photoIDs.insert(id, at: 0); w.faceID = id; w.faceShape = shape.rawValue
                self.photo = nil
            } catch { problem = "The photo couldn’t be saved. Your iPhone may be full."; return }
        }
        store.update(w)
        dismiss()
    }

    private func text(_ key: WritableKeyPath<Watch, String?>) -> Binding<String> {
        Binding(get: { w[keyPath: key] ?? "" }, set: { w[keyPath: key] = $0.isEmpty ? nil : $0 })
    }
    /// The label stays put once the box is filled in, so it's always clear what an answer is for.
    private func field(_ title: String, _ key: WritableKeyPath<Watch, String?>) -> some View {
        LabeledContent(title) { TextField("", text: text(key), prompt: Text("Add")).multilineTextAlignment(.trailing).accessibilityLabel(title) }
    }
    private func number(_ title: String, _ key: WritableKeyPath<Watch, Double?>) -> some View {
        LabeledContent(title) {
            TextField("", value: Binding(get: { w[keyPath: key] }, set: { w[keyPath: key] = $0 }), format: .number, prompt: Text("Add")).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityLabel(title)
        }
    }
}
