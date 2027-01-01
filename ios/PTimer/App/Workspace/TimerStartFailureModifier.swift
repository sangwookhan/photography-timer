// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Combine
import PTimerKit
import SwiftUI

/// Explains a timer start or change that could not be saved.
struct TimerStartFailureModifier: ViewModifier {
    var workspace: TimerWorkspaceModel?
    /// Kept after dismissal so the text stays while the alert closes.
    @State private var notice: TimerFailureNotice?
    @State private var isPresented = false

    private var notices: AnyPublisher<TimerFailureNotice?, Never> {
        workspace?.$failureNotice.eraseToAnyPublisher() ?? Just(nil).eraseToAnyPublisher()
    }

    func body(content: Content) -> some View {
        content
            .onReceive(notices) {
                if let new = $0 { notice = new }
                isPresented = $0 != nil
            }
            .alert(Text(notice?.title ?? ""), isPresented: Binding(
                get: { isPresented },
                set: {
                    if !$0 {
                        isPresented = false
                        workspace?.dismissFailureNotice()
                    }
                }
            )) {
                Button("OK") {
                    isPresented = false
                    workspace?.dismissFailureNotice()
                }
            } message: {
                Text(notice?.message ?? "")
            }
    }
}
