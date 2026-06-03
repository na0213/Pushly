//
//  PushlyWidgetBundle.swift
//  PushlyWidget
//

import WidgetKit
import SwiftUI

@main
struct PushlyWidgetBundle: WidgetBundle {
    var body: some Widget {
        PushlyWidget()
        PushlyListWidget()
    }
}
