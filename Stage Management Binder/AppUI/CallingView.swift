import SwiftUI
import PDFKit

/// The view used to call a show (F-004). Forced dark, inverted page, and every control in one
/// bottom row within thumb reach. No swipe or pinch gestures, so holding the iPad can't
/// trigger anything. The screen stays awake while it's open.
struct CallingView: View {
    let show: Show
    let script: Script
    let document: PDFDocument
    @Binding var pageIndex: Int
    @Environment(\.dismiss) private var dismiss
    @State private var confirmExit = false

    var body: some View {
        VStack(spacing: 12) {
            Text(title).font(.title2.bold()).frame(maxWidth: .infinity)
            if let page = document.page(at: pageIndex) {
                ScriptPageView(show: show, page: page, pageIndex: pageIndex, isCalling: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            BreakTimerBar(isDimmed: true)
            HStack(spacing: 12) {
                bigButton("Previous", systemImage: "chevron.left") { pageIndex -= 1 }
                    .disabled(pageIndex == 0).keyboardShortcut(.leftArrow, modifiers: [])
                bigButton("Exit", systemImage: "xmark") { confirmExit = true }
                    .frame(maxWidth: 160).tint(.gray)
                bigButton("Next", systemImage: "chevron.right") { pageIndex += 1 }
                    .disabled(pageIndex >= script.pageCount - 1).keyboardShortcut(.rightArrow, modifiers: [])
            }
        }
        .padding()
        .background(.black)
        .preferredColorScheme(.dark)
        .confirmationDialog("Stop calling?", isPresented: $confirmExit) {
            Button("Exit Calling View", role: .destructive) { dismiss() }
        }
        .onAppear { setScreenStaysAwake(true) }
        .onDisappear { setScreenStaysAwake(false) }
    }

    /// Page number only; French scenes aren't shown while calling (Decision 83).
    private var title: String { PageNumbering.label(pdfIndex: pageIndex, offset: script.pageOffset) }

    private func bigButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage).font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 64)
        }
        .buttonStyle(.borderedProminent)
    }

    private func setScreenStaysAwake(_ awake: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = awake
        #endif
    }
}
