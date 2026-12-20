//
//  PelagicaPickerOption.swift
//  Pelagica
//

import SwiftUI

struct PelagicaPickerOption<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    /// Shown before the label
    var leading: String?

    var id: Value { value }
}
