import SwiftUI

@available(macOS 14, *)
extension View {
    /// Runs `action` once this view has stayed on screen long enough to be read.
    ///
    /// Use this instead of `onAppear` to record that a person could read something they must approve.
    /// ``ResponsivePagedList`` can create a row and move it to a later page while it measures,
    /// so `onAppear` also runs for rows that nobody saw.
    public func onStayedOnScreen(
        for duration: Duration = .milliseconds(300),
        perform action: @escaping @MainActor () -> Void
    ) -> some View {
        task {
            do {
                try await Task.sleep(for: duration)
            } catch {
                return
            }
            action()
        }
    }
}
