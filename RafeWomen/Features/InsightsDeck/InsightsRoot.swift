//
//  InsightsRoot.swift
//  RafeWomen
//
//  The Insights tab's content. With `FeatureFlags.insightsDeck` off this
//  uses the existing InsightsV2View route; with it on the deck takes the
//  tab over.
//

import SwiftUI

struct InsightsRoot: View {
    let isVisible: Bool
    let openedFromNotification: Bool
    let onNotificationOpenConsumed: () -> Void

    init(
        isVisible: Bool = true,
        openedFromNotification: Bool = false,
        onNotificationOpenConsumed: @escaping () -> Void = {}
    ) {
        self.isVisible = isVisible
        self.openedFromNotification = openedFromNotification
        self.onNotificationOpenConsumed = onNotificationOpenConsumed
    }

    var body: some View {
        if FeatureFlags.insightsDeck {
            InsightsDeckView(
                isVisible: isVisible,
                openedFromNotification: openedFromNotification,
                onNotificationOpenConsumed: onNotificationOpenConsumed
            )
        } else {
            InsightsV2View()
                .onAppear {
                    if openedFromNotification { onNotificationOpenConsumed() }
                }
        }
    }
}
