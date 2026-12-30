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
                    VStack(spacing: 12) {
                        if let photo { Image(uiImage: photo).resizable().scaledToFill().frame(width: 170, height: 170).clipShape(.rect(cornerRadius: 28)) }
                        else { WatchPicture(watch: w, height: 170) }
                        PhotosPicker(photo == nil && w.faceID == nil && w.photoIDs.isEmpty ? "Add a photo" : "Change the photo", selection: $picked, matching: .images)
                    }
                    .frame(maxWidth: .infinity)
                }
                Section {
                    TextField("Name", text: $w.name)
                    TextField("Brand", text: text(\.brand))
                    TextField("Reference", text: text(\.reference))
                    TextField("Dial colour", text: text(\.dial))
                    TextField("Strap or bracelet", text: text(\.strap))
                } footer: { if photo == nil { Text("Until you add a photo, the picture uses the dial colour and strap.") } }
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
                    TextField("Bought from", text: text(\.seller))
                    Toggle("Has its box", isOn: $w.hasBox)
                    Toggle("Has its papers", isOn: $w.hasPapers)
                }
                Section("Its story") { TextField("Where it came from, and why it matters", text: text(\.story), axis: .vertical).lineLimit(3...10) }
            }
            .navigationTitle(isNew ? "Add a watch" : "Edit").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if w == original && photo == nil { dismiss() } else { leaving = true } } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(w.name.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
            .interactiveDismissDisabled(w != original || photo != nil)
            .confirmationDialog("Leave without saving?", isPresented: $leaving, titleVisibility: .visible) { Button("Discard changes", role: .destructive) { dismiss() } }
            .alert("That didn’t work", isPresented: .init(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} } message: { Text(problem ?? "") }
            .task(id: picked) {
                guard let picked else { return }
                if let data = try? await picked.loadTransferable(type: Data.self), let image = UIImage(data: data) { photo = image }
                else { problem = "That photo couldn’t be opened. Try another one." }
            }
        }
    }

    private func save() {
        w.name = w.name.trimmingCharacters(in: .whitespaces)
        if let photo {
            // 2400 points is plenty for a full-screen look at a dial and keeps the collection small.
            let side = max(photo.size.width, photo.size.height), k = min(1, 2400 / max(side, 1))
            let size = CGSize(width: photo.size.width * k, height: photo.size.height * k)
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.88) { _ in photo.draw(in: CGRect(origin: .zero, size: size)) }
            do {
                let id = try store.addPicture(data)
                // The old picture stays in the watch's photos; only the main one changes.
                if let old = w.faceID, !w.photoIDs.contains(old) { w.photoIDs.append(old) }
                w.photoIDs.insert(id, at: 0); w.faceID = id; w.faceShape = "square"
            } catch { problem = "The photo couldn’t be saved. Your iPhone may be full."; return }
        }
        store.update(w)
        dismiss()
    }

    private func text(_ key: WritableKeyPath<Watch, String?>) -> Binding<String> {
        Binding(get: { w[keyPath: key] ?? "" }, set: { w[keyPath: key] = $0.isEmpty ? nil : $0 })
    }
    private func number(_ title: String, _ key: WritableKeyPath<Watch, Double?>) -> some View {
        LabeledContent(title) {
            TextField("", value: Binding(get: { w[keyPath: key] }, set: { w[keyPath: key] = $0 }), format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityLabel(title)
        }
    }
}
