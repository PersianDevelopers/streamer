import SwiftUI

/// A top-aligned capsule that shows a transient message and auto-dismisses
/// after 3 seconds.
extension View {
    func banner(_ message: Binding<String?>) -> some View {
        modifier(BannerModifier(message: message))
    }
}

private struct BannerModifier: ViewModifier {
    @Binding var message: String?
    @State private var workItem: DispatchWorkItem?

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let message {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(message)
                    Spacer(minLength: 8)
                    Button(action: dismiss) {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("Dismiss")
                }
                .font(.footnote)
                .padding(.leading, 14)
                .padding(.trailing, 6)
                .padding(.vertical, 4)
                .background(.regularMaterial, in: .capsule)
                .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: message) {
                    workItem?.cancel()
                    let item = DispatchWorkItem { dismiss() }
                    workItem = item
                    try? await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled else { return }
                    item.perform()
                }
            }
        }
        .animation(.snappy, value: message)
    }

    private func dismiss() {
        message = nil
        workItem?.cancel()
        workItem = nil
    }
}