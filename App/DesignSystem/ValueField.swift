import SwiftUI
import UIKit

/// A small number field that keeps what you type (e.g. "22." or "1:") while storing a parsed value.
/// The stored value only overwrites the text when it really changed elsewhere.
struct ValueField: View {
    let value: Double?
    var hint: String = ""
    var width: CGFloat = Layout.setColWeight
    var keyboard: UIKeyboardType = .decimalPad
    let label: String
    let format: (Double) -> String
    let parse: (String) -> Double?
    let onChange: (Double?) -> Void

    @State private var text = ""

    var body: some View {
        TextField("", text: $text, prompt: Text(hint).foregroundColor(Palette.textMuted))
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(TypeScale.numeric)
            .foregroundStyle(Palette.text)
            .frame(width: width, height: Layout.fieldHeight)
            .background(Palette.surface2, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            .accessibilityLabel(label)
            .onAppear { text = value.map(format) ?? "" }
            .onChange(of: value) { _, new in
                guard let new else { return }
                if parse(text) != new && text != format(new) { text = format(new) }
            }
            .onChange(of: text) { _, typed in
                if let v = value, typed == format(v) { return }
                let parsed = parse(typed)
                if parsed != value { onChange(parsed) }
            }
    }
}

extension ValueField {
    /// Whole numbers (reps, seconds as plain numbers).
    static func integer(_ value: Int?, hint: String = "", width: CGFloat = Layout.setColReps, label: String,
                        onChange: @escaping (Int?) -> Void) -> ValueField {
        ValueField(value: value.map(Double.init), hint: hint, width: width, keyboard: .numberPad, label: label,
                   format: { String(Int($0)) },
                   parse: { Format.parseInt($0).map(Double.init) },
                   onChange: { onChange($0.map { Int($0) }) })
    }

    /// Durations typed as m:ss.
    static func duration(_ seconds: Int?, hint: String = "", label: String,
                         onChange: @escaping (Int?) -> Void) -> ValueField {
        ValueField(value: seconds.map(Double.init), hint: hint, width: Layout.setColWeight,
                   keyboard: .numbersAndPunctuation, label: label,
                   format: { Format.duration(Int($0)) },
                   parse: { Format.parseDuration($0).map(Double.init) },
                   onChange: { onChange($0.map { Int($0) }) })
    }
}
